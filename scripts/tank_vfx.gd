extends RefCounted

const GameMaterials = preload("res://scripts/game_materials.gd")

static func make_dust_emitter(mats: GameMaterials) -> CPUParticles3D:
	var p = CPUParticles3D.new()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.amount = 10
	p.lifetime = 0.85
	p.emitting = false
	p.direction = Vector3(0, 0.55, 1.0)
	p.spread = 28.0
	p.gravity = Vector3(0, 0.35, 0)
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.8
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.9
	p.scale_amount_curve = GameMaterials.make_curve([Vector2(0.0, 0.4), Vector2(1.0, 1.3)])
	p.color_ramp = GameMaterials.make_grad(
		[Color(0.50, 0.45, 0.36, 0.0), Color(0.50, 0.45, 0.36, 0.28), Color(0.45, 0.41, 0.34, 0.0)],
		[0.0, 0.25, 1.0]
	)
	p.mesh = mats.make_particle_quad(1.4, true)
	return p

static func make_exhaust_emitter(mats: GameMaterials) -> CPUParticles3D:
	var p = CPUParticles3D.new()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.amount = 6
	p.lifetime = 0.75
	p.emitting = true
	p.direction = Vector3(0, 0.4, 1.0)
	p.spread = 18.0
	p.gravity = Vector3(0, 1.2, 0)
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.0
	p.scale_amount_min = 0.35
	p.scale_amount_max = 0.85
	p.scale_amount_curve = GameMaterials.make_curve([Vector2(0.0, 0.35), Vector2(1.0, 1.2)])
	p.color_ramp = GameMaterials.make_grad(
		[Color(0.20, 0.20, 0.20, 0.28), Color(0.25, 0.25, 0.25, 0.12), Color(0.3, 0.3, 0.3, 0.0)],
		[0.0, 0.45, 1.0]
	)
	p.mesh = mats.make_particle_quad(0.7, true)
	return p

static func make_shell_trail(mats: GameMaterials) -> CPUParticles3D:
	var trail = CPUParticles3D.new()
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.amount = 12
	trail.lifetime = 0.4
	trail.local_coords = false
	trail.direction = Vector3.ZERO
	trail.spread = 8.0
	trail.gravity = Vector3(0, 0.3, 0)
	trail.initial_velocity_min = 0.2
	trail.initial_velocity_max = 0.7
	trail.scale_amount_min = 0.25
	trail.scale_amount_max = 0.55
	trail.scale_amount_curve = GameMaterials.make_curve([Vector2(0.0, 0.4), Vector2(1.0, 1.3)])
	trail.color_ramp = GameMaterials.make_grad(
		[Color(0.85, 0.78, 0.65, 0.45), Color(0.55, 0.55, 0.55, 0.18), Color(0.45, 0.45, 0.45, 0.0)],
		[0.0, 0.4, 1.0]
	)
	trail.mesh = mats.make_particle_quad(0.55, true)
	return trail

static func _get_fx_parent(owner_node: Node) -> Node:
	if not is_instance_valid(owner_node) or not owner_node.is_inside_tree():
		return null
	var tree := owner_node.get_tree()
	if tree == null:
		return null
	return tree.current_scene

