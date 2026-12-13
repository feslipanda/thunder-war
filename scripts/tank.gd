extends CharacterBody3D

const GameMaterials = preload("res://scripts/game_materials.gd")
const TankModel = preload("res://scripts/tank_model.gd")
const TankCamera = preload("res://scripts/tank_camera.gd")
const TankWeapon = preload("res://scripts/tank_weapon.gd")
const TankHUD = preload("res://scripts/hud.gd")
const TankVFX = preload("res://scripts/tank_vfx.gd")
const ArmorMath = preload("res://scripts/tank_armor.gd")
const TankSFX = preload("res://scripts/tank_sfx.gd")
const WorldBuilder = preload("res://scripts/world_builder.gd")

# ===== TANK FİZİK AYARLARI =====
const PLAYER_TANK_STATS = {
	"light": {"forward_speed": 56.0 / 3.6, "reverse_speed": 24.0 / 3.6, "reload_time": 1.6},
	"medium": {"forward_speed": 40.0 / 3.6, "reverse_speed": 18.0 / 3.6, "reload_time": 2.0},
	"heavy": {"forward_speed": 28.0 / 3.6, "reverse_speed": 12.0 / 3.6, "reload_time": 2.8},
}
const ENGINE_ACCEL = 6.5
const BRAKE_DECEL = 15.0
const COAST_DRAG = 3.2
const MAX_TURN_SPEED = 1.35      # rad/sn
const TURN_ACCEL = 4.2
const TURRET_TURN_SPEED = 1.15
const GRAVITY = 24.0
const MIN_ELEV = -8.0
const MAX_ELEV = 22.0

var mats: GameMaterials
var model: TankModel
var tank_cam: TankCamera
var weapon: TankWeapon
var sfx: Node

@onready var world: Node = get_node_or_null("../World")
@onready var hud: TankHUD = get_node_or_null("../HUD")

var tank_class := "medium"
var max_forward_speed: float = 40.0 / 3.6
var max_reverse_speed: float = 18.0 / 3.6
var crew_hp := [1.0, 1.0, 1.0, 1.0] # 0:Driver, 1:Gunner, 2:Loader, 3:Commander
var modules := {"turret_ring": 1.0, "barrel": 1.0, "left_track": 1.0, "right_track": 1.0, "engine": 1.0, "transmission": 1.0, "ammo_left": 1.0, "ammo_right": 1.0}
var current_speed = 0.0
var angular_vel = 0.0
var susp_pitch = 0.0
var susp_roll = 0.0
var recoil_pitch = 0.0
var smoothed_normal = Vector3.UP
var engine_rpm := 820.0
var current_gear := "N"
var xray_enabled := false
var is_dead := false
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
		queue_free()
		return
	if get_tree().root.has_meta("selected_tank_class"):
		tank_class = get_tree().root.get_meta("selected_tank_class")
	var tank_stats: Dictionary = PLAYER_TANK_STATS.get(tank_class, PLAYER_TANK_STATS["medium"])
	max_forward_speed = float(tank_stats["forward_speed"])
	max_reverse_speed = float(tank_stats["reverse_speed"])
	add_to_group("tank")
	add_to_group("player")
	floor_snap_length = 0.85
	floor_max_angle = deg_to_rad(45.0)

	mats = GameMaterials.new()
	model = TankModel.new()
	model.build(self, mats, false, tank_class, 4)

	tank_cam = TankCamera.new()
	tank_cam.setup(self)

	weapon = TankWeapon.new()
	weapon.set_tank_class(tank_class)
	weapon.reload_time = float(tank_stats["reload_time"])
	sfx = Node.new()
	sfx.set_script(TankSFX)
	add_child(sfx)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event):
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		tank_cam.handle_mouse_motion(event.relative)

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			elif crew_hp[1] >= 0.20 and modules["barrel"] >= 0.20:
				if weapon.fire(self, model.muzzle, mats, tank_cam, world):
					recoil_pitch = 0.032
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				tank_cam.is_zoomed = event.pressed

	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			tank_cam.is_zoomed = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.physical_keycode == KEY_1:
			weapon.select_shell(0)
		elif event.physical_keycode == KEY_2:
			weapon.select_shell(1)
		elif event.physical_keycode == KEY_3:
			weapon.select_shell(2)
		elif event.physical_keycode == KEY_O:
			xray_enabled = not xray_enabled
			model.set_xray(xray_enabled, crew_hp)
		elif event.physical_keycode == KEY_R and not is_dead:
			if is_repairing:
				is_repairing = false
				repair_timer = 0.0
			elif _has_damaged_modules():
				is_repairing = true
				repair_duration = 5.5 if crew_hp[3] >= 0.20 else 7.0
				repair_timer = repair_duration

