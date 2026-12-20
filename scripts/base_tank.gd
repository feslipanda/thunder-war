extends CharacterBody3D

const TankModel = preload("res://scripts/tank_model.gd")

const GRAVITY := 9.81

# --- Zemin: eğim ve kar kuralları ---
const FLOOR_ANGLE_DEG := 70.0     # CharacterBody3D'nin "zemin" saydığı en dik açı (45'ten büyük olmalı, yoksa dik yamaç duvar olur ve kayma çalışmaz)
const CLIMB_LIMIT_DEG := 45.0     # bu açı ve üstünde tank yokuş çıkamaz, geri kayar
const EASY_SLOPE_DEG := 8.0       # bunun altındaki eğim hızı etkilemez
const SLIDE_MAX_SPEED := 4.5      # dik yamaçta geri kayma hızı (m/s)
const SNOW_SPEED_LOSS := 0.30     # tam karlı haritada düz zeminde hız kaybı
const SNOW_TURN_LOSS := 0.35      # tam karlı haritada dönüş kaybı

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

var _snow_cover := 0.0
var _snow_known := false
var _snow_particles_applied := false
var _snow_track_accum := 0.0
var _snow_track_pool: Array[MeshInstance3D] = []
var _slide_velocity := Vector3.ZERO
static var _snow_track_mesh: BoxMesh = null
static var _snow_track_mat: StandardMaterial3D = null
const MAX_SNOW_TRACKS := 40

# Derinlemesine hasar sistemi: yangın/FPE, mürettebat koltuk değişimi, duman bombası
const FIRE_EXTINGUISH_DURATION := 1.5
const CREW_REPLACE_DURATION := 6.5
const SMOKE_COOLDOWN_DURATION := 12.0

var is_on_fire := false
var fire_extinguisher_charges := 2
var fire_extinguish_timer := 0.0
var _fire_tick_timer := 0.0
var _fire_vfx: CPUParticles3D = null

var crew_replace_timer := 0.0
var crew_replace_target := -1
var crew_replace_source := -1

var smoke_charges := 2
var smoke_cooldown := 0.0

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

# Haritanın kar oranı (0..1). Profil henüz hazır değilse 0 döner ve bir sonraki karede tekrar denenir.
func get_snow_cover() -> float:
	if _snow_known:
		return _snow_cover
	var scene := get_tree().current_scene
	var world_node: Node = scene.get_node_or_null("World") if scene != null else null
	if world_node != null and "map_profile" in world_node and not (world_node.map_profile as Dictionary).is_empty():
		_snow_cover = clampf(float(world_node.map_profile.get("snow", 0.0)), 0.0, 1.0)
		_snow_known = true
	return _snow_cover

func get_terrain_turn_mult() -> float:
	return 1.0 - SNOW_TURN_LOSS * get_snow_cover()

# Motor gücü 0.3..1.0 (hafif tank en güçlü). engine_accel'i güç göstergesi olarak kullanıyoruz.
func _get_power_ratio() -> float:
	var spec: Dictionary = VehicleData.get_tank_spec(tank_class)
	return clampf(float(spec.get("engine_accel", 3.1)) / 4.6, 0.3, 1.0)

# Kar + eğim yüzünden ileri hızın çarpanını döndürür, dik yamaçta geri kaymayı günceller.
func _update_terrain_traction(delta: float) -> float:
	var mult := 1.0 - SNOW_SPEED_LOSS * get_snow_cover()
	var target_slide := Vector3.ZERO
	if is_on_floor():
		var n := get_floor_normal()
		var slope_deg := rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))
		var down := Vector3(n.x, 0.0, n.z)
		if slope_deg > EASY_SLOPE_DEG and down.length_squared() > 0.0001:
			down = down.normalized()
			var fwd := -transform.basis.z
			var move_dir := fwd if current_speed >= 0.0 else -fwd
			var climbing := move_dir.dot(down) < 0.0
			if slope_deg >= CLIMB_LIMIT_DEG:
				target_slide = down * SLIDE_MAX_SPEED
				if climbing:
					mult = 0.0
			elif climbing:
				var t := clampf((slope_deg - EASY_SLOPE_DEG) / (CLIMB_LIMIT_DEG - EASY_SLOPE_DEG), 0.0, 1.0)
				mult *= 1.0 - t * lerpf(0.92, 0.55, _get_power_ratio())
	_slide_velocity = _slide_velocity.move_toward(target_slide, 6.0 * delta)
	return mult

