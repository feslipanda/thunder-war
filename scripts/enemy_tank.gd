extends "res://scripts/base_tank.gd"

const TankVFX = preload("res://scripts/tank_vfx.gd")
const TankShell = preload("res://scripts/tank_shell.gd")
const TankSFX = preload("res://scripts/tank_sfx.gd")

const DETECT_RANGE = 450.0

var team := "enemy"
var bot_index := 0
var patrol_speed := 6.5
var turn_speed := 1.1
var turret_speed := 0.75
var reload_time := 3.8
var bot_shell_spec: Dictionary = VehicleData.SHELL_SETS["medium"][0]

var world_ref: Node
var target_ref: CharacterBody3D

var waypoint := Vector3.ZERO
var waypoint_timer := 0.0
var reload_timer := 1.5
var barrel_recoil := 0.0
var _los_timer := 0.0
var _cached_sees_target := false
var _last_pos := Vector3.ZERO
var _stuck_timer := 0.0
var _reverse_timer := 0.0
var _reverse_dir := 1.0
var _evade_timer := 0.0
var _angle_side := 1.0

func setup(p_mats: GameMaterials, p_world: Node, p_class := "medium", p_team := "enemy", p_index := 0):
	mats = p_mats
	world_ref = p_world
	tank_class = p_class
	team = p_team
	bot_index = p_index

	var spec: Dictionary = VehicleData.get_tank_spec(tank_class)
	patrol_speed = float(spec["ai_patrol_speed"])
	turn_speed = float(spec["ai_turn_speed"])
	turret_speed = float(spec["ai_turret_speed"])
	reload_time = float(spec["ai_reload_time"])
	crew_hp = VehicleData.make_crew_hp(tank_class)
	bot_shell_spec = VehicleData.SHELL_SETS.get(tank_class, VehicleData.SHELL_SETS["medium"])[0]

func _ready():
	add_to_group("damageable")
	if team == "ally":
		add_to_group("ally")
	else:
		add_to_group("enemy")
		add_to_group("target")
	floor_snap_length = 0.85
	floor_max_angle = deg_to_rad(45.0)

	if mats == null:
		mats = GameMaterials.new()
	model = TankModel.new()
	model.build(self, mats, team != "ally", tank_class, crew_hp.size())
	_init_spawn_protection()
	_last_pos = global_position
	_angle_side = 1.0 if (bot_index % 2 == 0) else -1.0
	_los_timer = randf_range(0.0, 0.18)
	_pick_new_waypoint()

func _pick_new_waypoint():
	if world_ref != null and "battle_manager" in world_ref and world_ref.battle_manager != null:
		var obj: Vector3 = world_ref.battle_manager.get_ai_objective(team, global_position)
		waypoint = obj + Vector3(randf_range(-10.0, 10.0), 0.0, randf_range(-10.0, 10.0))
	else:
		waypoint = Vector3(randf_range(-120.0, 120.0), 0.0, randf_range(-120.0, 120.0))
	waypoint_timer = randf_range(9.0, 16.0)

func _physics_process(delta):
	if is_dead:
		return

	_update_spawn_protection(delta)
	reload_timer = max(0.0, reload_timer - delta * _get_loader_multiplier())
	barrel_recoil = move_toward(barrel_recoil, 0.0, 2.2 * delta)
	model.barrel_group.position.z = barrel_recoil

	_los_timer -= delta
	if _los_timer <= 0.0:
		_los_timer = 0.22
		_find_best_visible_target()
	var sees_target: bool = _cached_sees_target and is_instance_valid(target_ref) and not bool(target_ref.get("is_dead"))
	_update_movement(delta, sees_target)
	_update_turret_and_fire(delta, sees_target)
	model.sync_barrel_collider(self)

