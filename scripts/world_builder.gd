extends Node3D

const GameMaterials = preload("res://scripts/game_materials.gd")
const EnemyTank = preload("res://scripts/enemy_tank.gd")
const EnemyPlane = preload("res://scripts/enemy_plane.gd")

const ARENA_HALF_SIZE = 280.0
const TERRAIN_HALF_SIZE = 3200.0
const TERRAIN_RESOLUTION = 256
const AIRFIELD_CENTER_Z := -2100.0
const AIRFIELD_RUNWAY_LENGTH := 1500.0
const AIRFIELD_SPAWN_POSITION := Vector3(0.0, 0.52, -2770.0)

var mats: GameMaterials
var terrain_noise: FastNoiseLite
var building_rects: Array[Rect2] = []
var bunker_rects: Array[Rect2] = []
var occupied_spawn_zones: Array[Dictionary] = []
var minimap_terrain_tex: ImageTexture
var _pause_overlay: Control
var _is_paused := false

func _ready():
	mats = GameMaterials.new()
	terrain_noise = FastNoiseLite.new()
	terrain_noise.seed = 42
	terrain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	terrain_noise.frequency = 0.0085
	terrain_noise.fractal_octaves = 4

	build_terrain()
	build_minimap_texture()
	build_streets()
	build_city_blocks()
	build_arena_bounds()
	spawn_bunkers(6)
	spawn_hedgehogs(16)
	spawn_obstacles(28)
	spawn_trees(90)
	spawn_targets(6, Vector3.ZERO)
	build_airfield()
	spawn_enemy_planes(3)
	_build_game_ui()

# Oyun duraklatılınca World girdi almaz; ESC'yi her zaman çalışan bu düğüm dinler
class PauseKey extends Node:
	signal pressed

	func _input(event: InputEvent):
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
			if get_tree().paused:
				get_viewport().set_input_as_handled()
			pressed.emit()

func _build_game_ui():
	var layer = CanvasLayer.new()
	layer.layer = 50
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)

	var pause_key = PauseKey.new()
	pause_key.pressed.connect(_toggle_pause)
	layer.add_child(pause_key)

	# Pause menüsü (ESC)
	_pause_overlay = ColorRect.new()
	_pause_overlay.color = Color(0.02, 0.03, 0.05, 0.65)
	_pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.visible = false
	layer.add_child(_pause_overlay)

	var panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.12, 0.95)
	sb.border_color = Color(0.45, 0.50, 0.55, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", sb)
	_pause_overlay.add_child(panel)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title = Label.new()
	title.text = "DURAKLATILDI"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.98, 0.85, 0.35))
	vbox.add_child(title)

	var btn_resume = Button.new()
	btn_resume.text = "DEVAM ET"
	btn_resume.custom_minimum_size = Vector2(220, 42)
	btn_resume.pressed.connect(_toggle_pause)
	vbox.add_child(btn_resume)

	var btn_restart = Button.new()
	btn_restart.text = "YENİDEN BAŞLAT"
	btn_restart.custom_minimum_size = Vector2(220, 42)
	btn_restart.pressed.connect(func():
		get_tree().paused = false
		get_tree().reload_current_scene()
	)
	vbox.add_child(btn_restart)

	var btn_hangar = Button.new()
	btn_hangar.text = "HANGARA DÖN"
	btn_hangar.custom_minimum_size = Vector2(220, 42)
	btn_hangar.pressed.connect(func():
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://scenes/hangar.tscn")
	)
	vbox.add_child(btn_hangar)

	var btn_quit = Button.new()
	btn_quit.text = "ÇIKIŞ"
	btn_quit.custom_minimum_size = Vector2(220, 42)
	btn_quit.pressed.connect(func():
		get_tree().quit()
	)
	vbox.add_child(btn_quit)

func _toggle_pause():
	_is_paused = not _is_paused
	get_tree().paused = _is_paused
	if is_instance_valid(_pause_overlay):
		_pause_overlay.visible = _is_paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _is_paused else Input.MOUSE_MODE_CAPTURED