func _apply_tank_motion(delta: float):
	_configure_snow_particles()
	var fwd := -transform.basis.z
	var drive := _update_terrain_traction(delta)
	velocity.x = fwd.x * current_speed * drive + _slide_velocity.x
	velocity.z = fwd.z * current_speed * drive + _slide_velocity.z
	if is_on_floor():
		velocity.y = minf(velocity.y, -0.5)
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if velocity.y <= 0.0:
		apply_floor_snap()
	_update_snow_tracks(delta)
	for i in range(get_slide_collision_count()):
		var col_obj := get_slide_collision(i).get_collider()
		if col_obj is Node and col_obj.is_in_group("destructible") and col_obj.has_method("knock_over"):
			var push_dir := fwd if current_speed >= 0.0 else -fwd
			col_obj.knock_over(push_dir)

# Karlı haritada mevcut toz parçacıklarını kar savrulması rengi ve davranışına dönüştürür.
func _configure_snow_particles() -> void:
	if _snow_particles_applied or model == null:
		return
	var snow := get_snow_cover()
	if not _snow_known:
		return
	_snow_particles_applied = true
	if snow <= 0.2:
		return
	var snow_ramp := GameMaterials.make_grad(
		[Color(0.95, 0.97, 1.0, 0.0), Color(0.88, 0.93, 0.98, 0.65), Color(0.82, 0.89, 0.96, 0.0)],
		[0.0, 0.2, 1.0]
	)
	for emitter in [model.dust_left, model.dust_right]:
		if is_instance_valid(emitter):
			emitter.color_ramp = snow_ramp
			emitter.spread = 38.0
			emitter.gravity = Vector3(0.0, -3.5, 0.0)
			emitter.initial_velocity_min = 2.0
			emitter.initial_velocity_max = 5.4
			emitter.scale_amount_min = 0.85
			emitter.scale_amount_max = 1.9

func _update_snow_tracks(delta: float) -> void:
	if get_snow_cover() <= 0.2 or not is_on_floor() or absf(current_speed) < 0.8:
		return
	# Karda dönüş sırasında savrulmayı görsel olarak belirginleştir.
	var turning := absf(rotation.y)
	if model != null and is_instance_valid(model.dust_left) and is_instance_valid(model.dust_right):
		var boost := 1.0 + clampf(absf(current_speed) / 14.0, 0.0, 0.6)
		model.dust_left.speed_scale = boost if turning >= 0.0 else 1.0
		model.dust_right.speed_scale = boost
	# Performans için ayrı palet izi düğümlerini sadece oyuncu tankında üret.
	if not is_in_group("player"):
		return
	_snow_track_accum += absf(current_speed) * delta
	if _snow_track_accum < 2.2:
		return
	_snow_track_accum = 0.0
	var scene := get_tree().current_scene
	if scene == null:
		return
	if _snow_track_mesh == null:
		_snow_track_mesh = BoxMesh.new()
		_snow_track_mesh.size = Vector3(0.62, 0.03, 1.85)
		_snow_track_mat = StandardMaterial3D.new()
		_snow_track_mat.albedo_color = Color(0.55, 0.62, 0.68, 0.55)
		_snow_track_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_snow_track_mat.roughness = 0.95
	for side in [-1.45, 1.45]:
		var mark := MeshInstance3D.new()
		mark.mesh = _snow_track_mesh
		mark.material_override = _snow_track_mat
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene.add_child(mark)
		var local_pos := Vector3(side, 0.04, 0.0)
		mark.global_position = to_global(local_pos)
		mark.rotation = Vector3(0.0, rotation.y, 0.0)
		_snow_track_pool.append(mark)
		while _snow_track_pool.size() > MAX_SNOW_TRACKS:
			var old: MeshInstance3D = _snow_track_pool.pop_front()
			if is_instance_valid(old):
				old.queue_free()

