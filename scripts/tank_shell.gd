extends Node3D

const GameMaterials = preload("res://scripts/game_materials.gd")
const TankVFX = preload("res://scripts/tank_vfx.gd")
const TankCamera = preload("res://scripts/tank_camera.gd")
const ArmorMath = preload("res://scripts/tank_armor.gd")

var vel: Vector3
var gravity := 9.81
var drag := 0.03
var spec: Dictionary
var bounces := 0
var life := 4.5
var is_mg := false
var spawn_pos := Vector3.ZERO

var shooter: CharacterBody3D
var shooter_rid: RID
var mats: GameMaterials
var cam: TankCamera
var world: Node
var trail: CPUParticles3D

func setup(p_shooter: CharacterBody3D, p_mats: GameMaterials, p_cam: TankCamera, p_world: Node, p_spec: Dictionary, dir: Vector3, p_is_mg := false):
	shooter = p_shooter
	shooter_rid = p_shooter.get_rid()
	mats = p_mats
	cam = p_cam
	world = p_world
	spec = p_spec
	is_mg = p_is_mg
	spawn_pos = global_position

	vel = dir * spec.muzzle_speed
	gravity = spec.gravity
	drag = spec.drag

	if is_mg:
		life = 1.6
		var tracer = MeshInstance3D.new()
		tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tracer.mesh = mats.get_mg_tracer_mesh()
		tracer.rotation.x = deg_to_rad(-90)
		tracer.material_override = mats.get_mg_tracer_mat()
		add_child(tracer)
	else:
		_build_3d_shell_model()
		trail = TankVFX.make_shell_trail(mats)
		add_child(trail)

func _build_3d_shell_model():
	var root = Node3D.new()
	root.rotation.x = deg_to_rad(-90) # +Y eksenini ileri (-Z) yönüne çevir
	add_child(root)

	var v: Dictionary = mats.get_shell_visual(spec.id, spec.tracer_color)

	var body = MeshInstance3D.new()
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.mesh = v["body_mesh"]
	body.material_override = v["body_mat"]
	root.add_child(body)

	var band = MeshInstance3D.new()
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	band.mesh = v["band_mesh"]
	band.material_override = v["band_mat"]
	band.position.y = -0.18
	root.add_child(band)

	var nose_h: float = float(v["nose_h"])
	var nose = MeshInstance3D.new()
	nose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nose.mesh = v["nose_mesh"]
	nose.material_override = v["nose_mat"]
	nose.position.y = 0.325 + nose_h * 0.5
	root.add_child(nose)

	var tracer = MeshInstance3D.new()
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tracer.mesh = v["tracer_mesh"]
	tracer.material_override = v["tracer_mat"]
	tracer.position.y = -0.55
	root.add_child(tracer)

func _physics_process(delta):
	life -= delta
	if life <= 0.0:
		_cleanup_and_free()
		return

	vel.y -= gravity * delta
	vel *= max(0.0, 1.0 - drag * delta)

	var next_pos = global_position + vel * delta
	if vel.length_squared() > 0.01:
		var up := Vector3.RIGHT if absf(vel.normalized().y) > 0.99 else Vector3.UP
		look_at(next_pos, up)

	var query = PhysicsRayQueryParameters3D.create(global_position, next_pos)
	query.exclude = [shooter_rid]
	var hit = get_world_3d().direct_space_state.intersect_ray(query)

	if hit:
		_handle_hit(hit)
		return

	global_position = next_pos