func find_safe_tank_spawn() -> Vector3:
	var candidates = [Vector3.ZERO, Vector3(0, 0, 56), Vector3(0, 0, -56), Vector3(56, 0, 0), Vector3(-56, 0, 0)]
	for c in candidates:
		var blocked := false
		for n in get_tree().get_nodes_in_group("enemy"):
			if is_instance_valid(n) and n.global_position.distance_to(c) < 18.0:
				blocked = true
				break
		if not blocked:
			return Vector3(c.x, get_terrain_height(c.x, c.z) + 1.0, c.z)
	return Vector3(0.0, 1.0, 0.0)

func spawn_enemy_planes(count: int):
	for i in range(count):
		var phase = TAU * float(i) / float(count)
		var orbit_radius = randf_range(135.0, 180.0)
		var orbit_height = randf_range(130.0, 185.0)
		var plane = CharacterBody3D.new()
		plane.set_script(EnemyPlane)
		plane.position = Vector3(cos(phase) * orbit_radius, orbit_height, sin(phase) * orbit_radius)
		var tangent = Vector3(-sin(phase), 0.0, cos(phase))
		plane.rotation.y = atan2(-tangent.x, -tangent.z)
		add_child(plane)
		plane.setup(mats, self, phase, orbit_radius, orbit_height)

func _can_place_world_object(pos: Vector2, radius: float) -> bool:
	if abs(pos.x) + radius > ARENA_HALF_SIZE - 4.0 or abs(pos.y) + radius > ARENA_HALF_SIZE - 4.0:
		return false
	for zone in occupied_spawn_zones:
		var zone_pos: Vector2 = zone["position"]
		if pos.distance_to(zone_pos) < radius + float(zone["radius"]):
			return false
	for rect in building_rects:
		var closest = Vector2(
			clampf(pos.x, rect.position.x, rect.end.x),
			clampf(pos.y, rect.position.y, rect.end.y)
		)
		if pos.distance_to(closest) < radius:
			return false
	return true

func _reserve_world_object(pos: Vector2, radius: float):
	occupied_spawn_zones.append({"position": pos, "radius": radius})

func _find_open_spawn_position(min_dist: float, max_dist: float, radius: float) -> Vector2:
	for _attempt in range(48):
		var angle = randf() * TAU
		var dist = randf_range(min_dist, max_dist)
		var pos = Vector2(cos(angle) * dist, sin(angle) * dist)
		if _can_place_world_object(pos, radius):
			_reserve_world_object(pos, radius)
			return pos
	return Vector2.INF

func get_terrain_height(x: float, z: float) -> float:
	var box_dist = max(abs(x), abs(z))
	var city_blend = clamp((box_dist - 106.0) / 45.0, 0.0, 1.0)
	city_blend = city_blend * city_blend * (3.0 - 2.0 * city_blend)

	var h = (terrain_noise.get_noise_2d(x, z) + 0.35) * 18.0
	var ridge = clamp((box_dist - 190.0) / 90.0, 0.0, 1.0) * 14.0
	var terrain_height = max(0.0, h + ridge) * city_blend
	var airport_x_blend = clamp((abs(x) - 60.0) / 100.0, 0.0, 1.0)
	airport_x_blend = airport_x_blend * airport_x_blend * (3.0 - 2.0 * airport_x_blend)
	var airport_z_blend = clamp((abs(z - AIRFIELD_CENTER_Z) - AIRFIELD_RUNWAY_LENGTH * 0.5 - 100.0) / 250.0, 0.0, 1.0)
	airport_z_blend = airport_z_blend * airport_z_blend * (3.0 - 2.0 * airport_z_blend)
	var runway_flatten = (1.0 - airport_x_blend) * (1.0 - airport_z_blend)
	return terrain_height * (1.0 - runway_flatten)

func build_minimap_texture():
	var s = 128
	var img = Image.create(s, s, false, Image.FORMAT_RGBA8)
	for py in range(s):
		for px in range(s):
			var wx = (float(px) / (s - 1) * 2.0 - 1.0) * ARENA_HALF_SIZE
			var wz = (float(py) / (s - 1) * 2.0 - 1.0) * ARENA_HALF_SIZE
			var h = get_terrain_height(wx, wz)
			var h_right = get_terrain_height(wx + 4.0, wz)
			var h_down = get_terrain_height(wx, wz + 4.0)
			var shade = clamp((h_right - h) * 0.08 + (h_down - h) * 0.06, -0.18, 0.18)
			var elev_t = clamp(h / 24.0, 0.0, 1.0)
			var col = Color(0.18, 0.25, 0.14).lerp(Color(0.28, 0.34, 0.20), elev_t)
			col.r = clamp(col.r + shade, 0.05, 0.6)
			col.g = clamp(col.g + shade, 0.08, 0.65)
			col.b = clamp(col.b + shade * 0.7, 0.04, 0.5)
			img.set_pixel(px, py, col)
	minimap_terrain_tex = ImageTexture.create_from_image(img)