func receive_armor_hit(hit_pos: Vector3, ray_dir: Vector3, spec: Dictionary, attacker: Node = null) -> Dictionary:
	if is_dead or is_spawn_protected():
		return {"names": [], "hit_ammo": false, "hit_ammo_sides": [false, false], "damaged_mods": []}
	_record_damager(attacker)
	last_weapon_name = str(spec.get("id", "Top"))
	_on_armor_hit_feedback(hit_pos)
	var res = ArmorMath.apply_internal_spall(self, crew_hp, modules, hit_pos, ray_dir, spec)
	_maybe_start_fire(res.damaged_mods, 0.38, 0.22)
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
		var blast_dir := (hit_pos - global_position).normalized()
		if blast_dir.length_squared() < 0.001:
			blast_dir = Vector3.UP
		var hit_sample_pos := global_position + Vector3(0.0, 1.2, 0.0) + blast_dir * 1.5
		var facing_armor_mm := ArmorMath.get_armor_thickness_mm(self, hit_sample_pos, blast_dir)
		var overpressure_mm := (18.0 + exp_kg * 5.0) * (0.45 + 0.55 * falloff)
		var armor_factor := clampf(overpressure_mm / maxf(facing_armor_mm, 10.0), 0.10, 1.0)
		var dmg_scale: float = clampf(exp_kg * 0.13, 0.16, 1.0) * falloff * armor_factor
		for i in range(crew_hp.size()):
			if crew_hp[i] >= 0.20 and randf() < clampf(0.28 + exp_kg * 0.05, 0.28, 0.88) * falloff * armor_factor:
				crew_hp[i] = max(0.0, crew_hp[i] - dmg_scale)
		if exp_kg >= 0.5:
			# Dış modüller (palet/namlu) şok dalgasından zırhlı iç aksama göre daha fazla etkilenir
			var ext_dmg_scale: float = clampf(exp_kg * 0.13, 0.16, 1.0) * falloff
			for mod_key in ["left_track", "right_track", "barrel", "engine"]:
				var m_scale := dmg_scale if mod_key == "engine" else ext_dmg_scale
				if randf() < 0.65 * falloff:
					modules[mod_key] = max(0.0, modules[mod_key] - m_scale * 0.9)
			if modules.get("engine", 1.0) < 0.55 and randf() < 0.14 * falloff * armor_factor:
				start_fire()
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

func _maybe_start_fire(damaged_mods: Array, engine_chance: float, trans_chance: float):
	if is_on_fire or is_dead:
		return
	if damaged_mods.has("Motor") and randf() < engine_chance:
		start_fire()
	elif damaged_mods.has("Şanzıman") and randf() < trans_chance:
		start_fire()

func start_fire():
	if is_on_fire or is_dead:
		return
	is_on_fire = true
	fire_extinguish_timer = 0.0
	_fire_tick_timer = 0.8
	if _fire_vfx == null and mats != null:
		_fire_vfx = TankVFX.make_fire_emitter(mats)
		_fire_vfx.position = Vector3(0.0, 1.35, 1.95)
		add_child(_fire_vfx)
	elif is_instance_valid(_fire_vfx):
		_fire_vfx.emitting = true

func stop_fire():
	is_on_fire = false
	fire_extinguish_timer = 0.0
	_fire_tick_timer = 0.0
	if is_instance_valid(_fire_vfx):
		_fire_vfx.emitting = false

func _clear_fire_vfx():
	stop_fire()
	if is_instance_valid(_fire_vfx):
		_fire_vfx.queue_free()
	_fire_vfx = null

func trigger_fire_extinguisher() -> bool:
	if is_dead or not is_on_fire or fire_extinguisher_charges <= 0 or fire_extinguish_timer > 0.0:
		return false
	fire_extinguisher_charges -= 1
	fire_extinguish_timer = FIRE_EXTINGUISH_DURATION
	return true

