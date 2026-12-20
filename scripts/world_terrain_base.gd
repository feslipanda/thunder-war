extends Node3D


const ARENA_HALF_SIZE = 900.0
const TERRAIN_HALF_SIZE = 4000.0
const TERRAIN_NEAR_STEP := 12.5
const TERRAIN_FAR_STEP := 50.0
const AIRFIELD_CENTER_Z := -2100.0
const AIRFIELD_RUNWAY_LENGTH := 1500.0
const WATER_LEVEL := -3.0
const EnvironmentProfiles = preload("res://scripts/environment_profiles.gd")
const WATER_SHADER = preload("res://shaders/water_surface.gdshader")
const EnvironmentScenery = preload("res://scripts/environment_scenery.gd")
const GRASS_DETAIL = preload("res://assets/terrain/grass_height.png")
const SOIL_DETAIL = preload("res://assets/terrain/soil_height.png")
const SNOW_DETAIL = preload("res://assets/terrain/snow_height.png")

const ALLY_SPAWNS := [
	Vector3(-340.0, 0.0, 720.0),
	Vector3(340.0, 0.0, 720.0),
]
const ENEMY_SPAWNS := [
	Vector3(-340.0, 0.0, -720.0),
	Vector3(340.0, 0.0, -720.0),
]

var mats: GameMaterials
var terrain_noise: FastNoiseLite
var minimap_terrain_tex: ImageTexture
var map_profile: Dictionary = {}
var _water_mode := "none"
var _terrain_relief := 1.0
var _terrain_landform := 0.0
var _mesh_axis := PackedFloat32Array()
var _mesh_heights := PackedFloat32Array()

func configure_environment() -> void:
	map_profile = EnvironmentProfiles.pick()
	_water_mode = str(map_profile["water"])
	_terrain_relief = float(map_profile["relief"])
	_terrain_landform = float(map_profile["landform"])
	var terrain_mat := mats.terrain_shader_material
	terrain_mat.set_shader_parameter("base_color", map_profile["base"])
	terrain_mat.set_shader_parameter("dry_color", map_profile["dry"])
	terrain_mat.set_shader_parameter("rock_color", map_profile["rock"])
	terrain_mat.set_shader_parameter("snow_cover", map_profile["snow"])
	terrain_mat.set_shader_parameter("grass_detail", GRASS_DETAIL)
	terrain_mat.set_shader_parameter("soil_detail", SOIL_DETAIL)
	terrain_mat.set_shader_parameter("snow_detail", SNOW_DETAIL)
	var leaves := mats.foliage_shader_material
	leaves.set_shader_parameter("base_color", map_profile["leaf"])
	leaves.set_shader_parameter("highlight_color", map_profile["leaf_light"])
	leaves.set_shader_parameter("snow_cover", map_profile["snow"])
	_apply_weather_and_time()

# Hava durumu ve gün saati anahtarlarını (varsayılan clear/day davranışını bozmadan) uygular.
func _apply_weather_and_time() -> void:
	var weather := str(map_profile.get("weather", "clear"))
	var tod := str(map_profile.get("time_of_day", "day"))
	if weather == "clear" and tod == "day":
		return
	var scene_root := get_tree().current_scene
	if scene_root == null:
		return
	var world_env: WorldEnvironment = scene_root.get_node_or_null("WorldEnvironment")
	var sun: DirectionalLight3D = scene_root.get_node_or_null("DirectionalLight3D")
	if world_env != null and world_env.environment != null:
		var env := world_env.environment
		if weather == "fog":
			env.fog_enabled = true
			env.fog_density = 0.0042
			env.fog_light_color = Color(0.76, 0.80, 0.84)
		elif weather == "rain":
			env.fog_enabled = true
			env.fog_density = 0.0022
			env.fog_light_color = Color(0.55, 0.60, 0.66)
		if tod == "night":
			env.ambient_light_energy = 0.18
			env.fog_light_color = Color(0.08, 0.10, 0.16)
		elif tod == "dusk":
			env.ambient_light_energy = 0.55
			env.fog_light_color = Color(0.82, 0.54, 0.36)
	if sun != null:
		if tod == "night":
			sun.light_energy = 0.22
			sun.light_color = Color(0.62, 0.72, 1.0)
		elif tod == "dusk":
			sun.light_energy = 0.85
			sun.light_color = Color(1.0, 0.68, 0.42)

