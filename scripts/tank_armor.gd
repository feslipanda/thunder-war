extends RefCounted

const VehicleSpecs = preload("res://scripts/vehicle_specs.gd")

# Mürettebat yerel konumları (maksimum 5 kişiye kadar: 0:Sürücü, 1:Silahçı, 2:Yükleyici, 3:Komutan, 4:Telsizci)
const CREW_NAMES = ["Sürücü", "Silahçı", "Yükleyici", "Komutan", "Telsizci"]
const CREW_POSITIONS = [
	Vector3(-0.45, 1.05, -2.45), # 0: Sürücü (ön sol)
	Vector3(-0.82, 2.30, -0.4),  # 1: Silahçı (turret sol)
	Vector3(0.82, 2.30, -0.3),   # 2: Yükleyici (turret sağ)
	Vector3(0.0, 2.58, 1.05),    # 3: Komutan (arka)
	Vector3(0.75, 1.05, -2.35),  # 4: Telsizci / MG (ön sağ - Ağır tankta)
]

const AMMO_RACK_POSITIONS = [
	Vector3(-1.45, 1.02, -0.4),
	Vector3(1.45, 1.02, -0.4),
]
const ENGINE_POS = Vector3(0.0, 1.05, 2.35)
const TRANS_POS = Vector3(0.0, 0.82, -2.85)

static func get_health_color(hp: float) -> Color:
	if hp >= 0.99:
		return Color(0.62, 0.68, 0.72) # Gri (sağlam)
	elif hp >= 0.55:
		return Color(0.95, 0.82, 0.16) # Sarı (hafif hasar)
	elif hp >= 0.20:
		return Color(0.92, 0.22, 0.16) # Normal kırmızı (ağır hasar)
	else:
		return Color(0.22, 0.04, 0.04) # Çok koyu kırmızı / siyah (yok edildi)

static func get_armor_thickness_mm(tank_node: Node3D, hit_pos: Vector3, hit_normal: Vector3) -> float:
	var tank_class: String = tank_node.get("tank_class") if "tank_class" in tank_node else "medium"
	var tank_stats: Dictionary = VehicleSpecs.TANKS.get(tank_class, VehicleSpecs.TANKS["medium"])
	var local_pos: Vector3 = tank_node.to_local(hit_pos) / tank_stats["model_scale"]
	var local_n = (tank_node.global_transform.basis.inverse() * hit_normal).normalized()

	var scale_mult = 1.0
	if tank_class == "light":
		scale_mult = 0.35
	elif tank_class == "heavy":
		scale_mult = 1.55

	# Palet / tekerlek bölgesi
	if abs(local_pos.x) > 1.75 and local_pos.y < 1.35:
		return 35.0 * clamp(scale_mult, 0.6, 1.3)
	# Namlu bölgesi
	if local_pos.z < -2.6 and local_pos.y > 1.7:
		return 38.0

	if local_pos.y > 1.80:
		if local_n.y > 0.65:
			return 28.0 * scale_mult
		elif local_n.z < -0.5:
			return 145.0 * scale_mult
		elif abs(local_n.x) > 0.5:
			return 85.0 * scale_mult
		else:
			return 60.0 * scale_mult
	else:
		if local_n.y > 0.7:
			return 26.0 * scale_mult
		elif local_n.z < -0.5:
			return 135.0 * scale_mult
		elif abs(local_n.x) > 0.5:
			return 65.0 * scale_mult
		else:
			return 42.0 * scale_mult

static func evaluate_hit(spec: Dictionary, tank_node: Node3D, hit_pos: Vector3, hit_normal: Vector3, ray_dir: Vector3, current_speed := -1.0) -> Dictionary:
	var base_mm = get_armor_thickness_mm(tank_node, hit_pos, hit_normal)
	var cos_theta = clamp(abs(ray_dir.normalized().dot(hit_normal)), 0.05, 1.0)
	var effective_mm = base_mm / cos_theta

	var speed_ratio = 1.0
	if current_speed > 0.0 and spec.muzzle_speed > 0.0:
		speed_ratio = clamp(current_speed / spec.muzzle_speed, 0.25, 1.0)
	var pen_mm = spec.penetration * speed_ratio

	var can_ric = spec.get("can_ricochet", false)
	if can_ric and cos_theta < 0.28:
		return {"status": 0, "ricochet": true, "effective_mm": effective_mm, "pen_mm": pen_mm}

	if can_ric and cos_theta < 0.44:
		var ratio = pen_mm / effective_mm
		return {
			"status": 2 if ratio >= 0.95 else 0,
			"ricochet": ratio < 0.95,
			"effective_mm": effective_mm,
			"pen_mm": pen_mm,
		}

	var ratio = pen_mm / effective_mm
	var status = 1 if ratio >= 1.12 else (2 if ratio >= 0.85 else 0)
	return {"status": status, "ricochet": false, "effective_mm": effective_mm, "pen_mm": pen_mm}

