extends CharacterBody3D

const GameMaterials = preload("res://scripts/game_materials.gd")
const TankModel = preload("res://scripts/tank_model.gd")
const TankVFX = preload("res://scripts/tank_vfx.gd")
const TankShell = preload("res://scripts/tank_shell.gd")
const ArmorMath = preload("res://scripts/tank_armor.gd")
const TankSFX = preload("res://scripts/tank_sfx.gd")

const GRAVITY = 24.0
const DETECT_RANGE = 175.0

var tank_class := "medium"
var patrol_speed := 6.5
var turn_speed := 1.1
var turret_speed := 0.75
var reload_time := 3.8
var bot_shell_spec := {
	"id": "APHE",
	"muzzle_speed": 860.0,
	"gravity": 9.81,
	"drag": 0.032,
	"penetration": 165.0,
	"explosive_kg": 1.6,
	"blast_radius": 4.5,
	"blast_scale": 0.85,
	"can_ricochet": true,
	"tracer_color": Color(1.0, 0.45, 0.25),
}

var mats: GameMaterials
var model: TankModel
var world_ref: Node
var player_ref: CharacterBody3D

var crew_hp: Array = [1.0, 1.0, 1.0, 1.0]
var modules := {"turret_ring": 1.0, "barrel": 1.0, "left_track": 1.0, "right_track": 1.0, "engine": 1.0, "transmission": 1.0, "ammo_left": 1.0, "ammo_right": 1.0}
var waypoint := Vector3.ZERO
var waypoint_timer := 0.0
var reload_timer := 1.5
var barrel_recoil := 0.0
var current_speed := 0.0
var smoothed_normal := Vector3.UP
var is_dead := false
var _los_timer := 0.0
var _cached_sees_player := false

func setup(p_mats: GameMaterials, p_world: Node, p_class := "medium"):
	mats = p_mats
	world_ref = p_world
	tank_class = p_class

	if tank_class == "light":
		patrol_speed = 10.5
		turn_speed = 1.55
		turret_speed = 1.25
		reload_time = 2.6
		crew_hp = [1.0, 1.0, 1.0] # 3 mürettebat (Sürücü, Silahçı, Komutan)
		bot_shell_spec = {
			"id": "AP",
			"full_name": "M61 (APCBC)",
			"muzzle_speed": 618.0,
			"gravity": 9.81,
			"drag": 0.032,
			"penetration": 103.0,
			"pen_table": [[10.0, 104.0], [100.0, 103.0], [500.0, 92.0], [1000.0, 81.0], [1500.0, 72.0], [2000.0, 63.0]],
			"explosive_kg": 0.06,
			"blast_radius": 2.0,
			"blast_scale": 0.55,
			"can_ricochet": true,
			"tracer_color": Color(0.8, 0.9, 1.0),
		}
	elif tank_class == "heavy":
		patrol_speed = 4.5
		turn_speed = 0.78
		turret_speed = 0.55
		reload_time = 4.8
		crew_hp = [1.0, 1.0, 1.0, 1.0, 1.0] # 5 mürettebat
		bot_shell_spec = {
			"id": "APHE",
			"full_name": "PzGr 39/43 (APHE)",
			"muzzle_speed": 1000.0,
			"gravity": 9.81,
			"drag": 0.022,
			"penetration": 234.0,
			"pen_table": [[10.0, 237.0], [100.0, 234.0], [500.0, 222.0], [1000.0, 207.0], [1500.0, 193.0], [2000.0, 180.0]],
			"explosive_kg": 0.1,
			"blast_radius": 4.2,
			"blast_scale": 0.95,
			"can_ricochet": true,
			"tracer_color": Color(1.0, 0.35, 0.2),
		}
	else:
		crew_hp = [1.0, 1.0, 1.0, 1.0]
		bot_shell_spec = {
			"id": "APHE",
			"full_name": "PzGr 39/42 (APHE)",
			"muzzle_speed": 935.0,
			"gravity": 9.81,
			"drag": 0.025,
			"penetration": 188.0,
			"pen_table": [[10.0, 192.0], [100.0, 188.0], [500.0, 173.0], [1000.0, 156.0], [1500.0, 140.0], [2000.0, 126.0]],
			"explosive_kg": 0.03,
			"blast_radius": 3.0,
			"blast_scale": 0.75,
			"can_ricochet": true,
			"tracer_color": Color(1.0, 0.45, 0.25),
		}

