class_name GameMaterials
extends RefCounted

const PBR_SHADER = preload("res://shaders/material_pbr.gdshader")
const TERRAIN_SHADER = preload("res://shaders/terrain.gdshader")
const FOLIAGE_SHADER = preload("res://shaders/foliage.gdshader")

var mat_armor: StandardMaterial3D
var mat_armor_dark: StandardMaterial3D
var mat_gunmetal: StandardMaterial3D
var mat_track: StandardMaterial3D
var mat_concrete: StandardMaterial3D
var mat_asphalt: StandardMaterial3D
var mat_brick: StandardMaterial3D
var mat_window: StandardMaterial3D
var mat_rock: StandardMaterial3D
var mat_wood: StandardMaterial3D
var mat_foliage: StandardMaterial3D
var mat_target_plate: StandardMaterial3D
var mat_target_mark: StandardMaterial3D
var soft_particle_tex: GradientTexture2D
var _particle_quad_cache: Dictionary = {}
var _shader_material_cache: Dictionary = {}
var _shell_visual_cache: Dictionary = {}
var _mg_tracer_mesh: CylinderMesh
var _mg_tracer_mat: StandardMaterial3D
var _debris_box_mesh: BoxMesh
var terrain_shader_material: ShaderMaterial
var foliage_shader_material: ShaderMaterial

func _init():
	_build_all()

func _build_all():
	terrain_shader_material = make_shader_material(TERRAIN_SHADER, Color(0.34, 0.38, 0.23), 0.90, 0.0)
	terrain_shader_material.set_shader_parameter("rock_color", Color(0.42, 0.36, 0.26, 1.0))
	terrain_shader_material.set_shader_parameter("dry_color", Color(0.46, 0.40, 0.28, 1.0))
	foliage_shader_material = make_shader_material(FOLIAGE_SHADER, Color(0.16, 0.24, 0.10), 0.82, 0.0)
	foliage_shader_material.set_shader_parameter("highlight_color", Color(0.28, 0.36, 0.16, 1.0))
	soft_particle_tex = GradientTexture2D.new()
	soft_particle_tex.width = 64
	soft_particle_tex.height = 64
	soft_particle_tex.fill = GradientTexture2D.FILL_RADIAL
	soft_particle_tex.fill_from = Vector2(0.5, 0.5)
	soft_particle_tex.fill_to = Vector2(0.5, 0.0)
	soft_particle_tex.gradient = make_grad(
		[Color(1, 1, 1, 1), Color(1, 1, 1, 0.65), Color(1, 1, 1, 0.15), Color(1, 1, 1, 0)],
		[0.0, 0.35, 0.72, 1.0]
	)

	var steel_normal = make_noise_tex(101, 0.28, 2, 128, true, 1.2)

	mat_armor = StandardMaterial3D.new()
	mat_armor.albedo_color = Color(0.28, 0.32, 0.23)
	mat_armor.normal_enabled = true
	mat_armor.normal_texture = steel_normal
	mat_armor.normal_scale = 0.12
	mat_armor.roughness = 0.44
	mat_armor.metallic = 0.42
	mat_armor.rim_enabled = true
	mat_armor.rim = 0.18
	mat_armor.rim_tint = 0.35

	mat_armor_dark = StandardMaterial3D.new()
	mat_armor_dark.albedo_color = Color(0.21, 0.24, 0.17)
	mat_armor_dark.normal_enabled = true
	mat_armor_dark.normal_texture = steel_normal
	mat_armor_dark.normal_scale = 0.12
	mat_armor_dark.roughness = 0.48
	mat_armor_dark.metallic = 0.46

	mat_gunmetal = StandardMaterial3D.new()
	mat_gunmetal.albedo_color = Color(0.16, 0.17, 0.18)
	mat_gunmetal.roughness = 0.42
	mat_gunmetal.metallic = 0.82

	var track_grad = make_grad([Color(0.08, 0.08, 0.08), Color(0.18, 0.16, 0.13)], [0.0, 1.0])
	mat_track = StandardMaterial3D.new()
	mat_track.albedo_texture = make_noise_tex(303, 0.15, 2, 64, false, 0.0, track_grad, FastNoiseLite.TYPE_CELLULAR)
	mat_track.roughness = 0.85
	mat_track.metallic = 0.35

	var conc_grad = make_grad([Color(0.52, 0.46, 0.38), Color(0.66, 0.58, 0.48), Color(0.46, 0.41, 0.34)], [0.0, 0.6, 1.0])
	mat_concrete = StandardMaterial3D.new()
	mat_concrete.albedo_texture = make_noise_tex(401, 0.06, 2, 128, false, 0.0, conc_grad)
	mat_concrete.roughness = 0.9
	mat_concrete.metallic = 0.02

	var asp_grad = make_grad([Color(0.13, 0.13, 0.14), Color(0.20, 0.19, 0.19)], [0.0, 1.0])
	mat_asphalt = StandardMaterial3D.new()
	mat_asphalt.albedo_texture = make_noise_tex(411, 0.14, 2, 64, false, 0.0, asp_grad)
	mat_asphalt.roughness = 0.9
	mat_asphalt.metallic = 0.03

	var brick_grad = make_grad([Color(0.48, 0.35, 0.27), Color(0.58, 0.44, 0.34), Color(0.38, 0.28, 0.22)], [0.0, 0.55, 1.0])
	mat_brick = StandardMaterial3D.new()
	mat_brick.albedo_texture = make_noise_tex(421, 0.09, 2, 128, false, 0.0, brick_grad)
	mat_brick.roughness = 0.92

	mat_window = make_mat(Color(0.08, 0.11, 0.14), 0.15, 0.85)

	var rock_grad = make_grad([Color(0.38, 0.33, 0.27), Color(0.52, 0.45, 0.36), Color(0.32, 0.28, 0.23)], [0.0, 0.5, 1.0])
	mat_rock = StandardMaterial3D.new()
	mat_rock.albedo_texture = make_noise_tex(501, 0.05, 3, 128, false, 0.0, rock_grad)
	mat_rock.roughness = 0.94
	mat_rock.metallic = 0.02

	var bark_grad = make_grad([Color(0.2, 0.14, 0.1), Color(0.32, 0.23, 0.16)], [0.0, 1.0])
	mat_wood = StandardMaterial3D.new()
	mat_wood.albedo_texture = make_noise_tex(701, 0.12, 2, 64, false, 0.0, bark_grad)
	mat_wood.roughness = 0.95

	var leaf_grad = make_grad([Color(0.11, 0.18, 0.09), Color(0.19, 0.26, 0.13)], [0.0, 1.0])
	mat_foliage = StandardMaterial3D.new()
	mat_foliage.albedo_texture = make_noise_tex(703, 0.1, 2, 64, false, 0.0, leaf_grad)
	mat_foliage.roughness = 0.88

	var rust_grad = make_grad([Color(0.28, 0.16, 0.12), Color(0.42, 0.22, 0.15), Color(0.22, 0.20, 0.19)], [0.0, 0.5, 1.0])
	mat_target_plate = StandardMaterial3D.new()
	mat_target_plate.albedo_texture = make_noise_tex(601, 0.06, 2, 64, false, 0.0, rust_grad)
	mat_target_plate.roughness = 0.72
	mat_target_plate.metallic = 0.55

	mat_target_mark = make_mat(Color(0.68, 0.18, 0.14), 0.65, 0.15)