static func apply_internal_spall(tank_node: Node3D, crew_hp: Array, modules: Dictionary, hit_pos: Vector3, ray_dir: Vector3, spec: Dictionary) -> Dictionary:
	var tank_class: String = tank_node.get("tank_class") if "tank_class" in tank_node else "medium"
	var tank_stats: Dictionary = VehicleSpecs.TANKS.get(tank_class, VehicleSpecs.TANKS["medium"])
	var local_hit: Vector3 = tank_node.to_local(hit_pos) / tank_stats["model_scale"]
	var local_dir = (tank_node.global_transform.basis.inverse() * ray_dir).normalized()
	var exp_kg: float = spec.get("explosive_kg", 0.0)
	var burst_center = local_hit + local_dir * 1.4

	var knocked: Array[int] = []
	var damaged_mods: Array[String] = []

	# Dış modül hasarları (Paletler ve Namlu)
	if abs(local_hit.x) > 1.75 and local_hit.y < 1.35:
		if local_hit.x < 0 and modules.get("left_track", 1.0) > 0.19:
			modules["left_track"] = max(0.0, modules["left_track"] - 0.85)
			damaged_mods.append("Sol Palet")
		elif local_hit.x > 0 and modules.get("right_track", 1.0) > 0.19:
			modules["right_track"] = max(0.0, modules["right_track"] - 0.85)
			damaged_mods.append("Sağ Palet")

	if local_hit.z < -2.4 and local_hit.y > 1.7 and abs(local_hit.x) < 0.8:
		if modules.get("barrel", 1.0) > 0.19:
			modules["barrel"] = max(0.0, modules["barrel"] - 0.9)
			damaged_mods.append("Namlu")

	# Taret halkası
	if local_hit.y > 1.45 and local_hit.y < 2.25 and abs(local_hit.z + 0.2) < 1.8:
		var ring_dmg = 0.85 if abs(local_hit.y - 1.85) < 0.35 else (0.42 if exp_kg > 0.4 else 0.0)
		if ring_dmg > 0.0 and modules.get("turret_ring", 1.0) > 0.19:
			modules["turret_ring"] = max(0.0, modules["turret_ring"] - ring_dmg)
			damaged_mods.append("Taret Halkası")

	# Motor & Şanzıman
	var to_eng = ENGINE_POS - local_hit
	var along_e = to_eng.dot(local_dir)
	var perp_e = (to_eng - local_dir * along_e).length()
	if (along_e > -0.3 and along_e < 3.8 and perp_e < 1.15) or (exp_kg > 0.2 and ENGINE_POS.distance_to(burst_center) < 1.5):
		if modules.get("engine", 1.0) > 0.19:
			modules["engine"] = max(0.0, modules["engine"] - (0.85 if perp_e < 0.6 else 0.4))
			damaged_mods.append("Motor")

	var to_tr = TRANS_POS - local_hit
	var along_t = to_tr.dot(local_dir)
	var perp_t = (to_tr - local_dir * along_t).length()
	if (along_t > -0.3 and along_t < 3.0 and perp_t < 1.0) or (exp_kg > 0.2 and TRANS_POS.distance_to(burst_center) < 1.3):
		if modules.get("transmission", 1.0) > 0.19:
			modules["transmission"] = max(0.0, modules["transmission"] - (0.85 if perp_t < 0.55 else 0.4))
			damaged_mods.append("Şanzıman")

	# Mürettebat hasarı (0.0..1.0 HP)
	for i in range(crew_hp.size()):
		if crew_hp[i] < 0.20:
			continue
		var cpos: Vector3 = CREW_POSITIONS[i]
		var to_crew = cpos - local_hit
		var along = to_crew.dot(local_dir)
		var perp_dist = (to_crew - local_dir * along).length()
		var hit_by_spall = along > -0.25 and along < 4.8 and perp_dist < (0.65 + along * 0.30)
		var hit_by_blast = exp_kg > 0.2 and cpos.distance_to(burst_center) < (1.45 + exp_kg * 0.24)

		if hit_by_spall or hit_by_blast:
			var dmg = 0.85 if (perp_dist < 0.42 or hit_by_blast) else 0.42
			crew_hp[i] = max(0.0, crew_hp[i] - dmg)
			if crew_hp[i] < 0.20:
				knocked.append(i)

	# Mühimmat rafları (Sol & Sağ ayrı)
	var hit_ammo := false
	for ai in range(AMMO_RACK_POSITIONS.size()):
		var apos: Vector3 = AMMO_RACK_POSITIONS[ai]
		var key = "ammo_left" if ai == 0 else "ammo_right"
		var to_a = apos - local_hit
		var along_a = to_a.dot(local_dir)
		var perp_a = (to_a - local_dir * along_a).length()
		var direct_spall = along_a > -0.2 and along_a < 3.8 and perp_a < (0.55 + along_a * 0.2)
		var blast_a = exp_kg > 0.2 and apos.distance_to(burst_center) < (1.15 + exp_kg * 0.16)
		if direct_spall or blast_a:
			modules[key] = max(0.0, modules.get(key, 1.0) - (0.9 if direct_spall else 0.45))
			if modules[key] < 0.20:
				hit_ammo = true
				damaged_mods.append("Mühimmat")

	return {"knocked": knocked, "hit_ammo": hit_ammo, "damaged_mods": damaged_mods}
