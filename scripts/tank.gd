extends "res://scripts/base_tank.gd"

const TankHUD = preload("res://scripts/hud.gd")
const WorldBuilder = preload("res://scripts/world_builder.gd")

const MIN_ELEV = -8.0
const MAX_ELEV = 22.0

var engine_accel := 3.1
var brake_decel := 6.5
var coast_drag := 3.2
var max_turn_speed := 0.72       # rad/sn
var turn_accel := 3.0
var turret_turn_speed := 0.42

var tank_cam: TankCamera
var weapon: TankWeapon
var sfx: Node

@onready var world: Node = get_node_or_null("../World")
@onready var hud: TankHUD = get_node_or_null("../HUD")

var max_forward_speed: float = 40.0 / 3.6
var max_reverse_speed: float = 18.0 / 3.6
var angular_vel = 0.0
var susp_pitch = 0.0
var susp_roll = 0.0
var recoil_pitch = 0.0
var engine_rpm := 820.0
var current_gear := "N"
var xray_enabled := false
var is_repairing := false
var repair_timer := 0.0
var repair_duration := 5.5


func _ready():
	if get_tree().root.get_meta("selected_vehicle_mode", "tank") == "plane":
		var plane_script = preload("res://scripts/plane.gd")
		var plane = CharacterBody3D.new()
		plane.set_script(plane_script)
		plane.position = WorldBuilder.AIRFIELD_SPAWN_POSITION
		plane.rotation.y = PI # Savaş alanına (+Z) doğru baksın
		get_parent().add_child.call_deferred(plane)
		set_process_input(false)
		set_physics_process(false)
		queue_free()
		return
	if get_tree().root.has_meta("selected_tank_class"):
		tank_class = get_tree().root.get_meta("selected_tank_class")
	var tank_stats: Dictionary = VehicleData.get_tank_spec(tank_class)
	max_forward_speed = float(tank_stats["forward_speed"])
	max_reverse_speed = float(tank_stats["reverse_speed"])
	engine_accel = float(tank_stats.get("engine_accel", 3.1))
	brake_decel = float(tank_stats.get("brake_decel", 6.5))
	coast_drag = float(tank_stats.get("coast_drag", 3.2))
	max_turn_speed = float(tank_stats.get("turn_speed", 0.72))
	turn_accel = float(tank_stats.get("turn_accel", 3.0))
	turret_turn_speed = float(tank_stats.get("turret_turn_speed", 0.42))
	crew_hp = VehicleData.make_crew_hp(tank_class)
	add_to_group("damageable")
	add_to_group("player")
	floor_snap_length = 0.85
	floor_max_angle = deg_to_rad(FLOOR_ANGLE_DEG)

	mats = GameMaterials.new()
	model = TankModel.new()
	model.build(self, mats, false, tank_class, crew_hp.size())

	tank_cam = TankCamera.new()
	tank_cam.setup(self)

	weapon = TankWeapon.new()
	weapon.set_tank_class(tank_class)
	weapon.reload_time = float(tank_stats["reload_time"])
	sfx = Node.new()
	sfx.set_script(TankSFX)
	add_child(sfx)
	if hud != null:
		hud.visible = true
	if world != null and world.has_method("find_safe_tank_spawn") and global_position.distance_to(Vector3(0.0, 1.0, 0.0)) < 2.0:
		global_position = world.find_safe_tank_spawn(1, 0)
	_init_spawn_protection()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event):
	if is_dead:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		tank_cam.handle_mouse_motion(event.relative)

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			elif crew_hp[1] >= 0.20 and modules["barrel"] >= 0.20 and fire_extinguish_timer <= 0.0:
				if weapon.fire(self, model.muzzle, mats, tank_cam, world):
					recoil_pitch = 0.032
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				tank_cam.is_zoomed = not tank_cam.is_zoomed

	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_SHIFT:
			tank_cam.is_gunner_sight = not tank_cam.is_gunner_sight
		elif event.physical_keycode == KEY_1:
			weapon.select_shell(0)
		elif event.physical_keycode == KEY_2:
			weapon.select_shell(1)
		elif event.physical_keycode == KEY_3:
			weapon.select_shell(2)
		elif event.physical_keycode == KEY_O:
			xray_enabled = not xray_enabled
			model.set_xray(xray_enabled, crew_hp)
		elif event.physical_keycode == KEY_R:
			if is_repairing:
				is_repairing = false
				repair_timer = 0.0
			elif _has_damaged_modules():
				is_repairing = true
				var base_repair := 3.5 + float(_count_damaged_modules()) * 2.5
				repair_duration = base_repair if _get_commander_multiplier() >= 1.0 else base_repair * 1.3
				repair_timer = repair_duration
		elif event.physical_keycode == KEY_6:
			trigger_fire_extinguisher()
		elif event.physical_keycode == KEY_G:
			deploy_smoke()

