class_name TankVFX
extends RefCounted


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

static var _pool_scene_id := 0
static var _light_pool: Array[OmniLight3D] = []
static var _particle_pools: Dictionary = {}

static func _ensure_pool_scene(parent: Node):
	var sid := parent.get_instance_id()
	if _pool_scene_id != sid:
		_pool_scene_id = sid
		_light_pool.clear()
		_particle_pools.clear()

static func _acquire_light(parent: Node) -> OmniLight3D:
	_ensure_pool_scene(parent)
	while not _light_pool.is_empty():
		var l: OmniLight3D = _light_pool.pop_back()
		if is_instance_valid(l) and l.get_parent() == parent:
			l.visible = true
			return l
	var light := OmniLight3D.new()
	light.shadow_enabled = false
	parent.add_child(light)
	return light

static func _release_light(light: OmniLight3D):
	if not is_instance_valid(light):
		return
	light.visible = false
	if _light_pool.size() < 20:
		_light_pool.append(light)
	else:
		light.queue_free()

static func _acquire_particles(parent: Node, key: String, setup_fn: Callable) -> CPUParticles3D:
	_ensure_pool_scene(parent)
	var bucket: Array = _particle_pools.get(key, [])
	while not bucket.is_empty():
		var p: CPUParticles3D = bucket.pop_back()
		if is_instance_valid(p) and p.get_parent() == parent:
			p.visible = true
			p.restart()
			return p
	var np := CPUParticles3D.new()
	np.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	np.one_shot = true
	setup_fn.call(np)
	parent.add_child(np)
	return np

static func _release_particles(key: String, p: CPUParticles3D):
	if not is_instance_valid(p):
		return
	p.emitting = false
	p.visible = false
	var bucket: Array = _particle_pools.get(key, [])
	if bucket.size() < 24:
		bucket.append(p)
		_particle_pools[key] = bucket
	else:
		p.queue_free()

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
	var flash := _acquire_light(parent)
	flash.light_color = Color(1.0, 0.72, 0.35)
	flash.light_energy = 5.5
	flash.omni_range = 12.0
	flash.position = pos

	var blast := _acquire_particles(parent, "muzzle_blast", func(p: CPUParticles3D):
		p.explosiveness = 1.0
		p.amount = 7
		p.lifetime = 0.16
		p.spread = 22.0
		p.gravity = Vector3.ZERO
		p.initial_velocity_min = 8.0
		p.initial_velocity_max = 17.0
		p.scale_amount_min = 0.9
		p.scale_amount_max = 1.6
		p.color_ramp = GameMaterials.make_grad(
			[Color(1.0, 0.95, 0.75, 0.95), Color(1.0, 0.55, 0.15, 0.6), Color(0.4, 0.2, 0.1, 0.0)],
			[0.0, 0.45, 1.0]
		)
		p.mesh = mats.make_particle_quad(1.1, true)
	)
	blast.direction = dir
	blast.position = pos
	blast.emitting = true

	var m_smoke := _acquire_particles(parent, "muzzle_smoke", func(p: CPUParticles3D):
		p.explosiveness = 0.95
		p.amount = 8
		p.lifetime = 1.0
		p.spread = 35.0
		p.gravity = Vector3(0, 0.9, 0)
		p.initial_velocity_min = 3.0
		p.initial_velocity_max = 8.0
		p.damping_min = 4.0
		p.damping_max = 7.0
		p.scale_amount_min = 0.9
		p.scale_amount_max = 2.1
		p.scale_amount_curve = GameMaterials.make_curve([Vector2(0.0, 0.35), Vector2(1.0, 1.3)])
		p.color_ramp = GameMaterials.make_grad(
			[Color(0.55, 0.53, 0.50, 0.45), Color(0.42, 0.41, 0.40, 0.2), Color(0.35, 0.35, 0.35, 0.0)],
			[0.0, 0.45, 1.0]
		)
		p.mesh = mats.make_particle_quad(1.3, true)
	)
	m_smoke.direction = dir
	m_smoke.position = pos
	m_smoke.emitting = true

	var tw = parent.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.12)
	tw.tween_callback(func(): _release_light(flash))

	parent.get_tree().create_timer(1.2).timeout.connect(func():
		_release_particles("muzzle_blast", blast)
		_release_particles("muzzle_smoke", m_smoke)
	)

static func spawn_ricochet(owner_node: Node, mats: GameMaterials, pos: Vector3, normal: Vector3):
	var parent = _get_fx_parent(owner_node)
	if parent == null:
		return
	var sparks := _acquire_particles(parent, "ricochet", func(p: CPUParticles3D):
		p.explosiveness = 1.0
		p.amount = 12
		p.lifetime = 0.4
		p.spread = 38.0
		p.gravity = Vector3(0, -16.0, 0)
		p.initial_velocity_min = 12.0
		p.initial_velocity_max = 24.0
		p.scale_amount_min = 0.4
		p.scale_amount_max = 0.85
		p.color_ramp = GameMaterials.make_grad(
			[Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.55, 0.15, 0.85), Color(0.4, 0.15, 0.05, 0.0)],
			[0.0, 0.5, 1.0]
		)
		p.mesh = mats.make_particle_quad(0.28, true)
	)
	sparks.direction = normal
	sparks.position = pos
	sparks.emitting = true
	parent.get_tree().create_timer(0.6).timeout.connect(func():
		_release_particles("ricochet", sparks)
	)

