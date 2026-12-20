extends RefCounted


var dust_left: CPUParticles3D
var dust_right: CPUParticles3D
var exhaust_left: CPUParticles3D
var exhaust_right: CPUParticles3D

var left_wheels: Array[Node3D] = []
var right_wheels: Array[Node3D] = []

var outer_meshes: Array[MeshInstance3D] = []
var outer_orig_mats: Array[Material] = []

func spin_wheels(left_speed: float, right_speed: float, delta: float):
	var left_rot = -(left_speed / 0.42) * delta
	var right_rot = -(right_speed / 0.42) * delta
	for w in left_wheels:
		w.rotation.x += left_rot
	for w in right_wheels:
		w.rotation.x += right_rot

func turn_into_wreck(parent_tank: Node3D, mats: GameMaterials):
	var charred_mat = GameMaterials.make_mat(Color(0.08, 0.08, 0.08), 0.95, 0.15)
	for m in outer_meshes:
		if is_instance_valid(m):
			m.material_override = charred_mat
	dust_left.emitting = false
	dust_right.emitting = false
	exhaust_left.emitting = false
	exhaust_right.emitting = false

	var fire = CPUParticles3D.new()
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire.amount = 10
	fire.lifetime = 0.75
	fire.direction = Vector3.UP
	fire.spread = 28.0
	fire.gravity = Vector3(0, 3.0, 0)
	fire.initial_velocity_min = 1.5
	fire.initial_velocity_max = 4.0
	fire.scale_amount_min = 1.2
	fire.scale_amount_max = 2.4
	fire.color_ramp = GameMaterials.make_grad(
		[Color(1.0, 0.85, 0.3, 0.9), Color(1.0, 0.35, 0.05, 0.7), Color(0.2, 0.1, 0.05, 0.0)],
		[0.0, 0.45, 1.0]
	)
	fire.mesh = mats.make_particle_quad(1.4, true)
	fire.position = Vector3(0, 1.5, 0)
	parent_tank.add_child(fire)

	var smoke = CPUParticles3D.new()
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.amount = 12
	smoke.lifetime = 2.6
	smoke.direction = Vector3.UP
	smoke.spread = 25.0
	smoke.gravity = Vector3(0, 2.2, 0)
	smoke.initial_velocity_min = 2.0
	smoke.initial_velocity_max = 4.5
	smoke.scale_amount_min = 1.8
	smoke.scale_amount_max = 4.2
	smoke.scale_amount_curve = GameMaterials.make_curve([Vector2(0.0, 0.4), Vector2(1.0, 1.5)])
	smoke.color_ramp = GameMaterials.make_grad(
		[Color(0.12, 0.12, 0.12, 0.0), Color(0.1, 0.1, 0.1, 0.65), Color(0.18, 0.18, 0.18, 0.0)],
		[0.0, 0.25, 1.0]
	)
	smoke.mesh = mats.make_particle_quad(2.0, true)
	smoke.position = Vector3(0, 1.9, 0)
	parent_tank.add_child(smoke)