func build_terrain():
	var res = TERRAIN_RESOLUTION
	var size = TERRAIN_HALF_SIZE * 2.0
	var step = size / float(res)
	var half = TERRAIN_HALF_SIZE

	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Her köşe yüksekliği bir kez hesaplanır
	var heights := PackedFloat32Array()
	heights.resize((res + 1) * (res + 1))
	for gz in range(res + 1):
		for gx in range(res + 1):
			heights[gz * (res + 1) + gx] = get_terrain_height(-half + gx * step, -half + gz * step)

	for gz in range(res):
		for gx in range(res):
			var x0 = -half + gx * step
			var x1 = x0 + step
			var z0 = -half + gz * step
			var z1 = z0 + step

			var p00 = Vector3(x0, heights[gz * (res + 1) + gx], z0)
			var p10 = Vector3(x1, heights[gz * (res + 1) + gx + 1], z0)
			var p01 = Vector3(x0, heights[(gz + 1) * (res + 1) + gx], z1)
			var p11 = Vector3(x1, heights[(gz + 1) * (res + 1) + gx + 1], z1)

			var uv00 = Vector2(float(gx) / res, float(gz) / res) * 44.0
			var uv10 = Vector2(float(gx + 1) / res, float(gz) / res) * 44.0
			var uv01 = Vector2(float(gx) / res, float(gz + 1) / res) * 44.0
			var uv11 = Vector2(float(gx + 1) / res, float(gz + 1) / res) * 44.0

			st.set_uv(uv00); st.add_vertex(p00)
			st.set_uv(uv10); st.add_vertex(p10)
			st.set_uv(uv11); st.add_vertex(p11)

			st.set_uv(uv00); st.add_vertex(p00)
			st.set_uv(uv11); st.add_vertex(p11)
			st.set_uv(uv01); st.add_vertex(p01)

	st.generate_normals()
	var terrain_mesh = st.commit()

	var gmat = mats.terrain_shader_material

	var ground = StaticBody3D.new()
	var gm = MeshInstance3D.new()
	gm.mesh = terrain_mesh
	gm.material_override = gmat
	ground.add_child(gm)

	var gc = CollisionShape3D.new()
	gc.shape = terrain_mesh.create_trimesh_shape()
	ground.add_child(gc)
	add_child(ground)

func _commit_batched_boxes(st: SurfaceTool, mat: Material, cast_shadows := true, vis_end := 0.0):
	var mi = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(mi)

func _append_box(st: SurfaceTool, unit_box: BoxMesh, pos: Vector3, size: Vector3):
	var xf = Transform3D(Basis.from_scale(size), pos)
	st.append_from(unit_box, 0, xf)

func build_streets():
	var unit_box = BoxMesh.new()
	unit_box.size = Vector3.ONE

	var st_asphalt = SurfaceTool.new()
	st_asphalt.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_lines = SurfaceTool.new()
	st_lines.begin(Mesh.PRIMITIVE_TRIANGLES)

	var street_len = 200.0
	for off in [-56.0, 0.0, 56.0]:
		var w = 18.0 if off == 0.0 else 13.0
		_append_box(st_asphalt, unit_box, Vector3(off, 0.04, 0.0), Vector3(w, 0.08, street_len))
		_append_box(st_asphalt, unit_box, Vector3(0.0, 0.045, off), Vector3(street_len, 0.08, w))

		for d in range(-92, 96, 12):
			if abs(d) < 10 or abs(abs(d) - 56) < 8:
				continue
			_append_box(st_lines, unit_box, Vector3(off, 0.09, float(d)), Vector3(0.28, 0.02, 5.0))
			_append_box(st_lines, unit_box, Vector3(float(d), 0.095, off), Vector3(5.0, 0.02, 0.28))

	_commit_batched_boxes(st_asphalt, mats.mat_asphalt, false)
	_commit_batched_boxes(st_lines, GameMaterials.make_mat(Color(0.75, 0.72, 0.55), 0.8, 0.05), false)