static func make_noise_tex(seed_val: int, freq: float, octaves: int, size := 256, as_normal := false, bump := 6.0, ramp: Gradient = null, noise_type := FastNoiseLite.TYPE_SIMPLEX_SMOOTH) -> NoiseTexture2D:
	var noise = FastNoiseLite.new()
	noise.seed = seed_val
	noise.noise_type = noise_type
	noise.frequency = freq
	noise.fractal_octaves = octaves

	var tex = NoiseTexture2D.new()
	tex.width = size
	tex.height = size
	tex.seamless = true
	tex.noise = noise
	if as_normal:
		tex.as_normal_map = true
		tex.bump_strength = bump
	elif ramp != null:
		tex.color_ramp = ramp
	return tex

static func make_grad(colors: Array, offsets: Array) -> Gradient:
	var g = Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	return g

static func make_curve(points: Array) -> Curve:
	var c = Curve.new()
	for p in points:
		c.add_point(p)
	return c

static func make_mat(color: Color, roughness := 0.7, metallic := 0.15, emission := Color.BLACK, emission_energy := 0.0) -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat

func make_shader_material(shader: Shader, color: Color, roughness := 0.7, metallic := 0.15) -> ShaderMaterial:
	var key = "%s|%s|%.3f|%.3f" % [shader.resource_path, str(color), roughness, metallic]
	if _shader_material_cache.has(key):
		return _shader_material_cache[key]
	var mat = ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("roughness", roughness)
	mat.set_shader_parameter("metallic", metallic)
	_shader_material_cache[key] = mat
	return mat

func make_particle_quad(size := 1.0, unshaded := false) -> QuadMesh:
	var key := "%s_%s" % [str(size), str(unshaded)]
	if _particle_quad_cache.has(key):
		return _particle_quad_cache[key]
	var q = QuadMesh.new()
	q.size = Vector2(size, size)
	var mat = StandardMaterial3D.new()
	mat.albedo_texture = soft_particle_tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = mat
	_particle_quad_cache[key] = q
	return q