static func spawn_muzzle_flash(owner_node: Node, mats: GameMaterials, pos: Vector3, dir: Vector3):
	var parent = _get_fx_parent(owner_node)
	if parent == null:
		return
	var flash = OmniLight3D.new()
	flash.shadow_enabled = false
	flash.light_color = Color(1.0, 0.72, 0.35)
	flash.light_energy = 5.5
	flash.omni_range = 12.0
	flash.position = pos
	parent.add_child(flash)

	var blast = CPUParticles3D.new()
	blast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blast.one_shot = true
	blast.explosiveness = 1.0
	blast.amount = 7
	blast.lifetime = 0.16
	blast.direction = dir
	blast.spread = 22.0
	blast.gravity = Vector3.ZERO
	blast.initial_velocity_min = 8.0
	blast.initial_velocity_max = 17.0
	blast.scale_amount_min = 0.9
	blast.scale_amount_max = 1.6
	blast.color_ramp = GameMaterials.make_grad(
		[Color(1.0, 0.95, 0.75, 0.95), Color(1.0, 0.55, 0.15, 0.6), Color(0.4, 0.2, 0.1, 0.0)],
		[0.0, 0.45, 1.0]
	)
	blast.mesh = mats.make_particle_quad(1.1, true)
	blast.position = pos
	parent.add_child(blast)
	blast.emitting = true

	var m_smoke = CPUParticles3D.new()
	m_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m_smoke.one_shot = true
	m_smoke.explosiveness = 0.95
	m_smoke.amount = 8
	m_smoke.lifetime = 1.0
	m_smoke.direction = dir
	m_smoke.spread = 35.0
	m_smoke.gravity = Vector3(0, 0.9, 0)
	m_smoke.initial_velocity_min = 3.0
	m_smoke.initial_velocity_max = 8.0
	m_smoke.damping_min = 4.0
	m_smoke.damping_max = 7.0
	m_smoke.scale_amount_min = 0.9
	m_smoke.scale_amount_max = 2.1
	m_smoke.scale_amount_curve = GameMaterials.make_curve([Vector2(0.0, 0.35), Vector2(1.0, 1.3)])
	m_smoke.color_ramp = GameMaterials.make_grad(
		[Color(0.55, 0.53, 0.50, 0.45), Color(0.42, 0.41, 0.40, 0.2), Color(0.35, 0.35, 0.35, 0.0)],
		[0.0, 0.45, 1.0]
	)
	m_smoke.mesh = mats.make_particle_quad(1.3, true)
	m_smoke.position = pos
	parent.add_child(m_smoke)
	m_smoke.emitting = true

	var tw = parent.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.12)
	tw.tween_callback(flash.queue_free)

	parent.get_tree().create_timer(1.2).timeout.connect(func():
		if is_instance_valid(blast): blast.queue_free()
		if is_instance_valid(m_smoke): m_smoke.queue_free()
	)

static func spawn_ricochet(owner_node: Node, mats: GameMaterials, pos: Vector3, normal: Vector3):
	var parent = _get_fx_parent(owner_node)
	if parent == null:
		return
	var sparks = CPUParticles3D.new()
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = 12
	sparks.lifetime = 0.4
	sparks.direction = normal
	sparks.spread = 38.0
	sparks.gravity = Vector3(0, -16.0, 0)
	sparks.initial_velocity_min = 12.0
	sparks.initial_velocity_max = 24.0
	sparks.scale_amount_min = 0.4
	sparks.scale_amount_max = 0.85
	sparks.color_ramp = GameMaterials.make_grad(
		[Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.55, 0.15, 0.85), Color(0.4, 0.15, 0.05, 0.0)],
		[0.0, 0.5, 1.0]
	)
	sparks.mesh = mats.make_particle_quad(0.28, true)
	sparks.position = pos
	parent.add_child(sparks)
	sparks.emitting = true
	parent.get_tree().create_timer(0.6).timeout.connect(func():
		if is_instance_valid(sparks): sparks.queue_free()
	)