func water_mask(x: float, z: float) -> float:
	if _water_mode == "west":
		var shore := -745.0 + 32.0 * sin(z * 0.008) + 13.0 * sin(z * 0.021)
		return 1.0 - smoothstep(shore - 38.0, shore + 38.0, x)
	if _water_mode == "north":
		var shore := -755.0 + 65.0 * sin(x * 0.005) + 28.0 * sin(x * 0.013)
		var sea := 1.0 - smoothstep(shore - 35.0, shore + 35.0, z)
		# Islands break up the coast in the Arctic map.
		for island in [Vector2(-540.0, -870.0), Vector2(-160.0, -880.0), Vector2(500.0, -850.0)]:
			var d := Vector2((x - island.x) / 100.0, (z - island.y) / 55.0).length()
			sea *= smoothstep(0.55, 1.0, d)
		return sea
	if _water_mode == "river":
		var center := -475.0 + 65.0 * sin(z * 0.004) + 20.0 * sin(z * 0.011)
		return 1.0 - smoothstep(20.0, 62.0, absf(x - center))
	return 0.0

func get_terrain_height(x: float, z: float) -> float:
	var box_dist = max(abs(x), abs(z))
	# Continuous landforms across the map avoid the old square, flattened city.
	var broad := terrain_noise.get_noise_2d(x * 0.38 + 183.0, z * 0.38)
	var detail := terrain_noise.get_noise_2d(x, z)
	var terrain_height := maxf(0.0, 4.0 + broad * (10.0 + _terrain_landform) + detail * 8.0 * _terrain_relief)
	terrain_height += smoothstep(1200.0, 3500.0, box_dist) * 14.0
	terrain_height = lerpf(terrain_height, -18.0, water_mask(x, z))

	for sp_arr in [ALLY_SPAWNS, ENEMY_SPAWNS]:
		for sp in sp_arr:
			var d_sp := Vector2(x - sp.x, z - sp.z).length()
			if d_sp < 65.0:
				var flat_t := clampf((d_sp - 32.0) / 33.0, 0.0, 1.0)
				terrain_height = lerpf(5.0, terrain_height, flat_t * flat_t * (3.0 - 2.0 * flat_t))

	var airport_x_blend = clamp((abs(x) - 60.0) / 100.0, 0.0, 1.0)
	airport_x_blend = airport_x_blend * airport_x_blend * (3.0 - 2.0 * airport_x_blend)
	var airport_z_blend = clamp((abs(z - AIRFIELD_CENTER_Z) - AIRFIELD_RUNWAY_LENGTH * 0.5 - 100.0) / 250.0, 0.0, 1.0)
	airport_z_blend = airport_z_blend * airport_z_blend * (3.0 - 2.0 * airport_z_blend)
	var runway_flatten = (1.0 - airport_x_blend) * (1.0 - airport_z_blend)
	return terrain_height * (1.0 - runway_flatten)

func build_minimap_texture():
	var s = 320
	var img = Image.create(s, s, false, Image.FORMAT_RGBA8)
	var base: Color = map_profile.get("base", Color(0.29, 0.32, 0.19))
	var dry: Color = map_profile.get("dry", Color(0.41, 0.38, 0.25))
	for py in range(s):
		for px in range(s):
			var wx = (float(px) / (s - 1) * 2.0 - 1.0) * ARENA_HALF_SIZE
			var wz = (float(py) / (s - 1) * 2.0 - 1.0) * ARENA_HALF_SIZE
			var h = get_terrain_height(wx, wz)
			var h_right = get_terrain_height(wx + 6.0, wz)
			var h_down = get_terrain_height(wx, wz + 6.0)
			var shade = clamp((h_right - h) * 0.07 + (h_down - h) * 0.05, -0.20, 0.20)
			var elev_t = clamp(h / 28.0, 0.0, 1.0)
			var col := base.lerp(dry, elev_t)
			col.r = clampf(col.r + shade, 0.0, 1.0)
			col.g = clampf(col.g + shade, 0.0, 1.0)
			col.b = clampf(col.b + shade * 0.7, 0.0, 1.0)
			if h < WATER_LEVEL:
				col = Color(0.16, 0.30, 0.37).lerp(Color(0.25, 0.40, 0.45), clampf((h + 18.0) / 15.0, 0.0, 1.0))
			elif h > 1.0 and absf(h_right - h) + absf(h_down - h) > 0.05:
				var contour := absf(fposmod(h + 2.0, 4.0) - 2.0)
				col = col.darkened((1.0 - smoothstep(0.05, 0.32, contour)) * 0.13)
			var grid_x := px > 0 and int(float(px) * 7.0 / s) != int(float(px - 1) * 7.0 / s)
			var grid_z := py > 0 and int(float(py) * 7.0 / s) != int(float(py - 1) * 7.0 / s)
			if grid_x or grid_z:
				col = col.darkened(0.22)
			img.set_pixel(px, py, col)
	minimap_terrain_tex = ImageTexture.create_from_image(img)

