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
var use_tracer_model := false

var shooter: CharacterBody3D
var shooter_rid: RID
var mats: GameMaterials
var cam: TankCamera
var world: Node
var trail: CPUParticles3D

func setup(p_shooter: CharacterBody3D, p_mats: GameMaterials, p_cam: TankCamera, p_world: Node, p_spec: Dictionary, dir: Vector3, p_is_mg := false, p_use_tracer_model := false):
	shooter = p_shooter
	shooter_rid = p_shooter.get_rid()
	mats = p_mats
	cam = p_cam
	world = p_world
	spec = p_spec
	is_mg = p_is_mg
	use_tracer_model = p_is_mg or p_use_tracer_model

	vel = dir * spec.muzzle_speed
	gravity = spec.gravity
	drag = spec.drag

	if use_tracer_model:
		life = 1.6
		var tracer = MeshInstance3D.new()
		tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cyl = CylinderMesh.new()
		cyl.top_radius = 0.025
		cyl.bottom_radius = 0.045
		cyl.height = 1.4
		cyl.radial_segments = 6
		tracer.mesh = cyl
		tracer.rotation.x = deg_to_rad(-90)
		tracer.material_override = GameMaterials.make_mat(Color(1.0, 0.85, 0.3), 0.2, 0.0, Color(1.0, 0.72, 0.15), 3.5)
		add_child(tracer)
	else:
		_build_3d_shell_model()
		trail = TankVFX.make_shell_trail(mats)
		add_child(trail)

func _build_3d_shell_model():
	var root = Node3D.new()
	root.rotation.x = deg_to_rad(-90) # +Y eksenini ileri (-Z) yönüne çevir
	add_child(root)

	var kind: String = spec.id
	var body_col = Color(0.24, 0.27, 0.30)
	if kind == "APHE":
		body_col = Color(0.24, 0.28, 0.21)
	elif kind == "HE":
		body_col = Color(0.32, 0.37, 0.22)

	# Ana mermi gövdesi (105mm/120mm tank mühimmatı formu)
	var body = GameMaterials.make_cyl(0.11, 0.65, GameMaterials.make_mat(body_col, 0.35, 0.75), 10)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)

	# Bakır sevk çemberi (driving band)
	var band_col = Color(0.75, 0.45, 0.2) if kind == "AP" else (Color(0.95, 0.8, 0.2) if kind == "APHE" else Color(0.88, 0.22, 0.15))
	var band = GameMaterials.make_cyl(0.118, 0.09, GameMaterials.make_mat(band_col, 0.4, 0.6), 10)
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	band.position.y = -0.18
	root.add_child(band)

	# Burun konisi (AP sivri balistik başlık, HE daha küt sarı başlık)
	var nose_col = Color(0.75, 0.80, 0.85) if kind == "AP" else (Color(0.32, 0.36, 0.28) if kind == "APHE" else Color(0.95, 0.82, 0.22))
	var nose_h = 0.42 if kind == "AP" else (0.36 if kind == "APHE" else 0.26)
	var nose = MeshInstance3D.new()
	nose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var nc = CylinderMesh.new()
	nc.top_radius = 0.015 if kind != "HE" else 0.045
	nc.bottom_radius = 0.11
	nc.height = nose_h
	nc.radial_segments = 10
	nose.mesh = nc
	nose.material_override = GameMaterials.make_mat(nose_col, 0.3, 0.7)
	nose.position.y = 0.325 + nose_h * 0.5
	root.add_child(nose)

	# Arka izli kısım (Tracer)
	var tracer = GameMaterials.make_cyl(0.075, 0.55, GameMaterials.make_mat(spec.tracer_color, 0.2, 0.0, spec.tracer_color, 3.8), 8)
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
		look_at(next_pos, Vector3.UP)

	var query = PhysicsRayQueryParameters3D.create(global_position, next_pos)
	query.exclude = [shooter_rid]
	query.collide_with_areas = true
	if shooter != null and "model" in shooter and shooter.model != null:
		for area in shooter.model.hit_areas:
			if is_instance_valid(area):
				query.exclude.append(area.get_rid())
	var hit = get_world_3d().direct_space_state.intersect_ray(query)

	if hit:
		_handle_hit(hit)
		return

	global_position = next_pos