static func spawn_explosion(owner_node: Node, mats: GameMaterials, pos: Vector3, blast_scale := 1.0):
	var parent = _get_fx_parent(owner_node)
	if parent == null:
		return
	var light = OmniLight3D.new()
	light.shadow_enabled = false
	light.light_color = Color(1.0, 0.55, 0.18)
	light.light_energy = 7.0 * blast_scale
	light.omni_range = 20.0 * blast_scale
	light.position = pos + Vector3(0, 0.8, 0)
	parent.add_child(light)

	var fireball = CPUParticles3D.new()
	fireball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fireball.one_shot = true
	fireball.explosiveness = 1.0
	fireball.amount = int(clamp(8 * blast_scale, 4, 14))
	fireball.lifetime = 0.42 * clamp(blast_scale, 0.6, 1.3)
	fireball.direction = Vector3.UP
	fireball.spread = 80.0
	fireball.gravity = Vector3(0, 2.5, 0)
	fireball.initial_velocity_min = 2.0 * blast_scale
	fireball.initial_velocity_max = 7.0 * blast_scale
	fireball.scale_amount_min = 1.5 * blast_scale
	fireball.scale_amount_max = 3.2 * blast_scale
	fireball.scale_amount_curve = GameMaterials.make_curve([Vector2(0.0, 0.4), Vector2(0.45, 1.1), Vector2(1.0, 1.4)])
	fireball.color_ramp = GameMaterials.make_grad(
		[Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.52, 0.12, 0.85), Color(0.25, 0.15, 0.1, 0.0)],
		[0.0, 0.4, 1.0]
	)
	fireball.mesh = mats.make_particle_quad(1.6, true)
	fireball.position = pos
	parent.add_child(fireball)
	fireball.emitting = true

	var smoke = CPUParticles3D.new()
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.one_shot = true
	smoke.explosiveness = 0.9
	smoke.amount = int(clamp(10 * blast_scale, 5, 16))
	smoke.lifetime = 1.8 * clamp(blast_scale, 0.7, 1.3)
	smoke.direction = Vector3.UP
	smoke.spread = 65.0
	smoke.gravity = Vector3(0, 1.8, 0)
	smoke.initial_velocity_min = 2.5 * blast_scale
	smoke.initial_velocity_max = 7.0 * blast_scale
	smoke.damping_min = 2.5
	smoke.damping_max = 4.5
	smoke.scale_amount_min = 1.8 * blast_scale
	smoke.scale_amount_max = 3.8 * blast_scale
	smoke.scale_amount_curve = GameMaterials.make_curve([Vector2(0.0, 0.35), Vector2(0.3, 0.9), Vector2(1.0, 1.5)])
	smoke.color_ramp = GameMaterials.make_grad(
		[Color(0.22, 0.2, 0.18, 0.0), Color(0.18, 0.17, 0.16, 0.65), Color(0.24, 0.23, 0.22, 0.0)],
		[0.0, 0.2, 1.0]
	)
	smoke.mesh = mats.make_particle_quad(1.7, true)
	smoke.position = pos
	parent.add_child(smoke)
	smoke.emitting = true

	var sparks = CPUParticles3D.new()
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = int(clamp(14 * blast_scale, 8, 22))
	sparks.lifetime = 0.75
	sparks.direction = Vector3.UP
	sparks.spread = 110.0
	sparks.gravity = Vector3(0, -18.0, 0)
	sparks.initial_velocity_min = 10.0
	sparks.initial_velocity_max = 24.0
	sparks.scale_amount_min = 0.45
	sparks.scale_amount_max = 1.0
	sparks.color_ramp = GameMaterials.make_grad(
		[Color(1.0, 0.9, 0.5, 1.0), Color(1.0, 0.45, 0.1, 0.9), Color(0.3, 0.1, 0.05, 0.0)],
		[0.0, 0.55, 1.0]
	)
	sparks.mesh = mats.make_particle_quad(0.32, true)
	sparks.position = pos
	parent.add_child(sparks)
	sparks.emitting = true

	var debris = CPUParticles3D.new()
	debris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	debris.one_shot = true
	debris.explosiveness = 1.0
	debris.amount = int(clamp(8 * blast_scale, 4, 14))
	debris.lifetime = 1.0
	debris.direction = Vector3.UP
	debris.spread = 60.0
	debris.gravity = Vector3(0, -20.0, 0)
	debris.initial_velocity_min = 7.0 * clamp(blast_scale, 0.7, 1.3)
	debris.initial_velocity_max = 15.0 * clamp(blast_scale, 0.7, 1.3)
	var dmesh = BoxMesh.new()
	dmesh.size = Vector3(0.22, 0.22, 0.22)
	dmesh.material = mats.mat_rock
	debris.mesh = dmesh
	debris.position = pos
	parent.add_child(debris)
	debris.emitting = true

	parent.get_tree().create_timer(2.4).timeout.connect(func():
		if is_instance_valid(fireball): fireball.queue_free()
		if is_instance_valid(smoke): smoke.queue_free()
		if is_instance_valid(sparks): sparks.queue_free()
		if is_instance_valid(debris): debris.queue_free()
	)

	var tw = parent.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.35)
	tw.tween_callback(light.queue_free)