func _physics_process(delta):
	if is_dead:
		if tank_cam != null:
			if is_instance_valid(last_attacker) and last_attacker is Node3D:
				var rel: Vector3 = last_attacker.global_position - global_position
				tank_cam.aim_yaw = lerp_angle(tank_cam.aim_yaw, atan2(rel.x, rel.z), clampf(delta * 2.5, 0.0, 1.0))
				tank_cam.aim_pitch = lerpf(tank_cam.aim_pitch, -0.22, clampf(delta * 2.5, 0.0, 1.0))
			var cup_pos := model.cupola.global_position if (is_instance_valid(model.cupola) and is_instance_valid(model.turret) and model.turret.get_parent() == model.hull_pivot) else (global_position + Vector3(0, 2.3, 0))
			tank_cam.update(delta, global_position, cup_pos, 0.0, get_world_3d(), get_rid())
		return

	_update_spawn_protection(delta)
	_update_fire_system(delta)
	if is_dead:
		return
	_update_crew_replacement(delta)

	if is_repairing:
		repair_timer -= delta
		if repair_timer <= 0.0:
			_complete_repair()

	_update_track_physics(delta)
	_update_hull_tilt(delta, susp_pitch + recoil_pitch, susp_roll)

	weapon.update(delta, model.barrel_group, _get_loader_multiplier())

	if crew_hp[1] >= 0.20 and fire_extinguish_timer <= 0.0 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_physical_key_pressed(KEY_SPACE):
		weapon.fire_mg(self, model.coax_mg_muzzle, mats, world)

	if sfx != null:
		var thr = int(Input.is_physical_key_pressed(KEY_W)) - int(Input.is_physical_key_pressed(KEY_S))
		sfx.update_engine(delta, engine_rpm, current_speed, max_forward_speed, thr, modules["engine"] >= 0.20)

	var gun_xf := model.gun.global_transform
	var optic_pos := gun_xf.origin - gun_xf.basis.z.normalized() * 0.55 + gun_xf.basis.y.normalized() * 0.24 - gun_xf.basis.x.normalized() * 0.36
	var optic_basis := gun_xf.basis.orthonormalized()
	var zoom_t = tank_cam.update(
		delta,
		global_position,
		model.cupola.global_position,
		current_speed / max_forward_speed,
		get_world_3d(),
		get_rid(),
		optic_pos,
		optic_basis,
		true
	)

	var aim_hit = tank_cam.get_aim_hit(get_world_3d(), get_rid())
	var aim_point: Vector3 = aim_hit.position
	_update_turret_aim(aim_point, turret_turn_speed, 0.55, MIN_ELEV, MAX_ELEV, delta)
	model.sync_barrel_collider(self)

	var aim_dist_m := -1
	if aim_hit.has("collider"):
		aim_dist_m = int(round(global_position.distance_to(aim_point)))

	# Crosshair zırh delme göstergesi (sadece canlı düşman tanklarda)
	var pen_status := -1
	if aim_hit.has("collider") and aim_hit.collider is Node and aim_hit.collider.is_in_group("enemy") and not ("is_dead" in aim_hit.collider and aim_hit.collider.is_dead):
		var ray_dir = (aim_point - tank_cam.cam.global_position).normalized()
		var dist = tank_cam.cam.global_position.distance_to(aim_point)
		var spec = weapon.get_current_spec()
		var est_speed = spec.muzzle_speed * max(0.35, 1.0 - spec.drag * (dist / spec.muzzle_speed))
		var eval = ArmorMath.evaluate_hit(spec, aim_hit.collider, aim_point, aim_hit.normal, ray_dir, est_speed, dist)
		pen_status = eval.status

	if hud != null:
		hud.update_hud(
			weapon.reload_timer,
			weapon.reload_time,
			pen_status,
			current_speed,
			int(round(engine_rpm)),
			current_gear,
			global_position,
			rotation.y,
			rotation.y + model.turret.rotation.y,
			crew_hp,
			modules,
			weapon.current_shell_idx,
			zoom_t,
			world,
			tank_cam.is_gunner_sight,
			aim_dist_m,
			weapon.get_current_spec(),
			tank_cam.cam.fov
		)