func _handle_hit(hit: Dictionary):
	var hit_pos: Vector3 = hit.position
	var hit_normal: Vector3 = hit.normal
	var collider: Object = hit.collider
	if collider is Area3D and collider.has_meta("tank_root"):
		collider = collider.get_meta("tank_root")

	if is_mg:
		TankVFX.spawn_ricochet(shooter, mats, hit_pos, hit_normal)
		if collider is Node and collider.is_in_group("tank") and collider.has_method("receive_mg_hit"):
			collider.receive_mg_hit(hit_pos)
		_cleanup_and_free()
		return

	# Tank zırhına çarptıysa gerçekçi açı/kalınlık/sekme hesabı (ölü enkaza tetiklenmez)
	if collider is Node and collider.is_in_group("tank") and collider.has_method("receive_armor_hit") and not ("is_dead" in collider and collider.is_dead):
		var res = ArmorMath.evaluate_hit(spec, collider, hit_pos, hit_normal, vel.normalized(), vel.length())
		var local_hit = collider.to_local(hit_pos)
		var local_dir = (collider.global_transform.basis.inverse() * vel.normalized()).normalized()
		var show_cam = shooter != null and "hud" in shooter and shooter.hud != null and collider.is_in_group("enemy")

		if res.ricochet and bounces < 1:
			bounces += 1
			TankVFX.spawn_ricochet(shooter, mats, hit_pos, hit_normal)
			if show_cam:
				shooter.hud.show_hitcam(false, true, false, collider.is_dead, spec.id, local_hit, local_dir, collider.crew_hp, [], [])
			vel = vel.bounce(hit_normal) * 0.55
			global_position = hit_pos + hit_normal * 0.18
			return

		global_position = hit_pos
		if res.pen_mm >= res.effective_mm * 0.9:
			TankVFX.spawn_explosion(shooter, mats, hit_pos, spec.blast_scale * 0.85)
			var hit_res = collider.receive_armor_hit(hit_pos, vel.normalized(), spec)
			if show_cam:
				shooter.hud.show_hitcam(true, false, hit_res.hit_ammo, collider.is_dead, spec.id, local_hit, local_dir, collider.crew_hp, hit_res.names, hit_res.damaged_mods)
		else:
			TankVFX.spawn_ricochet(shooter, mats, hit_pos, hit_normal)
			if show_cam:
				shooter.hud.show_hitcam(false, false, false, collider.is_dead, spec.id, local_hit, local_dir, collider.crew_hp, [], [])
			if spec.blast_radius > 6.0:
				TankVFX.spawn_explosion(shooter, mats, hit_pos, spec.blast_scale)
		_cleanup_and_free()
		return

	# Arazi / bina / diğer hedeflere çarpma
	var impact_cos = abs(vel.normalized().dot(hit_normal))
	if spec.get("can_ricochet", false) and bounces < 1 and impact_cos < 0.25:
		bounces += 1
		TankVFX.spawn_ricochet(shooter, mats, hit_pos, hit_normal)
		vel = vel.bounce(hit_normal) * 0.58
		global_position = hit_pos + hit_normal * 0.15
		return

	global_position = hit_pos
	TankVFX.spawn_explosion(shooter, mats, hit_pos, spec.blast_scale)

	if cam != null:
		var dist = shooter.global_position.distance_to(hit_pos)
		if dist < 85.0:
			cam.add_shake((1.0 - dist / 85.0) * 0.30 * clamp(spec.blast_scale, 0.5, 1.5))

	if spec.blast_radius > 0.0:
		for t in get_tree().get_nodes_in_group("tank"):
			if t != shooter and is_instance_valid(t) and t.has_method("receive_he_splash"):
				var d = t.global_position.distance_to(hit_pos)
				if d <= spec.blast_radius:
					t.receive_he_splash(hit_pos, spec)

	_cleanup_and_free()

func _cleanup_and_free():
	if is_instance_valid(trail):
		var scene_root = get_tree().current_scene
		trail.emitting = false
		var t_pos = trail.global_position
		remove_child(trail)
		scene_root.add_child(trail)
		trail.global_position = t_pos
		get_tree().create_timer(0.6).timeout.connect(func():
			if is_instance_valid(trail):
				trail.queue_free()
		)
	queue_free()