func build_city_blocks():
	var unit_box = BoxMesh.new()
	unit_box.size = Vector3.ONE

	var st_conc = SurfaceTool.new()
	st_conc.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_brick = SurfaceTool.new()
	st_brick.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_win = SurfaceTool.new()
	st_win.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_hvac = SurfaceTool.new()
	st_hvac.begin(Mesh.PRIMITIVE_TRIANGLES)

	var buildings_body = StaticBody3D.new()
	add_child(buildings_body)

	var block_centers = [-80.0, -28.0, 28.0, 80.0]
	for bz in block_centers:
		for bx in block_centers:
			if abs(bx) == 28.0 and abs(bz) == 28.0 and randf() < 0.35:
				continue
			var count = 2 if abs(bx) < 50.0 and abs(bz) < 50.0 else 3
			for i in count:
				var px = bx + randf_range(-10.0, 10.0)
				var pz = bz + randf_range(-10.0, 10.0)
				if Vector2(px, pz).length() < 16.0:
					continue

				var floors = randi_range(3, 7)
				var w = randf_range(11.0, 16.0)
				var d = randf_range(11.0, 16.0)
				var floor_h = 3.4
				var total_h = floors * floor_h

				building_rects.append(Rect2(px - w * 0.5, pz - d * 0.5, w, d))

				var wall_st = st_conc if randf() < 0.6 else st_brick
				_append_box(wall_st, unit_box, Vector3(px, total_h * 0.5, pz), Vector3(w, total_h, d))
				_append_box(st_conc, unit_box, Vector3(px, total_h + 0.25, pz), Vector3(w + 0.5, 0.55, d + 0.5))
				_append_box(st_hvac, unit_box, Vector3(px + randf_range(-w * 0.15, w * 0.15), total_h + 1.1, pz + randf_range(-d * 0.15, d * 0.15)), Vector3(w * 0.3, 1.4, d * 0.3))

				for f in range(floors):
					var wy = f * floor_h + floor_h * 0.55
					_append_box(st_win, unit_box, Vector3(px, wy, pz), Vector3(w + 0.14, 1.35, d - 1.8))
					_append_box(st_win, unit_box, Vector3(px, wy, pz), Vector3(w - 1.8, 1.35, d + 0.14))

				var col = CollisionShape3D.new()
				var box = BoxShape3D.new()
				box.size = Vector3(w, total_h, d)
				col.shape = box
				col.position = Vector3(px, total_h * 0.5, pz)
				buildings_body.add_child(col)

	_commit_batched_boxes(st_conc, mats.mat_concrete, true)
	_commit_batched_boxes(st_brick, mats.mat_brick, true)
	_commit_batched_boxes(st_win, mats.mat_window, false, 320.0)
	_commit_batched_boxes(st_hvac, mats.mat_gunmetal, true, 220.0)

func build_arena_bounds():
	var wall_defs = [
		[Vector3(0, 14.0, -ARENA_HALF_SIZE), Vector3(ARENA_HALF_SIZE * 2.0, 36.0, 4.0)],
		[Vector3(0, 14.0, ARENA_HALF_SIZE), Vector3(ARENA_HALF_SIZE * 2.0, 36.0, 4.0)],
		[Vector3(-ARENA_HALF_SIZE, 14.0, 0), Vector3(4.0, 36.0, ARENA_HALF_SIZE * 2.0)],
		[Vector3(ARENA_HALF_SIZE, 14.0, 0), Vector3(4.0, 36.0, ARENA_HALF_SIZE * 2.0)],
	]
	for wd in wall_defs:
		var wall = StaticBody3D.new()
		wall.position = wd[0]
		wall.add_child(GameMaterials.make_box(wd[1], mats.mat_concrete))
		var col = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = wd[1]
		col.shape = box
		wall.add_child(col)
		add_child(wall)