func build_water_surface() -> void:
	if str(map_profile.get("water", "none")) == "none":
		return
	var surface := PlaneMesh.new()
	surface.size = Vector2.ONE * TERRAIN_HALF_SIZE * 2.0
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	material.set_shader_parameter("ice_amount", float(map_profile.get("snow", 0.0)))
	surface.material = material
	var water := MeshInstance3D.new()
	water.mesh = surface
	water.position.y = WATER_LEVEL
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

func build_environment_details() -> void:
	EnvironmentScenery.build(self, map_profile, get_terrain_height, water_mask, WATER_LEVEL, mats.terrain_shader_material)

# Shared axis coordinates keep the near and distant surfaces joined without seams.
func _terrain_axis() -> PackedFloat32Array:
	var axis := PackedFloat32Array()
	var far_span := TERRAIN_HALF_SIZE - ARENA_HALF_SIZE
	var far_count := ceili(far_span / TERRAIN_FAR_STEP)
	var near_count := ceili(ARENA_HALF_SIZE * 2.0 / TERRAIN_NEAR_STEP)
	for i in range(far_count):
		axis.append(lerpf(-TERRAIN_HALF_SIZE, -ARENA_HALF_SIZE, float(i) / far_count))
	for i in range(near_count):
		axis.append(lerpf(-ARENA_HALF_SIZE, ARENA_HALF_SIZE, float(i) / near_count))
	for i in range(far_count + 1):
		axis.append(lerpf(ARENA_HALF_SIZE, TERRAIN_HALF_SIZE, float(i) / far_count))
	return axis

func build_terrain():
	var axis := _terrain_axis()
	var count := axis.size()
	var heights := PackedFloat32Array()
	heights.resize(count * count)
	for z in range(count):
		for x in range(count):
			heights[z * count + x] = get_terrain_height(axis[x], axis[z])
	_mesh_axis = axis
	_mesh_heights = heights

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var size := TERRAIN_HALF_SIZE * 2.0
	for z in range(count - 1):
		for x in range(count - 1):
			var p00 := Vector3(axis[x], heights[z * count + x], axis[z])
			var p10 := Vector3(axis[x + 1], heights[z * count + x + 1], axis[z])
			var p01 := Vector3(axis[x], heights[(z + 1) * count + x], axis[z + 1])
			var p11 := Vector3(axis[x + 1], heights[(z + 1) * count + x + 1], axis[z + 1])
			for point in [p00, p10, p11, p00, p11, p01]:
				st.set_uv(Vector2((point.x + TERRAIN_HALF_SIZE) / size, (point.z + TERRAIN_HALF_SIZE) / size) * 56.0)
				st.add_vertex(point)

	st.generate_normals()
	var terrain_mesh := st.commit()
	var ground := StaticBody3D.new()
	var gm := MeshInstance3D.new()
	gm.mesh = terrain_mesh
	gm.material_override = mats.terrain_shader_material
	ground.add_child(gm)
	var gc := CollisionShape3D.new()
	gc.shape = terrain_mesh.create_trimesh_shape()
	ground.add_child(gc)
	add_child(ground)

# Interpolate the same triangles used by the rendered terrain.
func rendered_height(x: float, z: float) -> float:
	if _mesh_axis.is_empty():
		return get_terrain_height(x, z)
	var count := _mesh_axis.size()
	var ix := clampi(_mesh_axis.bsearch(x) - 1, 0, count - 2)
	var iz := clampi(_mesh_axis.bsearch(z) - 1, 0, count - 2)
	var tx := clampf((x - _mesh_axis[ix]) / (_mesh_axis[ix + 1] - _mesh_axis[ix]), 0.0, 1.0)
	var tz := clampf((z - _mesh_axis[iz]) / (_mesh_axis[iz + 1] - _mesh_axis[iz]), 0.0, 1.0)
	var h00 := _mesh_heights[iz * count + ix]
	var h10 := _mesh_heights[iz * count + ix + 1]
	var h01 := _mesh_heights[(iz + 1) * count + ix]
	var h11 := _mesh_heights[(iz + 1) * count + ix + 1]
	if tx >= tz:
		return h00 + tx * (h10 - h00) + tz * (h11 - h10)
	return h00 + tz * (h01 - h00) + tx * (h11 - h01)