func get_mg_tracer_mesh() -> CylinderMesh:
	if _mg_tracer_mesh == null:
		_mg_tracer_mesh = CylinderMesh.new()
		_mg_tracer_mesh.top_radius = 0.025
		_mg_tracer_mesh.bottom_radius = 0.045
		_mg_tracer_mesh.height = 1.4
		_mg_tracer_mesh.radial_segments = 6
	return _mg_tracer_mesh

func get_mg_tracer_mat() -> StandardMaterial3D:
	if _mg_tracer_mat == null:
		_mg_tracer_mat = make_mat(Color(1.0, 0.85, 0.3), 0.2, 0.0, Color(1.0, 0.72, 0.15), 3.5)
	return _mg_tracer_mat

func get_debris_box_mesh() -> BoxMesh:
	if _debris_box_mesh == null:
		_debris_box_mesh = BoxMesh.new()
		_debris_box_mesh.size = Vector3(0.22, 0.22, 0.22)
		_debris_box_mesh.material = mat_rock
	return _debris_box_mesh

func get_shell_visual(kind: String, tracer_color: Color) -> Dictionary:
	var key := "%s|%s" % [kind, str(tracer_color)]
	if _shell_visual_cache.has(key):
		return _shell_visual_cache[key]

	var body_col := Color(0.24, 0.27, 0.30)
	if kind == "APHE":
		body_col = Color(0.24, 0.28, 0.21)
	elif kind == "HE":
		body_col = Color(0.32, 0.37, 0.22)
	var body_mesh := CylinderMesh.new()
	body_mesh.top_radius = 0.11
	body_mesh.bottom_radius = 0.11
	body_mesh.height = 0.65
	body_mesh.radial_segments = 10

	var band_col := Color(0.75, 0.45, 0.2) if kind == "AP" else (Color(0.95, 0.8, 0.2) if kind == "APHE" else Color(0.88, 0.22, 0.15))
	var band_mesh := CylinderMesh.new()
	band_mesh.top_radius = 0.118
	band_mesh.bottom_radius = 0.118
	band_mesh.height = 0.09
	band_mesh.radial_segments = 10

	var nose_col := Color(0.75, 0.80, 0.85) if kind == "AP" else (Color(0.32, 0.36, 0.28) if kind == "APHE" else Color(0.95, 0.82, 0.22))
	var nose_h := 0.42 if kind == "AP" else (0.36 if kind == "APHE" else 0.26)
	var nose_mesh := CylinderMesh.new()
	nose_mesh.top_radius = 0.015 if kind != "HE" else 0.045
	nose_mesh.bottom_radius = 0.11
	nose_mesh.height = nose_h
	nose_mesh.radial_segments = 10

	var tracer_mesh := CylinderMesh.new()
	tracer_mesh.top_radius = 0.075
	tracer_mesh.bottom_radius = 0.075
	tracer_mesh.height = 0.55
	tracer_mesh.radial_segments = 8

	var data := {
		"body_mesh": body_mesh,
		"body_mat": make_mat(body_col, 0.35, 0.75),
		"band_mesh": band_mesh,
		"band_mat": make_mat(band_col, 0.4, 0.6),
		"nose_mesh": nose_mesh,
		"nose_mat": make_mat(nose_col, 0.3, 0.7),
		"nose_h": nose_h,
		"tracer_mesh": tracer_mesh,
		"tracer_mat": make_mat(tracer_color, 0.2, 0.0, tracer_color, 3.8),
	}
	_shell_visual_cache[key] = data
	return data

static func make_box(size: Vector3, mat: Material) -> MeshInstance3D:
	var m = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = size
	m.mesh = box
	m.material_override = mat
	return m

static func make_cyl(radius: float, height: float, mat: Material, radial_segments := 18) -> MeshInstance3D:
	var m = MeshInstance3D.new()
	var cyl = CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = radial_segments
	m.mesh = cyl
	m.material_override = mat
	return m

static func make_cone(bottom_radius: float, height: float, mat: Material, radial_segments := 12) -> MeshInstance3D:
	var m = MeshInstance3D.new()
	var cyl = CylinderMesh.new()
	cyl.top_radius = 0.02
	cyl.bottom_radius = bottom_radius
	cyl.height = height
	cyl.radial_segments = radial_segments
	m.mesh = cyl
	m.material_override = mat
	return m

static func make_sphere(radius: float, mat: Material, radial_segments := 18, rings := 10) -> MeshInstance3D:
	var m = MeshInstance3D.new()
	var sph = SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	sph.radial_segments = radial_segments
	sph.rings = rings
	m.mesh = sph
	m.material_override = mat
	return m

static func make_capsule(radius: float, height: float, mat: Material, radial_segments := 14, rings := 6) -> MeshInstance3D:
	var m = MeshInstance3D.new()
	var cap = CapsuleMesh.new()
	cap.radius = radius
	cap.height = height
	cap.radial_segments = radial_segments
	cap.rings = rings
	m.mesh = cap
	m.material_override = mat
	return m