func spawn_bunkers(count: int):
	for _i in count:
		var spawn_pos = _find_open_spawn_position(115.0, 175.0, 6.0)
		if spawn_pos == Vector2.INF:
			continue
		var bx = spawn_pos.x
		var bz = spawn_pos.y
		var by = get_terrain_height(bx, bz)

		var bunker = StaticBody3D.new()
		bunker.position = Vector3(bx, by, bz)
		bunker.rotation.y = atan2(bz, bx) + PI
		bunker_rects.append(Rect2(bx - 4.0, bz - 4.0, 8.0, 8.0))

		var wall_l = GameMaterials.make_box(Vector3(1.2, 2.8, 7.0), mats.mat_concrete)
		wall_l.position = Vector3(-3.2, 1.4, 0)
		bunker.add_child(wall_l)

		var wall_r = GameMaterials.make_box(Vector3(1.2, 2.8, 7.0), mats.mat_concrete)
		wall_r.position = Vector3(3.2, 1.4, 0)
		bunker.add_child(wall_r)

		var wall_b = GameMaterials.make_box(Vector3(7.6, 2.8, 1.2), mats.mat_concrete)
		wall_b.position = Vector3(0, 1.4, 3.0)
		bunker.add_child(wall_b)

		var roof = GameMaterials.make_box(Vector3(8.2, 0.7, 7.8), mats.mat_concrete)
		roof.position = Vector3(0, 3.1, 0)
		bunker.add_child(roof)

		var col = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = Vector3(8.0, 3.5, 7.6)
		col.shape = box
		col.position.y = 1.75
		bunker.add_child(col)
		add_child(bunker)

func spawn_hedgehogs(count: int):
	var beam_mesh = BoxMesh.new()
	beam_mesh.size = Vector3(0.22, 2.6, 0.22)
	beam_mesh.material = mats.mat_gunmetal

	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = beam_mesh
	mm.instance_count = count * 3

	var hh_body = StaticBody3D.new()
	add_child(hh_body)

	var rots = [Vector3(45, 0, 35), Vector3(-45, 60, -35), Vector3(35, -60, 45)]
	var idx = 0
	for _i in count:
		var spawn_pos = _find_open_spawn_position(95.0, 155.0, 2.5)
		if spawn_pos == Vector2.INF:
			continue
		var hx = spawn_pos.x
		var hz = spawn_pos.y
		var hy = get_terrain_height(hx, hz)
		var yaw = randf() * TAU
		var base_pos = Vector3(hx, hy + 0.8, hz)

		for r in rots:
			var b = Basis.from_euler(Vector3(deg_to_rad(r.x), yaw + deg_to_rad(r.y), deg_to_rad(r.z)))
			mm.set_instance_transform(idx, Transform3D(b, base_pos))
			idx += 1

		var col = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = Vector3(1.8, 1.8, 1.8)
		col.shape = box
		col.position = base_pos
		hh_body.add_child(col)

	mm.instance_count = idx
	var mmi = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.visibility_range_end = 340.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(mmi)

func _make_organic_boulder_mesh() -> ArrayMesh:
	var sph = SphereMesh.new()
	sph.radius = 1.0
	sph.height = 1.7
	sph.radial_segments = 12
	sph.rings = 7
	var mdt = MeshDataTool.new()
	var arr_mesh = ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sph.get_mesh_arrays())
	mdt.create_from_surface(arr_mesh, 0)
	var n = FastNoiseLite.new()
	n.seed = 99
	n.frequency = 0.7
	for vi in range(mdt.get_vertex_count()):
		var v = mdt.get_vertex(vi)
		var disp = 1.0 + n.get_noise_3dv(v) * 0.35
		mdt.set_vertex(vi, v * disp)
	arr_mesh.clear_surfaces()
	mdt.commit_to_surface(arr_mesh)
	var st = SurfaceTool.new()
	st.create_from(arr_mesh, 0)
	st.generate_normals()
	var out = st.commit()
	out.surface_set_material(0, mats.mat_rock)
	return out