func _find_best_visible_target():
	_cached_sees_target = false
	target_ref = null
	var candidates: Array = []
	if team == "ally":
		candidates = get_tree().get_nodes_in_group("enemy")
	else:
		var p = get_tree().get_first_node_in_group("player")
		if is_instance_valid(p):
			candidates.append(p)
		for a in get_tree().get_nodes_in_group("ally"):
			candidates.append(a)

	var best_dist := DETECT_RANGE
	var from := model.turret.global_position + Vector3(0, 0.8, 0)
	var space := get_world_3d().direct_space_state
	for c in candidates:
		if not is_instance_valid(c) or not (c is CharacterBody3D) or c == self:
			continue
		if c.is_in_group("aircraft") or ("is_dead" in c and c.is_dead):
			continue
		var d: float = global_position.distance_to(c.global_position)
		if d > best_dist:
			continue
		var to: Vector3 = c.global_position + Vector3(0, 1.3, 0)
		var q := PhysicsRayQueryParameters3D.create(from, to)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit and hit.collider == c:
			best_dist = d
			target_ref = c
			_cached_sees_target = true

func _update_movement(delta: float, sees_target: bool):
	waypoint_timer -= delta
	if waypoint_timer <= 0.0 or Vector2(waypoint.x - global_position.x, waypoint.z - global_position.z).length() < 12.0 or is_on_wall():
		_pick_new_waypoint()

	if _evade_timer > 0.0:
		_evade_timer = maxf(0.0, _evade_timer - delta)
	var dist_to_target := global_position.distance_to(target_ref.global_position) if sees_target else 9999.0
	var target_pt := target_ref.global_position if (sees_target and dist_to_target > 75.0) else waypoint
	var to_target := target_pt - global_position
	to_target.y = 0.0

	var desired_yaw := atan2(-to_target.x, -to_target.z)
	if sees_target and dist_to_target < 340.0 and not at_goal_check(waypoint):
		# Gövde zırhını hedefe karşı ~26° açılı tut (angling)
		desired_yaw += deg_to_rad(26.0) * _angle_side
	var yaw_diff := wrapf(desired_yaw - rotation.y, -PI, PI)

	var cmd_mult := _get_commander_multiplier()
	var left_ok: bool = float(modules["left_track"]) >= 0.20
	var right_ok: bool = float(modules["right_track"]) >= 0.20
	var can_drive: bool = float(crew_hp[0]) >= 0.20 and float(modules["engine"]) >= 0.20 and float(modules["transmission"]) >= 0.20 and (left_ok or right_ok)
	var driver_mult := cmd_mult if can_drive else 0.0
	var turn := clampf(yaw_diff * 1.8, -1.0, 1.0)
	if can_drive:
		var avoid := _get_obstacle_avoidance()
		if absf(avoid) > 0.05:
			turn = clampf(avoid, -1.0, 1.0)
	if can_drive and (not left_ok or not right_ok):
		driver_mult *= 0.45
		turn = 1.0 if not left_ok else -1.0

	var want_move := 0.0
	var at_goal := Vector2(waypoint.x - global_position.x, waypoint.z - global_position.z).length() < 14.0
	if _reverse_timer > 0.0 and can_drive:
		_reverse_timer = maxf(0.0, _reverse_timer - delta)
		want_move = -patrol_speed * 0.6 * driver_mult
		turn = _reverse_dir
	elif _evade_timer > 0.0 and can_drive and sees_target:
		want_move = -patrol_speed * 0.55 * driver_mult
		turn = _angle_side * 0.7
	elif driver_mult > 0.0 and not at_goal and (not sees_target or dist_to_target > 75.0):
		want_move = patrol_speed * driver_mult * (0.45 if absf(yaw_diff) > 0.7 else 1.0)

	rotation.y += turn * turn_speed * driver_mult * delta
	current_speed = move_toward(current_speed, want_move, 5.5 * delta)
	_apply_tank_motion(delta)

	if want_move > 1.5 and can_drive:
		if global_position.distance_to(_last_pos) < 0.35 * delta:
			_stuck_timer += delta
			if _stuck_timer > 1.2:
				_stuck_timer = 0.0
				_reverse_timer = 1.35
				_reverse_dir = 1.0 if randf() < 0.5 else -1.0
				_pick_new_waypoint()
		else:
			_stuck_timer = 0.0
	else:
		_stuck_timer = 0.0
	_last_pos = global_position

	model.spin_wheels(current_speed - turn * 1.5, current_speed + turn * 1.5, delta)
	var moving := absf(current_speed) > 1.0
	model.dust_left.emitting = moving and is_on_floor()
	model.dust_right.emitting = moving and is_on_floor()

	_update_hull_tilt(delta)

