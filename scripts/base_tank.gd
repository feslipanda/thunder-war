extends CharacterBody3D

const GameMaterials = preload("res://scripts/game_materials.gd")
const TankModel = preload("res://scripts/tank_model.gd")
const ArmorMath = preload("res://scripts/tank_armor.gd")
const VehicleData = preload("res://scripts/vehicle_data.gd")

const GRAVITY := 24.0

var mats: GameMaterials
var model: TankModel

var tank_class := "medium"
var crew_hp: Array = [1.0, 1.0, 1.0, 1.0]
var modules := {"turret_ring": 1.0, "barrel": 1.0, "left_track": 1.0, "right_track": 1.0, "engine": 1.0, "transmission": 1.0, "ammo_left": 1.0, "ammo_right": 1.0}
var current_speed := 0.0
var smoothed_normal := Vector3.UP
var is_dead := false
var last_attacker: Node = null
var last_weapon_name := "Top"
var damagers: Array = []
var spawn_protection_timer := 0.0
var spawn_origin := Vector3.ZERO

func _init_spawn_protection():
	spawn_origin = global_position
	spawn_protection_timer = 10.0

func _update_spawn_protection(delta: float):
	if spawn_protection_timer > 0.0:
		if global_position.distance_to(spawn_origin) > 30.0:
			spawn_protection_timer = 0.0
		else:
			spawn_protection_timer = maxf(0.0, spawn_protection_timer - delta)

func is_spawn_protected() -> bool:
	return spawn_protection_timer > 0.0

func _record_damager(attacker: Node):
	if is_instance_valid(attacker):
		last_attacker = attacker
		if not damagers.has(attacker):
			damagers.append(attacker)

func _reset_modules():
	modules = {"turret_ring": 1.0, "barrel": 1.0, "left_track": 1.0, "right_track": 1.0, "engine": 1.0, "transmission": 1.0, "ammo_left": 1.0, "ammo_right": 1.0}

func _get_commander_multiplier() -> float:
	var cmd_ok: bool = (crew_hp.size() > 2 and float(crew_hp[2]) >= 0.20) if tank_class == "light" else (crew_hp.size() > 3 and float(crew_hp[3]) >= 0.20)
	return 1.0 if cmd_ok else 0.8

func _get_loader_multiplier() -> float:
	var loader_ok: bool = crew_hp.size() > 2 and float(crew_hp[2]) >= 0.20
	return (1.0 if loader_ok else 0.45) * _get_commander_multiplier()

func _sync_damage_visuals():
	model.set_barrel_damaged(modules["barrel"] < 0.20)
	model.set_track_damaged(-1, modules["left_track"] < 0.20)
	model.set_track_damaged(1, modules["right_track"] < 0.20)

func _update_hull_tilt(delta: float, extra_pitch := 0.0, extra_roll := 0.0):
	var target_normal = get_floor_normal() if is_on_floor() else Vector3.UP
	smoothed_normal = smoothed_normal.lerp(target_normal, 8.0 * delta).normalized()
	var local_normal = transform.basis.inverse() * smoothed_normal
	var slope_pitch = atan2(local_normal.z, local_normal.y)
	var slope_roll = -atan2(local_normal.x, local_normal.y)
	model.hull_pivot.rotation.x = clamp(slope_pitch, -0.45, 0.45) + extra_pitch
	model.hull_pivot.rotation.z = clamp(slope_roll, -0.45, 0.45) + extra_roll

func _update_turret_aim(aim_point: Vector3, turn_speed: float, elev_speed: float, min_elev_deg: float, max_elev_deg: float, delta: float) -> float:
	if crew_hp[1] < 0.20 or modules["turret_ring"] < 0.20:
		return PI
	var cmd_mult := _get_commander_multiplier()
	var local_p = model.hull_pivot.to_local(aim_point)
	var target_yaw = atan2(-local_p.x, -local_p.z)
	var diff = wrapf(target_yaw - model.turret.rotation.y, -PI, PI)
	model.turret.rotation.y += clamp(diff, -turn_speed * cmd_mult * delta, turn_speed * cmd_mult * delta)

	var tp = model.turret.to_local(aim_point) - model.gun.position
	var target_elev = clamp(atan2(tp.y, Vector2(tp.x, tp.z).length()), deg_to_rad(min_elev_deg), deg_to_rad(max_elev_deg))
	model.gun.rotation.x = move_toward(model.gun.rotation.x, target_elev, elev_speed * cmd_mult * delta)
	return diff