func spawn_obstacles(count: int):
	var rock_count = count / 2
	var barrier_count = count - rock_count

	var rock_mesh = _make_organic_boulder_mesh()
	var mm_rocks = MultiMesh.new()
	mm_rocks.transform_format = MultiMesh.TRANSFORM_3D
	mm_rocks.mesh = rock_mesh
	mm_rocks.instance_count = rock_count

	var barrier_mesh = BoxMesh.new()
	barrier_mesh.size = Vector3(1.0, 1.0, 1.0)
	barrier_mesh.material = mats.mat_concrete
	var mm_barriers = MultiMesh.new()
	mm_barriers.transform_format = MultiMesh.TRANSFORM_3D
	mm_barriers.mesh = barrier_mesh
	mm_barriers.instance_count = barrier_count

	var obs_body = StaticBody3D.new()
	add_child(obs_body)

	var r_idx = 0
	var b_idx = 0
	for _i in count:
		var is_barrier = _i % 2 == 0 and b_idx < barrier_count
		var size := Vector3.ZERO
		var sx := 0.0
		var sy := 0.0
		var sz := 0.0
		var radius: float
		if is_barrier:
			size = Vector3(randf_range(4.0, 7.0), randf_range(1.6, 2.6), randf_range(1.4, 2.2))
			radius = Vector2(size.x, size.z).length() * 0.5
		else:
			sx = randf_range(2.2, 4.2)
			sy = randf_range(1.6, 3.2)
			sz = randf_range(2.2, 4.2)
			radius = max(sx, sz)
		var spawn_pos = _find_open_spawn_position(108.0, ARENA_HALF_SIZE - 25.0, radius)
		if spawn_pos == Vector2.INF:
			continue
		var ox = spawn_pos.x
		var oz = spawn_pos.y
		var oy = get_terrain_height(ox, oz)

		if is_barrier and b_idx < barrier_count:
			var yaw = randf_range(-0.5, 0.5)
			var xf = Transform3D(Basis.from_euler(Vector3(0, yaw, 0)).scaled(size), Vector3(ox, oy + size.y * 0.45, oz))
			mm_barriers.set_instance_transform(b_idx, xf)
			b_idx += 1

			var col = CollisionShape3D.new()
			var box = BoxShape3D.new()
			box.size = size
			col.shape = box
			col.transform = Transform3D(Basis.from_euler(Vector3(0, yaw, 0)), Vector3(ox, oy + size.y * 0.45, oz))
			obs_body.add_child(col)
		else:
			var yaw = randf() * TAU
			var xf = Transform3D(Basis.from_euler(Vector3(0, yaw, 0)).scaled(Vector3(sx, sy, sz)), Vector3(ox, oy + sy * 0.35, oz))
			mm_rocks.set_instance_transform(r_idx, xf)
			r_idx += 1

			var col = CollisionShape3D.new()
			var sph = SphereShape3D.new()
			sph.radius = max(sx, sz) * 0.85
			col.shape = sph
			col.position = Vector3(ox, oy + sy * 0.35, oz)
			obs_body.add_child(col)

	mm_rocks.instance_count = r_idx
	mm_barriers.instance_count = b_idx
	var mmi_r = MultiMeshInstance3D.new()
	mmi_r.multimesh = mm_rocks
	mmi_r.visibility_range_end = 420.0
	mmi_r.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(mmi_r)

	var mmi_b = MultiMeshInstance3D.new()
	mmi_b.multimesh = mm_barriers
	mmi_b.visibility_range_end = 420.0
	mmi_b.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(mmi_b)