static func spawn_explosion(owner_node: Node, mats: GameMaterials, pos: Vector3, blast_scale := 1.0):
	var parent = _get_fx_parent(owner_node)
	if parent == null:
		return
	if blast_scale <= 0.4:
		var small_light := _acquire_light(parent)
		small_light.light_color = Color(1.0, 0.68, 0.28)
		small_light.light_energy = 2.2
		small_light.omni_range = 5.5
		small_light.position = pos + Vector3(0, 0.35, 0)
		var small_flash := _acquire_particles(parent, "small_hit", func(p: CPUParticles3D):
			p.explosiveness = 1.0
			p.direction = Vector3.UP
			p.spread = 75.0
			p.gravity = Vector3(0, 1.0, 0)
			p.color_ramp = GameMaterials.make_grad(
				[Color(1.0, 0.9, 0.55, 1.0), Color(1.0, 0.42, 0.08, 0.65), Color(0.25, 0.12, 0.06, 0.0)],
				[0.0, 0.45, 1.0]
			)
			p.mesh = mats.make_particle_quad(0.55, true)
		)
		small_flash.amount = 4
		small_flash.lifetime = 0.22
		small_flash.initial_velocity_min = 1.0
		small_flash.initial_velocity_max = 3.0
		small_flash.scale_amount_min = 0.45
		small_flash.scale_amount_max = 1.0
		small_flash.position = pos
		small_flash.emitting = true
		parent.get_tree().create_timer(0.35).timeout.connect(func():
			_release_particles("small_hit", small_flash)
		)
		var small_tween := parent.create_tween()
		small_tween.tween_property(small_light, "light_energy", 0.0, 0.12)
		small_tween.tween_callback(func(): _release_light(small_light))
		return
	var light := _acquire_light(parent)
	light.light_color = Color(1.0, 0.55, 0.18)
	light.light_energy = 7.0 * blast_scale
	light.omni_range = 20.0 * blast_scale
	light.position = pos + Vector3(0, 0.8, 0)

	var fireball := _acquire_particles(parent, "exp_fireball", func(p: CPUParticles3D):
		p.explosiveness = 1.0
		p.direction = Vector3.UP
		p.spread = 80.0
		p.gravity = Vector3(0, 2.5, 0)
		p.scale_amount_curve = GameMaterials.make_curve([Vector2(0.0, 0.4), Vector2(0.45, 1.1), Vector2(1.0, 1.4)])
		p.color_ramp = GameMaterials.make_grad(
			[Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.52, 0.12, 0.85), Color(0.25, 0.15, 0.1, 0.0)],
			[0.0, 0.4, 1.0]
		)
		p.mesh = mats.make_particle_quad(1.6, true)
	)
	fireball.amount = int(clamp(8 * blast_scale, 4, 14))
	fireball.lifetime = 0.42 * clamp(blast_scale, 0.6, 1.3)
	fireball.initial_velocity_min = 2.0 * blast_scale
	fireball.initial_velocity_max = 7.0 * blast_scale
	fireball.scale_amount_min = 1.5 * blast_scale
	fireball.scale_amount_max = 3.2 * blast_scale
	fireball.position = pos
	fireball.emitting = true

	var smoke := _acquire_particles(parent, "exp_smoke", func(p: CPUParticles3D):
		p.explosiveness = 0.9
		p.direction = Vector3.UP
		p.spread = 65.0
		p.gravity = Vector3(0, 1.8, 0)
		p.damping_min = 2.5
		p.damping_max = 4.5
		p.scale_amount_curve = GameMaterials.make_curve([Vector2(0.0, 0.35), Vector2(0.3, 0.9), Vector2(1.0, 1.5)])
		p.color_ramp = GameMaterials.make_grad(
			[Color(0.22, 0.2, 0.18, 0.0), Color(0.18, 0.17, 0.16, 0.65), Color(0.24, 0.23, 0.22, 0.0)],
			[0.0, 0.2, 1.0]
		)
		p.mesh = mats.make_particle_quad(1.7, true)
	)
	smoke.amount = int(clamp(10 * blast_scale, 5, 16))
	smoke.lifetime = 1.8 * clamp(blast_scale, 0.7, 1.3)
	smoke.initial_velocity_min = 2.5 * blast_scale
	smoke.initial_velocity_max = 7.0 * blast_scale
	smoke.scale_amount_min = 1.8 * blast_scale
	smoke.scale_amount_max = 3.8 * blast_scale
	smoke.position = pos
	smoke.emitting = true

	var sparks := _acquire_particles(parent, "exp_sparks", func(p: CPUParticles3D):
		p.explosiveness = 1.0
		p.lifetime = 0.75
		p.direction = Vector3.UP
		p.spread = 110.0
		p.gravity = Vector3(0, -18.0, 0)
		p.initial_velocity_min = 10.0
		p.initial_velocity_max = 24.0
		p.scale_amount_min = 0.45
		p.scale_amount_max = 1.0
		p.color_ramp = GameMaterials.make_grad(
			[Color(1.0, 0.9, 0.5, 1.0), Color(1.0, 0.45, 0.1, 0.9), Color(0.3, 0.1, 0.05, 0.0)],
			[0.0, 0.55, 1.0]
		)
		p.mesh = mats.make_particle_quad(0.32, true)
	)
	sparks.amount = int(clamp(14 * blast_scale, 8, 22))
	sparks.position = pos
	sparks.emitting = true

	var debris := _acquire_particles(parent, "exp_debris", func(p: CPUParticles3D):
		p.explosiveness = 1.0
		p.lifetime = 1.0
		p.direction = Vector3.UP
		p.spread = 60.0
		p.gravity = Vector3(0, -20.0, 0)
		p.mesh = mats.get_debris_box_mesh()
	)
	debris.amount = int(clamp(8 * blast_scale, 4, 14))
	debris.initial_velocity_min = 7.0 * clamp(blast_scale, 0.7, 1.3)
	debris.initial_velocity_max = 15.0 * clamp(blast_scale, 0.7, 1.3)
	debris.position = pos
	debris.emitting = true

	parent.get_tree().create_timer(2.4).timeout.connect(func():
		_release_particles("exp_fireball", fireball)
		_release_particles("exp_smoke", smoke)
		_release_particles("exp_sparks", sparks)
		_release_particles("exp_debris", debris)
	)

	var tw = parent.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.35)
	tw.tween_callback(func(): _release_light(light))