func _update_fire_system(delta: float):
	if smoke_cooldown > 0.0:
		smoke_cooldown = maxf(0.0, smoke_cooldown - delta)
	if is_dead or not is_on_fire:
		return
	if fire_extinguish_timer > 0.0:
		fire_extinguish_timer -= delta
		if fire_extinguish_timer <= 0.0:
			stop_fire()
		return
	_fire_tick_timer -= delta
	if _fire_tick_timer <= 0.0:
		_fire_tick_timer = 1.0
		modules["engine"] = maxf(0.0, float(modules.get("engine", 1.0)) - 0.10)
		var alive_indices: Array[int] = []
		for i in range(crew_hp.size()):
			if float(crew_hp[i]) >= 0.20:
				alive_indices.append(i)
		if not alive_indices.is_empty():
			var victim_idx: int = alive_indices[randi() % alive_indices.size()]
			crew_hp[victim_idx] = maxf(0.0, float(crew_hp[victim_idx]) - 0.12)
		_sync_damage_visuals()
		_on_crew_or_module_changed()
		_check_crew_status(false)

func _count_alive_crew() -> int:
	var alive := 0
	for hp in crew_hp:
		if float(hp) >= 0.20:
			alive += 1
	return alive

func _find_crew_donor() -> int:
	for donor in [4, 3, 2]:
		if donor < crew_hp.size() and float(crew_hp[donor]) >= 0.20:
			return donor
	return -1

func _update_crew_replacement(delta: float):
	if is_dead or _count_alive_crew() < 2:
		crew_replace_timer = 0.0
		crew_replace_target = -1
		crew_replace_source = -1
		return
	if crew_replace_target != -1:
		if crew_replace_source < 0 or crew_replace_source >= crew_hp.size() or float(crew_hp[crew_replace_source]) < 0.20 or float(crew_hp[crew_replace_target]) >= 0.20:
			crew_replace_timer = 0.0
			crew_replace_target = -1
			crew_replace_source = -1
			return
		crew_replace_timer -= delta
		if crew_replace_timer <= 0.0:
			crew_hp[crew_replace_target] = float(crew_hp[crew_replace_source])
			crew_hp[crew_replace_source] = 0.0
			crew_replace_target = -1
			crew_replace_source = -1
			_on_crew_or_module_changed()
		return
	var donor := _find_crew_donor()
	if donor == -1:
		return
	# Öncelik: Silahçı (1) yoksa onu, yoksa Sürücü (0) yerine geç
	for target_idx in [1, 0]:
		if target_idx < crew_hp.size() and float(crew_hp[target_idx]) < 0.20:
			crew_replace_target = target_idx
			crew_replace_source = donor
			crew_replace_timer = CREW_REPLACE_DURATION
			break

func deploy_smoke() -> bool:
	if is_dead or smoke_charges <= 0 or smoke_cooldown > 0.0 or mats == null:
		return false
	smoke_charges -= 1
	smoke_cooldown = SMOKE_COOLDOWN_DURATION
	var fwd := -global_transform.basis.z
	if model != null and is_instance_valid(model.turret):
		fwd = -model.turret.global_transform.basis.z
	TankVFX.spawn_smoke_screen(self, mats, global_position + Vector3(0.0, 1.5, 0.0), fwd.normalized())
	return true

func _reset_damage_systems():
	_clear_fire_vfx()
	fire_extinguisher_charges = 2
	crew_replace_timer = 0.0
	crew_replace_target = -1
	crew_replace_source = -1
	smoke_charges = 2
	smoke_cooldown = 0.0

func get_damage_status_text() -> String:
	var parts: Array[String] = []
	if is_on_fire:
		if fire_extinguish_timer > 0.0:
			parts.append("YANGIN SÖNDÜRÜLÜYOR %.1fs" % fire_extinguish_timer)
		else:
			parts.append("YANGIN! [6] Söndür (%d)" % fire_extinguisher_charges)
	else:
		parts.append("[6] FPE:%d" % fire_extinguisher_charges)
	if smoke_cooldown > 0.0:
		parts.append("[G] Duman:%.0fs (%d)" % [ceilf(smoke_cooldown), smoke_charges])
	else:
		parts.append("[G] Duman:%d" % smoke_charges)
	if crew_replace_target != -1 and crew_replace_timer > 0.0:
		var seat := "Silahçı" if crew_replace_target == 1 else "Sürücü"
		parts.append("%s değişimi: %.1fs" % [seat, crew_replace_timer])
	return "  |  ".join(parts)

func _on_tank_destroyed(_ammo_rack: bool):
	pass