func spawn_trees(count: int):
	var trunk_mesh = CylinderMesh.new()
	trunk_mesh.top_radius = 0.28
	trunk_mesh.bottom_radius = 0.35
	trunk_mesh.height = 3.8
	trunk_mesh.radial_segments = 8
	trunk_mesh.material = mats.mat_wood

	var cone_mesh = CylinderMesh.new()
	cone_mesh.top_radius = 0.04
	cone_mesh.bottom_radius = 2.2
	cone_mesh.height = 3.2
	cone_mesh.radial_segments = 8
	cone_mesh.material = mats.foliage_shader_material

	var mm_trunks = MultiMesh.new()
	mm_trunks.transform_format = MultiMesh.TRANSFORM_3D
	mm_trunks.mesh = trunk_mesh
	mm_trunks.instance_count = count

	var mm_cones = MultiMesh.new()
	mm_cones.transform_format = MultiMesh.TRANSFORM_3D
	mm_cones.mesh = cone_mesh
	mm_cones.instance_count = count * 3

	var trees_body = StaticBody3D.new()
	trees_body.add_to_group("no_cam_clip")
	add_child(trees_body)

	var cone_idx = 0
	var tree_idx = 0
	for _i in count:
		var s = randf_range(0.9, 1.65)
		var spawn_pos = _find_open_spawn_position(115.0, ARENA_HALF_SIZE - 14.0, 2.2 * s)
		if spawn_pos == Vector2.INF:
			continue
		var tx = spawn_pos.x
		var tz = spawn_pos.y
		var ty = get_terrain_height(tx, tz)

		mm_trunks.set_instance_transform(tree_idx, Transform3D(Basis.from_scale(Vector3(s, s, s)), Vector3(tx, ty + 1.9 * s, tz)))
		tree_idx += 1

		for tier in range(3):
			var cs = s * (1.0 - tier * 0.22)
			var cy = ty + (3.5 + tier * 1.65) * s
			mm_cones.set_instance_transform(cone_idx, Transform3D(Basis.from_scale(Vector3(cs, s, cs)), Vector3(tx, cy, tz)))
			cone_idx += 1

		var col = CollisionShape3D.new()
		var cyl = CylinderShape3D.new()
		cyl.radius = 0.4 * s
		cyl.height = 3.8 * s
		col.shape = cyl
		col.position = Vector3(tx, ty + 1.9 * s, tz)
		trees_body.add_child(col)

	mm_trunks.instance_count = tree_idx
	mm_cones.instance_count = cone_idx
	var mmi_t = MultiMeshInstance3D.new()
	mmi_t.multimesh = mm_trunks
	mmi_t.visibility_range_end = 420.0
	mmi_t.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(mmi_t)

	var mmi_c = MultiMeshInstance3D.new()
	mmi_c.multimesh = mm_cones
	mmi_c.visibility_range_end = 420.0
	mmi_c.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(mmi_c)

func spawn_targets(count: int, around_pos: Vector3):
	var street_lanes = [-56.0, 0.0, 56.0]
	var classes = ["light", "medium", "heavy", "medium", "light", "heavy"]

	for i in count:
		var spawn_pos := Vector2.INF
		for _attempt in range(48):
			var tx: float
			var tz: float
			var lane = street_lanes[randi() % street_lanes.size()]
			if randf() < 0.65:
				if randf() < 0.5:
					tx = lane + randf_range(-3.0, 3.0)
					tz = randf_range(-90.0, 90.0)
				else:
					tx = randf_range(-90.0, 90.0)
					tz = lane + randf_range(-3.0, 3.0)
			else:
				var angle = randf() * TAU
				var dist = randf_range(110.0, 175.0)
				tx = cos(angle) * dist
				tz = sin(angle) * dist

			if Vector2(tx - around_pos.x, tz - around_pos.z).length() < 36.0:
				tx += 45.0 if tx >= 0.0 else -45.0
			var candidate = Vector2(tx, tz)
			if _can_place_world_object(candidate, 6.0):
				spawn_pos = candidate
				_reserve_world_object(candidate, 6.0)
				break
		if spawn_pos == Vector2.INF:
			continue
		var tx = spawn_pos.x
		var tz = spawn_pos.y

		var ty = get_terrain_height(tx, tz) + 1.2
		var bot = CharacterBody3D.new()
		bot.set_script(EnemyTank)
		bot.setup(mats, self, classes[i % classes.size()])
		bot.position = Vector3(tx, ty, tz)
		bot.rotation.y = randf() * TAU
		add_child(bot)

func build_airfield():
	var af_pos = Vector3(0.0, 0.0, AIRFIELD_CENTER_Z)
	var af_body = StaticBody3D.new()
	af_body.position = af_pos
	add_child(af_body)

	var runway = GameMaterials.make_box(Vector3(42.0, 0.4, AIRFIELD_RUNWAY_LENGTH), mats.mat_asphalt)
	runway.position = Vector3(0.0, 0.2, 0.0)
	af_body.add_child(runway)

	var col = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(50.0, 1.0, AIRFIELD_RUNWAY_LENGTH + 20.0)
	col.shape = box
	col.position = Vector3(0.0, -0.1, 0.0)
	af_body.add_child(col)

	var line_mat = GameMaterials.make_mat(Color(0.88, 0.85, 0.7), 0.7, 0.0)
	var unit_box = BoxMesh.new()
	unit_box.size = Vector3.ONE
	var st_stripes = SurfaceTool.new()
	st_stripes.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(-60, 61):
		_append_box(st_stripes, unit_box, af_pos + Vector3(0.0, 0.22, float(i) * 12.5), Vector3(0.6, 0.44, 6.0))
	_commit_batched_boxes(st_stripes, line_mat)