func _ready():
	add_to_group("tank")
	add_to_group("enemy")
	add_to_group("target")
	floor_snap_length = 0.85
	floor_max_angle = deg_to_rad(45.0)

	if mats == null:
		mats = GameMaterials.new()
	model = TankModel.new()
	model.build(self, mats, true, tank_class, crew_hp.size())
	_los_timer = randf_range(0.0, 0.12)
	_pick_new_waypoint()

func _pick_new_waypoint():
	var lanes = [-56.0, 0.0, 56.0]
	var lane = lanes[randi() % lanes.size()]
	if randf() < 0.5:
		waypoint = Vector3(lane + randf_range(-4.0, 4.0), 0.0, randf_range(-92.0, 92.0))
	else:
		waypoint = Vector3(randf_range(-92.0, 92.0), 0.0, lane + randf_range(-4.0, 4.0))
	waypoint_timer = randf_range(8.0, 14.0)

func _physics_process(delta):
	if is_dead:
		return

	if player_ref == null or not is_instance_valid(player_ref):
		var player = get_tree().get_first_node_in_group("player")
		player_ref = player if player is CharacterBody3D else null

	var cmd_ok = (crew_hp.size() > 2 and crew_hp[2] >= 0.20) if tank_class == "light" else (crew_hp.size() > 3 and crew_hp[3] >= 0.20)
	var cmd_mult = 1.0 if cmd_ok else 0.8
	var loader_ok = crew_hp[2] >= 0.20
	var loader_mult = (1.0 if loader_ok else 0.0) * cmd_mult
	reload_timer = max(0.0, reload_timer - delta * loader_mult)
	barrel_recoil = move_toward(barrel_recoil, 0.0, 2.2 * delta)
	model.barrel_group.position.z = barrel_recoil

	_los_timer -= delta
	if _los_timer <= 0.0:
		_los_timer = 0.12
		_cached_sees_player = _can_see_player()
	var sees_player = _cached_sees_player
	_update_movement(delta, sees_player)
	_update_turret_and_fire(delta, sees_player)
	model.sync_barrel_collider(self)

func _can_see_player() -> bool:
	if player_ref == null or not is_instance_valid(player_ref):
		return false
	var dist = global_position.distance_to(player_ref.global_position)
	if dist > DETECT_RANGE:
		return false
	var from = model.turret.global_position + Vector3(0, 0.8, 0)
	var to = player_ref.global_position + Vector3(0, 1.3, 0)
	var q = PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	var hit = get_world_3d().direct_space_state.intersect_ray(q)
	return hit and hit.collider == player_ref