static func make_fire_emitter(mats: GameMaterials) -> CPUParticles3D:
	var p = CPUParticles3D.new()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.amount = 20
	p.lifetime = 0.85
	p.emitting = true
	p.direction = Vector3(0, 1, 0)
	p.spread = 22.0
	p.gravity = Vector3(0, 3.2, 0)
	p.initial_velocity_min = 1.4
	p.initial_velocity_max = 3.2
	p.scale_amount_min = 0.75
	p.scale_amount_max = 1.85
	p.scale_amount_curve = GameMaterials.make_curve([Vector2(0.0, 0.55), Vector2(0.45, 1.25), Vector2(1.0, 0.25)])
	p.color_ramp = GameMaterials.make_grad(
		[Color(1.0, 0.92, 0.35, 0.9), Color(1.0, 0.38, 0.06, 0.75), Color(0.18, 0.14, 0.12, 0.45), Color(0.1, 0.1, 0.1, 0.0)],
		[0.0, 0.3, 0.7, 1.0]
	)
	p.mesh = mats.make_particle_quad(1.35, true)
	return p

static func spawn_smoke_screen(owner_node: Node, mats: GameMaterials, origin: Vector3, forward_dir: Vector3):
	var fx_parent := _get_fx_parent(owner_node)
	if fx_parent == null or mats == null:
		return
	var right := forward_dir.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	# AI görüş hattını engelleyen görünmez duman bölgesi düğümü
	var smoke_marker := Node3D.new()
	smoke_marker.position = origin + forward_dir * 7.5 + Vector3.UP * 1.5
	smoke_marker.add_to_group("smoke_cloud")
	smoke_marker.set_meta("smoke_radius", 11.0)
	fx_parent.add_child(smoke_marker)
	var sm_tree := fx_parent.get_tree()
	if sm_tree != null:
		sm_tree.create_timer(12.5).timeout.connect(func():
			if is_instance_valid(smoke_marker):
				smoke_marker.queue_free()
		)
	for side in [-1.0, 1.0]:
		var p := CPUParticles3D.new()
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.amount = 24
		p.lifetime = 12.0
		p.one_shot = true
		p.explosiveness = 0.85
		p.local_coords = false
		p.direction = (forward_dir * 0.85 + right * side * 0.45 + Vector3.UP * 0.32).normalized()
		p.spread = 34.0
		p.gravity = Vector3(0, 0.18, 0)
		p.initial_velocity_min = 4.0
		p.initial_velocity_max = 10.5
		p.damping_min = 2.6
		p.damping_max = 4.0
		p.scale_amount_min = 2.8
		p.scale_amount_max = 5.4
		p.scale_amount_curve = GameMaterials.make_curve([Vector2(0.0, 0.35), Vector2(0.25, 1.15), Vector2(1.0, 1.45)])
		p.color_ramp = GameMaterials.make_grad(
			[Color(0.82, 0.84, 0.86, 0.0), Color(0.82, 0.84, 0.86, 0.78), Color(0.76, 0.78, 0.80, 0.62), Color(0.72, 0.74, 0.76, 0.0)],
			[0.0, 0.12, 0.75, 1.0]
		)
		p.mesh = mats.make_particle_quad(3.2, true)
		p.position = origin + right * side * 1.4 + Vector3.UP * 0.8
		fx_parent.add_child(p)
		p.emitting = true
		var tree := fx_parent.get_tree()
		if tree != null:
			tree.create_timer(13.0).timeout.connect(func():
				if is_instance_valid(p):
					p.queue_free()
			)