func _physics_process(delta):
	if is_dead:
		if tank_cam != null:
			tank_cam.update(delta, global_position, model.cupola.global_position, 0.0, get_world_3d(), get_rid())
		return

	if is_repairing:
		repair_timer -= delta
		if repair_timer <= 0.0:
			_complete_repair()

	_update_track_physics(delta)
	_update_suspension(delta)

	var cmd_mult = 1.0 if crew_hp[3] >= 0.20 else 0.8
	var loader_mult = (1.0 if crew_hp[2] >= 0.20 else 0.0) * cmd_mult
	weapon.update(delta, model.barrel_group, loader_mult)

	if crew_hp[1] >= 0.20 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_physical_key_pressed(KEY_SPACE):
		weapon.fire_mg(self, model.coax_mg_muzzle, mats, world)

	if sfx != null:
		var thr = int(Input.is_physical_key_pressed(KEY_W)) - int(Input.is_physical_key_pressed(KEY_S))
		sfx.update_engine(delta, engine_rpm, current_speed, max_forward_speed, thr, modules["engine"] >= 0.20)

	var zoom_t = tank_cam.update(
		delta,
		global_position,
		model.cupola.global_position,
		current_speed / max_forward_speed,
		get_world_3d(),
		get_rid()
	)

	var aim_hit = tank_cam.get_aim_hit(get_world_3d(), get_rid())
	var aim_point: Vector3 = aim_hit.position
	_update_turret(aim_point, delta)
	model.sync_barrel_collider(self)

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
			world
		)

func _update_track_physics(delta: float):
	var cmd_mult = 1.0 if crew_hp[3] >= 0.20 else 0.8
	var left_ok = modules["left_track"] >= 0.20
	var right_ok = modules["right_track"] >= 0.20
	var can_drive = (not is_repairing) and crew_hp[0] >= 0.20 and modules["engine"] >= 0.20 and modules["transmission"] >= 0.20 and (left_ok or right_ok)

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
		var rate = BRAKE_DECEL if sign(throttle) != sign(current_speed) and abs(current_speed) > 0.5 else ENGINE_ACCEL
		current_speed = move_toward(current_speed, target_speed, rate * delta)
	else:
		current_speed = move_toward(current_speed, 0.0, COAST_DRAG * delta)

	var forward_dir = -transform.basis.z
	if is_on_floor():
		var slope_dot = forward_dir.dot(get_floor_normal())
		if slope_dot < -0.05 and current_speed > 0.0:
			current_speed = max(0.0, current_speed + slope_dot * 4.5 * delta)

	var target_ang = float(steer) * MAX_TURN_SPEED * driver_mult
	if abs(current_speed) < 0.8:
		target_ang *= 0.85
	angular_vel = move_toward(angular_vel, target_ang, TURN_ACCEL * delta)
	rotation.y += angular_vel * delta

	velocity.x = forward_dir.x * current_speed
	velocity.z = forward_dir.z * current_speed
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()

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

func _update_suspension(delta: float):
	var target_normal = get_floor_normal() if is_on_floor() else Vector3.UP
	smoothed_normal = smoothed_normal.lerp(target_normal, 8.0 * delta).normalized()

	var local_normal = transform.basis.inverse() * smoothed_normal
	var slope_pitch = atan2(local_normal.z, local_normal.y)
	var slope_roll = -atan2(local_normal.x, local_normal.y)

	model.hull_pivot.rotation.x = clamp(slope_pitch, -0.45, 0.45) + susp_pitch + recoil_pitch
	model.hull_pivot.rotation.z = clamp(slope_roll, -0.45, 0.45) + susp_roll