func _apply_tank_motion(delta: float):
	var fwd := -transform.basis.z
	velocity.x = fwd.x * current_speed
	velocity.z = fwd.z * current_speed
	if is_on_floor():
		velocity.y = minf(velocity.y, -0.5)
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if velocity.y <= 0.0:
		apply_floor_snap()
	for i in range(get_slide_collision_count()):
		var col_obj := get_slide_collision(i).get_collider()
		if col_obj is Node and col_obj.is_in_group("destructible") and col_obj.has_method("knock_over"):
			var push_dir := fwd if current_speed >= 0.0 else -fwd
			col_obj.knock_over(push_dir)

func receive_armor_hit(hit_pos: Vector3, ray_dir: Vector3, spec: Dictionary, attacker: Node = null) -> Dictionary:
	if is_dead or is_spawn_protected():
		return {"names": [], "hit_ammo": false, "hit_ammo_sides": [false, false], "damaged_mods": []}
	_record_damager(attacker)
	last_weapon_name = str(spec.get("id", "Top"))
	_on_armor_hit_feedback(hit_pos)
	var res = ArmorMath.apply_internal_spall(self, crew_hp, modules, hit_pos, ray_dir, spec)
	_sync_damage_visuals()
	_on_crew_or_module_changed()
	var names: Array[String] = []
	for idx in res.knocked:
		names.append(ArmorMath.CREW_NAMES[idx])
	_check_crew_status(res.hit_ammo)
	return {"names": names, "hit_ammo": res.hit_ammo, "hit_ammo_sides": res.hit_ammo_sides, "damaged_mods": res.damaged_mods}

func receive_he_splash(hit_pos: Vector3, spec: Dictionary, attacker: Node = null):
	if is_dead or is_spawn_protected():
		return
	var blast_radius: float = spec.get("blast_radius", 0.0)
	var exp_kg: float = spec.get("explosive_kg", 0.0)
	var distance: float = global_position.distance_to(hit_pos)
	if blast_radius > 0.0 and distance < blast_radius and exp_kg > 0.0:
		_record_damager(attacker)
		last_weapon_name = str(spec.get("id", "HE"))
		var falloff: float = 1.0 - distance / blast_radius
		_on_he_splash_feedback(hit_pos, falloff)
		var dmg_scale: float = clampf(exp_kg * 0.13, 0.16, 1.0) * falloff
		for i in range(crew_hp.size()):
			if crew_hp[i] >= 0.20 and randf() < clampf(0.28 + exp_kg * 0.05, 0.28, 0.88) * falloff:
				crew_hp[i] = max(0.0, crew_hp[i] - dmg_scale)
		if exp_kg >= 0.5:
			for mod_key in ["left_track", "right_track", "barrel", "engine"]:
				if randf() < 0.65 * falloff:
					modules[mod_key] = max(0.0, modules[mod_key] - dmg_scale * 0.9)
			_sync_damage_visuals()
		_on_crew_or_module_changed()
		_check_crew_status(false)

func receive_mg_hit(hit_pos: Vector3, hit_normal: Vector3, ray_dir: Vector3, spec: Dictionary, speed: float, attacker: Node = null) -> bool:
	if is_dead or is_spawn_protected():
		return false
	var hit = ArmorMath.evaluate_hit(spec, self, hit_pos, hit_normal, ray_dir, speed)
	if hit.pen_mm < hit.effective_mm * 0.9:
		return false
	_record_damager(attacker)
	last_weapon_name = str(spec.get("id", "MG"))
	var result = ArmorMath.apply_internal_spall(self, crew_hp, modules, hit_pos, ray_dir, spec)
	_sync_damage_visuals()
	_on_crew_or_module_changed()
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
		_on_tank_destroyed(ammo_rack)

func _on_armor_hit_feedback(_hit_pos: Vector3):
	pass

func _on_he_splash_feedback(_hit_pos: Vector3, _falloff: float):
	pass

func _on_crew_or_module_changed():
	pass

func _on_tank_destroyed(_ammo_rack: bool):
	pass