func _update_movement(delta: float, sees_player: bool):
	waypoint_timer -= delta
	if waypoint_timer <= 0.0 or Vector2(waypoint.x - global_position.x, waypoint.z - global_position.z).length() < 10.0 or is_on_wall():
		_los_timer = randf_range(0.0, 0.12)
		_pick_new_waypoint()

	var target_pt = player_ref.global_position if sees_player and global_position.distance_to(player_ref.global_position) > 45.0 else waypoint
	var to_target = target_pt - global_position
	to_target.y = 0.0

	var desired_yaw = atan2(-to_target.x, -to_target.z)
	var yaw_diff = wrapf(desired_yaw - rotation.y, -PI, PI)

	var cmd_ok = (crew_hp.size() > 2 and crew_hp[2] >= 0.20) if tank_class == "light" else (crew_hp.size() > 3 and crew_hp[3] >= 0.20)
	var cmd_mult = 1.0 if cmd_ok else 0.8
	var left_ok = modules["left_track"] >= 0.20
	var right_ok = modules["right_track"] >= 0.20
	var can_drive = crew_hp[0] >= 0.20 and modules["engine"] >= 0.20 and modules["transmission"] >= 0.20 and (left_ok or right_ok)
	var driver_mult = cmd_mult if can_drive else 0.0
	var turn = clamp(yaw_diff * 1.8, -1.0, 1.0)
	if can_drive:
		var avoid = _get_obstacle_avoidance()
		if abs(avoid) > 0.05:
			turn = clamp(avoid, -1.0, 1.0)
	if can_drive and (not left_ok or not right_ok):
		driver_mult *= 0.45
		turn = 1.0 if not left_ok else -1.0
	rotation.y += turn * turn_speed * driver_mult * delta

	var want_move = 0.0
	if driver_mult > 0.0 and (not sees_player or global_position.distance_to(player_ref.global_position) > 45.0):
		want_move = patrol_speed * driver_mult * (0.45 if abs(yaw_diff) > 0.7 else 1.0)

	current_speed = move_toward(current_speed, want_move, 4.5 * delta)
	var fwd = -transform.basis.z
	velocity.x = fwd.x * current_speed
	velocity.z = fwd.z * current_speed
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()

	model.spin_wheels(current_speed - turn * 1.5, current_speed + turn * 1.5, delta)
	var moving = abs(current_speed) > 1.0
	model.dust_left.emitting = moving and is_on_floor()
	model.dust_right.emitting = moving and is_on_floor()

	var target_normal = get_floor_normal() if is_on_floor() else Vector3.UP
	smoothed_normal = smoothed_normal.lerp(target_normal, 8.0 * delta).normalized()
	var local_normal = transform.basis.inverse() * smoothed_normal
	model.hull_pivot.rotation.x = clamp(atan2(local_normal.z, local_normal.y), -0.45, 0.45)
	model.hull_pivot.rotation.z = clamp(-atan2(local_normal.x, local_normal.y), -0.45, 0.45)

func _get_obstacle_avoidance() -> float:
	var space = get_world_3d().direct_space_state
	var fwd = -transform.basis.z
	var origin = global_position + Vector3(0.0, 1.2, 0.0)
	var left_dir = fwd.rotated(Vector3.UP, deg_to_rad(26.0))
	var right_dir = fwd.rotated(Vector3.UP, deg_to_rad(-26.0))
	var ql = PhysicsRayQueryParameters3D.create(origin, origin + left_dir * 11.0)
	ql.exclude = [get_rid()]
	var hl = space.intersect_ray(ql)
	var qr = PhysicsRayQueryParameters3D.create(origin, origin + right_dir * 11.0)
	qr.exclude = [get_rid()]
	var hr = space.intersect_ray(qr)
	var l_blocked = not hl.is_empty() and hl.collider is StaticBody3D
	var r_blocked = not hr.is_empty() and hr.collider is StaticBody3D
	if l_blocked and not r_blocked:
		return -1.0
	elif r_blocked and not l_blocked:
		return 1.0
	elif l_blocked and r_blocked:
		return 1.0 if hl.position.distance_to(origin) < hr.position.distance_to(origin) else -1.0
	return 0.0

func _update_turret_and_fire(delta: float, sees_player: bool):
	if crew_hp[1] < 0.20 or modules["turret_ring"] < 0.20:
		return
	var cmd_ok = (crew_hp.size() > 2 and crew_hp[2] >= 0.20) if tank_class == "light" else (crew_hp.size() > 3 and crew_hp[3] >= 0.20)
	var cmd_mult = 1.0 if cmd_ok else 0.8
	var aim_point: Vector3
	if sees_player:
		aim_point = player_ref.global_position + Vector3(0, 1.35, 0)
	else:
		aim_point = global_position - transform.basis.z * 40.0 + Vector3(0, 1.6, 0)

	var local_p = model.hull_pivot.to_local(aim_point)
	var target_yaw = atan2(-local_p.x, -local_p.z)
	var diff = wrapf(target_yaw - model.turret.rotation.y, -PI, PI)
	model.turret.rotation.y += clamp(diff, -turret_speed * cmd_mult * delta, turret_speed * cmd_mult * delta)

	var tp = model.turret.to_local(aim_point) - model.gun.position
	var target_elev = clamp(atan2(tp.y, Vector2(tp.x, tp.z).length()), deg_to_rad(-8.0), deg_to_rad(20.0))
	model.gun.rotation.x = move_toward(model.gun.rotation.x, target_elev, 0.7 * cmd_mult * delta)

	if sees_player and modules["barrel"] >= 0.20 and abs(diff) < deg_to_rad(5.5) and reload_timer <= 0.0:
		_fire_at_player()