func _update_turret(aim_point: Vector3, delta: float):
	if crew_hp[1] < 0.20 or modules["turret_ring"] < 0.20:
		return
	var cmd_mult = 1.0 if crew_hp[3] >= 0.20 else 0.8
	var local_p = model.hull_pivot.to_local(aim_point)
	var target_yaw = atan2(-local_p.x, -local_p.z)
	var diff = wrapf(target_yaw - model.turret.rotation.y, -PI, PI)
	model.turret.rotation.y += clamp(diff, -TURRET_TURN_SPEED * cmd_mult * delta, TURRET_TURN_SPEED * cmd_mult * delta)

	var tp = model.turret.to_local(aim_point) - model.gun.position
	var target_elev = atan2(tp.y, Vector2(tp.x, tp.z).length())
	target_elev = clamp(target_elev, deg_to_rad(MIN_ELEV), deg_to_rad(MAX_ELEV))
	model.gun.rotation.x = move_toward(model.gun.rotation.x, target_elev, 0.9 * cmd_mult * delta)

func receive_armor_hit(hit_pos: Vector3, ray_dir: Vector3, spec: Dictionary) -> Dictionary:
	if is_dead:
		return {"names": [], "hit_ammo": false, "damaged_mods": []}
	tank_cam.add_shake(0.45)
	if hud != null and hud.has_method("show_damage_indicator"):
		hud.show_damage_indicator(hit_pos, global_position, rotation.y)
	var res = ArmorMath.apply_internal_spall(self, crew_hp, modules, hit_pos, ray_dir, spec)
	model.set_barrel_damaged(modules["barrel"] < 0.20)
	model.set_track_damaged(-1, modules["left_track"] < 0.20)
	model.set_track_damaged(1, modules["right_track"] < 0.20)
	if xray_enabled:
		model.update_xray_crew(crew_hp)
	var names: Array[String] = []
	for idx in res.knocked:
		names.append(ArmorMath.CREW_NAMES[idx])
	_check_crew_status(res.hit_ammo)
	return {"names": names, "hit_ammo": res.hit_ammo, "damaged_mods": res.damaged_mods}

func receive_he_splash(hit_pos: Vector3, spec: Dictionary):
	if is_dead:
		return
	var blast_radius: float = spec.get("blast_radius", 0.0)
	var distance = global_position.distance_to(hit_pos)
	if blast_radius > 0.0 and distance < blast_radius and spec.explosive_kg >= 5.0:
		tank_cam.add_shake(0.35)
		if hud != null and hud.has_method("show_damage_indicator"):
			hud.show_damage_indicator(hit_pos, global_position, rotation.y)
		var hit_chance = 0.35 * (1.0 - distance / blast_radius)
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
	if xray_enabled:
		model.update_xray_crew(crew_hp)
	_check_crew_status(result.hit_ammo)
	return true

func _has_damaged_modules() -> bool:
	for k in modules:
		if k != "ammo_left" and k != "ammo_right" and modules[k] < 0.99:
			return true
	return false

func _complete_repair():
	is_repairing = false
	repair_timer = 0.0
	for k in modules:
		if k != "ammo_left" and k != "ammo_right":
			modules[k] = 1.0
	model.set_barrel_damaged(false)
	model.set_track_damaged(-1, false)
	model.set_track_damaged(1, false)

func _check_crew_status(ammo_rack := false):
	if is_dead:
		return
	var alive := 0
	for hp in crew_hp:
		if hp >= 0.20:
			alive += 1
	if ammo_rack or alive < 2:
		is_repairing = false
		repair_timer = 0.0
		TankVFX.spawn_explosion(self, mats, global_position + Vector3(0, 1.5, 0), 1.8)
		if ammo_rack:
			TankSFX.play_ammo_explosion(self, global_position)
		crew_hp = [1.0, 1.0, 1.0, 1.0]
		modules = {"turret_ring": 1.0, "barrel": 1.0, "left_track": 1.0, "right_track": 1.0, "engine": 1.0, "transmission": 1.0, "ammo_left": 1.0, "ammo_right": 1.0}
		model.set_barrel_damaged(false)
		model.set_track_damaged(-1, false)
		model.set_track_damaged(1, false)
		if xray_enabled:
			model.update_xray_crew(crew_hp)
		var spawn_pt := Vector3(0.0, 1.0, 0.0)
		if world != null and world.has_method("find_safe_tank_spawn"):
			spawn_pt = world.find_safe_tank_spawn()
		global_position = spawn_pt
		rotation = Vector3.ZERO
		current_speed = 0.0
		angular_vel = 0.0