func _update_track_physics(delta: float):
	var cmd_mult := _get_commander_multiplier()
	var left_ok = modules["left_track"] >= 0.20
	var right_ok = modules["right_track"] >= 0.20
	var can_drive = (not is_repairing) and fire_extinguish_timer <= 0.0 and crew_hp[0] >= 0.20 and modules["engine"] >= 0.20 and modules["transmission"] >= 0.20 and (left_ok or right_ok)

	var throttle = (int(Input.is_physical_key_pressed(KEY_W)) - int(Input.is_physical_key_pressed(KEY_S))) if can_drive else 0
	var steer = (int(Input.is_physical_key_pressed(KEY_A)) - int(Input.is_physical_key_pressed(KEY_D))) if can_drive else 0
	var driver_mult = cmd_mult if can_drive else 0.0

	# Tek palet hasarlıysa sağlam palet tankı hasarlı tarafa doğru çeker
	if can_drive and (not left_ok or not right_ok):
		driver_mult *= 0.45
		if throttle != 0:
			steer = 1 * throttle if not left_ok else -1 * throttle
		else:
			steer = 0

	var prev_speed = current_speed
	if throttle != 0:
		var target_speed = (max_forward_speed if throttle > 0 else -max_reverse_speed) * driver_mult
		if steer != 0:
			target_speed *= 0.82
		var rate = brake_decel if sign(throttle) != sign(current_speed) and abs(current_speed) > 0.5 else engine_accel
		current_speed = move_toward(current_speed, target_speed, rate * delta)
	else:
		current_speed = move_toward(current_speed, 0.0, coast_drag * delta)

	var forward_dir = -transform.basis.z
	if is_on_floor():
		var slope_dot = forward_dir.dot(get_floor_normal())
		if absf(slope_dot) > 0.05:
			var slope_accel = slope_dot * GRAVITY * 0.65
			if (slope_dot < 0.0 and current_speed > 0.0) or (slope_dot > 0.0 and current_speed < 0.0):
				current_speed += slope_accel * delta

	var target_ang = float(steer) * max_turn_speed * driver_mult * get_terrain_turn_mult()
	if abs(current_speed) < 0.8 and throttle == 0:
		target_ang *= 1.15
	angular_vel = move_toward(angular_vel, target_ang, turn_accel * delta)
	rotation.y += angular_vel * delta

	_apply_tank_motion(delta)

	var half_track_width = 2.0
	var left_track_speed = current_speed - angular_vel * half_track_width
	var right_track_speed = current_speed + angular_vel * half_track_width
	model.spin_wheels(left_track_speed, right_track_speed, delta)

	var moving = abs(current_speed) > 1.2 or abs(angular_vel) > 0.35
	model.dust_left.emitting = moving and is_on_floor()
	model.dust_right.emitting = moving and is_on_floor()

	var accel = (current_speed - prev_speed) / max(delta, 0.001)
	var target_pitch = clamp(accel * 0.0045, -0.045, 0.045)
	var target_roll = clamp(angular_vel * current_speed * 0.0035, -0.05, 0.05)
	susp_pitch = lerp(susp_pitch, target_pitch, 7.0 * delta)
	susp_roll = lerp(susp_roll, target_roll, 7.0 * delta)
	recoil_pitch = move_toward(recoil_pitch, 0.0, 0.14 * delta)

	var kmh = abs(current_speed) * 3.6
	var gear_ratio := 0.0
	if current_speed < -0.4:
		current_gear = "R"
		gear_ratio = clamp(kmh / 18.0, 0.2, 1.0)
	elif kmh < 1.2 and throttle == 0 and steer == 0:
		current_gear = "N"
		gear_ratio = 0.0
	elif kmh < 10.0:
		current_gear = "1"
		gear_ratio = clamp(kmh / 10.0, 0.15, 1.0)
	elif kmh < 20.0:
		current_gear = "2"
		gear_ratio = clamp((kmh - 8.0) / 12.0, 0.25, 1.0)
	elif kmh < 30.0:
		current_gear = "3"
		gear_ratio = clamp((kmh - 17.0) / 13.0, 0.3, 1.0)
	else:
		current_gear = "4"
		gear_ratio = clamp((kmh - 26.0) / 15.0, 0.35, 1.0)

	var load_boost = 280.0 if (throttle != 0 or steer != 0) else 0.0
	var target_rpm = 820.0 + gear_ratio * 1350.0 + load_boost
	engine_rpm = lerp(engine_rpm, clamp(target_rpm, 800.0, 2450.0), 6.0 * delta)