func at_goal_check(wp: Vector3) -> bool:
	return Vector2(wp.x - global_position.x, wp.z - global_position.z).length() < 16.0

func _on_armor_hit_feedback(_hit_pos: Vector3):
	_evade_timer = 1.8

func _get_obstacle_avoidance() -> float:
	var space := get_world_3d().direct_space_state
	var fwd := -transform.basis.z
	var origin := global_position + Vector3(0.0, 1.2, 0.0)
	var rays := [
		{"deg": 42.0, "len": 13.0, "side": -1.0},
		{"deg": 18.0, "len": 16.0, "side": -1.0},
		{"deg": -18.0, "len": 16.0, "side": 1.0},
		{"deg": -42.0, "len": 13.0, "side": 1.0},
	]
	var steer_sum := 0.0
	var hit_any := false
	for r in rays:
		var dir := fwd.rotated(Vector3.UP, deg_to_rad(float(r["deg"])))
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * float(r["len"]))
		q.exclude = [get_rid()]
		var h := space.intersect_ray(q)
		if not h.is_empty() and h.collider is StaticBody3D and not h.collider.is_in_group("destructible"):
			var weight: float = 1.0 - ((h.position as Vector3).distance_to(origin) / float(r["len"]))
			steer_sum += float(r["side"]) * (0.6 + weight)
			hit_any = true
	if hit_any:
		return clampf(steer_sum, -1.0, 1.0)
	return 0.0

func _update_turret_and_fire(delta: float, sees_target: bool):
	var aim_point: Vector3
	if sees_target:
		var dist := global_position.distance_to(target_ref.global_position)
		var m_spd: float = float(bot_shell_spec.get("muzzle_speed", 860.0))
		var t_flight := dist / maxf(m_spd, 100.0)
		var drop := 0.5 * 9.81 * t_flight * t_flight
		var target_velocity := target_ref.velocity if "velocity" in target_ref else Vector3.ZERO
		aim_point = target_ref.global_position + target_velocity * t_flight + Vector3(0, 1.35 + drop, 0)
	else:
		aim_point = global_position - transform.basis.z * 40.0 + Vector3(0, 1.6, 0)

	var diff := _update_turret_aim(aim_point, turret_speed, 0.7, -8.0, 20.0, delta)
	var gun_target := model.turret.to_local(aim_point) - model.gun.position
	var target_elev := clampf(atan2(gun_target.y, Vector2(gun_target.x, gun_target.z).length()), deg_to_rad(-8.0), deg_to_rad(20.0))
	var elev_error := absf(target_elev - model.gun.rotation.x)
	if sees_target and crew_hp[1] >= 0.20 and modules["turret_ring"] >= 0.20 and modules["barrel"] >= 0.20 and absf(diff) < deg_to_rad(5.5) and elev_error < deg_to_rad(4.0) and reload_timer <= 0.0:
		_fire_at_target()

func _fire_at_target():
	reload_timer = reload_time + randf_range(-0.4, 0.7)
	barrel_recoil = 0.55

	var base_dir := -model.muzzle.global_transform.basis.z
	var disp := Vector3(randf_range(-0.018, 0.018), randf_range(-0.01, 0.012), randf_range(-0.018, 0.018))
	var dir := (base_dir + disp).normalized()
	TankVFX.spawn_muzzle_flash(self, mats, model.muzzle.global_position, dir)

	var shell := Node3D.new()
	shell.set_script(TankShell)
	shell.position = model.muzzle.global_position
	get_tree().current_scene.add_child(shell)
	shell.setup(self, mats, null, world_ref, bot_shell_spec, dir, false)

func _on_tank_destroyed(ammo_rack: bool):
	is_dead = true
	remove_from_group("target")
	remove_from_group("enemy")
	remove_from_group("ally")
	remove_from_group("damageable")
	current_speed = 0.0
	velocity = Vector3.ZERO
	model.turn_into_wreck(self, mats)
	if world_ref != null and "battle_manager" in world_ref and world_ref.battle_manager != null:
		world_ref.battle_manager.record_kill(last_attacker, self, last_weapon_name, ammo_rack, damagers)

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

	get_tree().create_timer(16.0).timeout.connect(func():
		if is_instance_valid(self):
			queue_free()
	)