func _handle_hit(hit: Dictionary):
	var hit_pos: Vector3 = hit.position
	var hit_normal: Vector3 = hit.normal
	var collider: Object = hit.collider

	if collider is Node and is_instance_valid(shooter) and _same_side(collider, shooter):
		_cleanup_and_free()
		return

	if is_mg:
		if collider is Node and collider.is_in_group("damageable") and collider.has_method("receive_mg_hit"):
			var mg_pen: bool = collider.receive_mg_hit(hit_pos, hit_normal, vel.normalized(), spec, vel.length(), shooter)
			if world != null and "battle_manager" in world and world.battle_manager != null:
				world.battle_manager.record_hit(shooter, collider, mg_pen)
		if spec.get("blast_radius", 0.0) > 0.0 and spec.get("explosive_kg", 0.0) > 0.0:
			TankVFX.spawn_explosion(self, mats, hit_pos, spec.get("blast_scale", 0.35))
			_apply_splash_damage(hit_pos, collider as Node)
		else:
			TankVFX.spawn_ricochet(self, mats, hit_pos, hit_normal)
		_cleanup_and_free()
		return

	if collider is Node and collider.is_in_group("damageable") and collider.has_method("receive_projectile_hit"):
		collider.receive_projectile_hit(hit_pos, spec, vel.length(), shooter)
		if world != null and "battle_manager" in world and world.battle_manager != null:
			world.battle_manager.record_hit(shooter, collider, true)
		TankVFX.spawn_explosion(self, mats, hit_pos, spec.blast_scale * 0.5)
		_apply_splash_damage(hit_pos, collider)
		_cleanup_and_free()
		return

	# Tank zırhına çarptıysa gerçekçi açı/kalınlık/mesafe/sekme hesabı (ölü enkaza tetiklenmez)
	if collider is Node and collider.is_in_group("damageable") and collider.has_method("receive_armor_hit") and not ("is_dead" in collider and collider.is_dead):
		var dist_m := spawn_pos.distance_to(hit_pos)
		var res = ArmorMath.evaluate_hit(spec, collider, hit_pos, hit_normal, vel.normalized(), vel.length(), dist_m)
		var local_hit = collider.to_local(hit_pos) / ArmorMath._get_geometry_scale(collider)
		var local_dir = (collider.global_transform.basis.inverse() * vel.normalized()).normalized()
		var show_cam = is_instance_valid(shooter) and "hud" in shooter and shooter.hud != null and collider.is_in_group("enemy")

		if res.ricochet and bounces < 1:
			bounces += 1
			TankVFX.spawn_ricochet(self, mats, hit_pos, hit_normal)
			if world != null and "battle_manager" in world and world.battle_manager != null:
				world.battle_manager.record_bounce(collider)
			if show_cam:
				shooter.hud.show_hitcam(false, true, false, collider.is_dead, spec.id, local_hit, local_dir, collider.crew_hp, [], [], [], collider.model.turret.rotation.y)
			vel = vel.bounce(hit_normal) * 0.55
			global_position = hit_pos + hit_normal * 0.18
			return

		global_position = hit_pos
		if res.pen_mm >= res.effective_mm:
			TankVFX.spawn_explosion(self, mats, hit_pos, spec.blast_scale * 0.85)
			var hit_res = collider.receive_armor_hit(hit_pos, vel.normalized(), spec, shooter)
			if world != null and "battle_manager" in world and world.battle_manager != null:
				world.battle_manager.record_hit(shooter, collider, true)
			if show_cam:
				shooter.hud.show_hitcam(true, false, hit_res.hit_ammo, collider.is_dead, spec.id, local_hit, local_dir, collider.crew_hp, hit_res.names, hit_res.damaged_mods, hit_res.get("hit_ammo_sides", []), collider.model.turret.rotation.y)
			_apply_splash_damage(hit_pos, collider)
		else:
			TankVFX.spawn_ricochet(self, mats, hit_pos, hit_normal)
			if world != null and "battle_manager" in world and world.battle_manager != null:
				world.battle_manager.record_hit(shooter, collider, false)
			if show_cam:
				shooter.hud.show_hitcam(false, false, false, collider.is_dead, spec.id, local_hit, local_dir, collider.crew_hp, [], [], [], collider.model.turret.rotation.y)
			if spec.blast_radius > 6.0:
				TankVFX.spawn_explosion(self, mats, hit_pos, spec.blast_scale)
			_apply_splash_damage(hit_pos)
		_cleanup_and_free()
		return

	# Arazi / bina / diğer hedeflere çarpma
	var impact_cos = abs(vel.normalized().dot(hit_normal))
	if spec.get("can_ricochet", false) and bounces < 1 and impact_cos < 0.25:
		bounces += 1
		TankVFX.spawn_ricochet(self, mats, hit_pos, hit_normal)
		vel = vel.bounce(hit_normal) * 0.58
		global_position = hit_pos + hit_normal * 0.15
		return

	global_position = hit_pos
	TankVFX.spawn_explosion(self, mats, hit_pos, spec.blast_scale)

	if cam != null and is_instance_valid(shooter):
		var dist = shooter.global_position.distance_to(hit_pos)
		if dist < 85.0:
			cam.add_shake((1.0 - dist / 85.0) * 0.30 * clamp(spec.blast_scale, 0.5, 1.5))

	_apply_splash_damage(hit_pos)

	_cleanup_and_free()

func _is_enemy_side(node: Node) -> bool:
	return node.is_in_group("enemy") or node.is_in_group("enemy_aircraft")

func _is_ally_side(node: Node) -> bool:
	return node.is_in_group("player") or node.is_in_group("ally")

func _same_side(a: Node, b: Node) -> bool:
	return (_is_enemy_side(a) and _is_enemy_side(b)) or (_is_ally_side(a) and _is_ally_side(b))

func _apply_splash_damage(hit_pos: Vector3, excluded_target: Node = null):
	if world != null and world.has_method("knock_destructibles_in_radius"):
		world.knock_destructibles_in_radius(hit_pos, maxf(float(spec.get("blast_radius", 0.0)), 3.2))
	if spec.get("blast_radius", 0.0) <= 0.0:
		return
	for target in get_tree().get_nodes_in_group("damageable"):
		if target == shooter or target == excluded_target or not is_instance_valid(target):
			continue
		if target.has_method("receive_he_splash") and target.global_position.distance_to(hit_pos) <= spec.blast_radius:
			target.receive_he_splash(hit_pos, spec, shooter)

func _cleanup_and_free():
	if is_instance_valid(trail):
		var tree := get_tree()
		var scene_root := tree.current_scene if tree != null else null
		if scene_root != null:
			trail.emitting = false
			var t_pos = trail.global_position
			remove_child(trail)
			scene_root.add_child(trail)
			trail.global_position = t_pos
			var trail_ref := trail
			# Bağlantı izin kendisine: mermi silinse de çalışır
			tree.create_timer(0.6).timeout.connect(func():
				if is_instance_valid(trail_ref):
					trail_ref.queue_free()
			)
	queue_free()