func _fire_at_player():
	reload_timer = reload_time + randf_range(-0.4, 0.7)
	barrel_recoil = 0.55

	var base_dir = -model.muzzle.global_transform.basis.z
	var disp = Vector3(randf_range(-0.018, 0.018), randf_range(-0.01, 0.012), randf_range(-0.018, 0.018))
	var dir = (base_dir + disp).normalized()
	TankVFX.spawn_muzzle_flash(self, mats, model.muzzle.global_position, dir)

	var shell = Node3D.new()
	shell.set_script(TankShell)
	shell.position = model.muzzle.global_position
	get_tree().current_scene.add_child(shell)
	shell.setup(self, mats, null, world_ref, bot_shell_spec, dir, false)

func receive_armor_hit(hit_pos: Vector3, ray_dir: Vector3, spec: Dictionary) -> Dictionary:
	if is_dead:
		return {"names": [], "hit_ammo": false, "damaged_mods": []}
	var res = ArmorMath.apply_internal_spall(self, crew_hp, modules, hit_pos, ray_dir, spec)
	model.set_barrel_damaged(modules["barrel"] < 0.20)
	model.set_track_damaged(-1, modules["left_track"] < 0.20)
	model.set_track_damaged(1, modules["right_track"] < 0.20)
	var names: Array[String] = []
	for idx in res.knocked:
		names.append(ArmorMath.CREW_NAMES[idx])
	_check_crew_status(res.hit_ammo)
	return {"names": names, "hit_ammo": res.hit_ammo, "damaged_mods": res.damaged_mods}

func receive_he_splash(hit_pos: Vector3, spec: Dictionary):
	if is_dead:
		return
	var dist = global_position.distance_to(hit_pos)
	var blast_radius: float = spec.get("blast_radius", 0.0)
	if blast_radius > 0.0 and dist < blast_radius and spec.explosive_kg >= 5.0:
		var hit_chance = 0.45 * (1.0 - dist / blast_radius)
		for i in range(crew_hp.size()):
			if crew_hp[i] >= 0.20 and randf() < hit_chance:
				crew_hp[i] = 0.0
				break
		_check_crew_status(false)

func receive_mg_hit(hit_pos: Vector3, hit_normal: Vector3, ray_dir: Vector3, spec: Dictionary, speed: float) -> bool:
	if is_dead:
		return false
	var hit = ArmorMath.evaluate_hit(spec, self, hit_pos, hit_normal, ray_dir, speed)
	if hit.pen_mm < hit.effective_mm * 0.9:
		return false
	var result = ArmorMath.apply_internal_spall(self, crew_hp, modules, hit_pos, ray_dir, spec)
	model.set_barrel_damaged(modules["barrel"] < 0.20)
	model.set_track_damaged(-1, modules["left_track"] < 0.20)
	model.set_track_damaged(1, modules["right_track"] < 0.20)
	_check_crew_status(result.hit_ammo)
	return true

func _check_crew_status(ammo_rack := false):
	if is_dead:
		return
	var alive := 0
	for hp in crew_hp:
		if hp >= 0.20:
			alive += 1
	if ammo_rack or alive < 2:
		_die(ammo_rack)

func _die(ammo_rack: bool):
	is_dead = true
	remove_from_group("target")
	remove_from_group("enemy")
	remove_from_group("tank")
	current_speed = 0.0
	velocity = Vector3.ZERO
	model.turn_into_wreck(self, mats)

	if ammo_rack:
		TankVFX.spawn_explosion(self, mats, global_position + Vector3(0, 1.5, 0), 2.3)
		TankSFX.play_ammo_explosion(self, global_position)
		model.launch_turret_toss(self)
		get_tree().create_timer(1.2).timeout.connect(func():
			if is_instance_valid(self):
				TankVFX.spawn_explosion(self, mats, global_position + Vector3(0, 1.8, 0), 1.9)
		)
	else:
		TankVFX.spawn_explosion(self, mats, global_position + Vector3(0, 1.5, 0), 1.45)