func _on_armor_hit_feedback(hit_pos: Vector3):
	tank_cam.add_shake(0.45)
	if hud != null and hud.has_method("show_damage_indicator"):
		hud.show_damage_indicator(hit_pos, global_position, rotation.y)

func _on_he_splash_feedback(hit_pos: Vector3, falloff: float):
	tank_cam.add_shake(0.35 * falloff)
	if hud != null and hud.has_method("show_damage_indicator"):
		hud.show_damage_indicator(hit_pos, global_position, rotation.y)

func _on_crew_or_module_changed():
	if xray_enabled:
		model.update_xray_crew(crew_hp)

func _count_damaged_modules() -> int:
	var count := 0
	for k in modules:
		if k != "ammo_left" and k != "ammo_right" and modules[k] < 0.99:
			count += 1
	return count

func _has_damaged_modules() -> bool:
	return _count_damaged_modules() > 0

func _complete_repair():
	is_repairing = false
	repair_timer = 0.0
	for k in modules:
		if k != "ammo_left" and k != "ammo_right":
			modules[k] = 1.0
	_sync_damage_visuals()

func _on_tank_destroyed(ammo_rack: bool):
	is_dead = true
	_clear_fire_vfx()
	remove_from_group("damageable")
	is_repairing = false
	repair_timer = 0.0
	current_speed = 0.0
	angular_vel = 0.0
	velocity = Vector3.ZERO
	if tank_cam != null:
		tank_cam.is_zoomed = false
		tank_cam.is_gunner_sight = false
	if xray_enabled:
		xray_enabled = false
		model.set_xray(false, crew_hp)
	model.turn_into_wreck(self, mats)
	if sfx != null:
		sfx.update_engine(0.0, 0.0, 0.0, max_forward_speed, 0, false)
	if ammo_rack:
		TankVFX.spawn_explosion(self, mats, global_position + Vector3(0, 1.5, 0), 2.3)
		TankSFX.play_ammo_explosion(self, global_position)
		if world != null and "battle_manager" in world and world.battle_manager != null:
			model.launch_turret_toss(self)
	else:
		TankVFX.spawn_explosion(self, mats, global_position + Vector3(0, 1.5, 0), 1.8)
	if world != null and "battle_manager" in world and world.battle_manager != null:
		world.battle_manager.record_kill(last_attacker, self, last_weapon_name, ammo_rack, damagers)
		world.battle_manager.on_player_destroyed()
	else:
		get_tree().create_timer(2.0, false).timeout.connect(_respawn)

func _respawn():
	if not is_inside_tree():
		return
	last_attacker = null
	damagers.clear()
	add_to_group("damageable")
	crew_hp = VehicleData.make_crew_hp(tank_class)
	_reset_modules()
	_reset_damage_systems()
	if weapon != null:
		weapon.reset_ammo()
	_sync_damage_visuals()
	if xray_enabled:
		model.update_xray_crew(crew_hp)
	var spawn_pt := Vector3(0.0, 1.0, 0.0)
	if world != null and world.has_method("find_safe_tank_spawn"):
		spawn_pt = world.find_safe_tank_spawn()
	global_position = spawn_pt
	rotation = Vector3.ZERO
	current_speed = 0.0
	angular_vel = 0.0
	velocity = Vector3.ZERO
	is_dead = false
	_init_spawn_protection()
