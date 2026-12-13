extends RefCounted

# Eski prosedürel tank yerel koordinatları (ölçek 1.3 = medium)
const CREW_NAMES = ["Sürücü", "Silahçı", "Yükleyici", "Komutan", "Telsizci"]
const CREW_POSITIONS = [
	Vector3(-0.45, 1.05, -2.45), # 0: Sürücü (ön sol)
	Vector3(-0.82, 2.30, -0.4),  # 1: Silahçı (taret sol)
	Vector3(0.82, 2.30, -0.3),   # 2: Yükleyici (taret sağ)
	Vector3(0.0, 2.58, 1.05),    # 3: Komutan (taret arka)
	Vector3(0.75, 1.05, -2.35),  # 4: Telsizci / MG (ön sağ - Ağır tankta)
]

const AMMO_RACK_POSITIONS = [
	Vector3(-1.45, 1.02, -0.4),
	Vector3(1.45, 1.02, -0.4),
]
const ENGINE_POS = Vector3(0.0, 1.05, 2.35)
const TRANS_POS = Vector3(0.0, 0.82, -2.85)

# Gerçekçi zırh kalınlığı tabloları (mm) ve ön eğim açıları (derece)
const ARMOR_SPECS = {
	"light": { # M24 Chaffee
		"hull_upper_front": 25.0,
		"hull_upper_slope_deg": 60.0,
		"hull_lower_front": 25.0,
		"hull_lower_slope_deg": 45.0,
		"hull_side": 25.0,
		"hull_rear": 19.0,
		"hull_roof": 13.0,
		"hull_belly": 13.0,
		"turret_front": 38.0,
		"turret_side": 25.0,
		"turret_rear": 25.0,
		"turret_roof": 13.0,
		"track": 22.0,
	},
	"medium": { # Panther Ausf. A
		"hull_upper_front": 80.0,
		"hull_upper_slope_deg": 55.0,
		"hull_lower_front": 60.0,
		"hull_lower_slope_deg": 55.0,
		"hull_side": 40.0,
		"hull_rear": 40.0,
		"hull_roof": 16.0,
		"hull_belly": 16.0,
		"turret_front": 100.0,
		"turret_side": 45.0,
		"turret_rear": 45.0,
		"turret_roof": 16.0,
		"track": 30.0,
	},
	"heavy": { # Tiger II (Ausf. B)
		"hull_upper_front": 150.0,
		"hull_upper_slope_deg": 50.0,
		"hull_lower_front": 100.0,
		"hull_lower_slope_deg": 50.0,
		"hull_side": 80.0,
		"hull_rear": 80.0,
		"hull_roof": 40.0,
		"hull_belly": 25.0,
		"turret_front": 185.0,
		"turret_side": 80.0,
		"turret_rear": 80.0,
		"turret_roof": 40.0,
		"track": 40.0,
	},
}

static func _get_geometry_scale(tank_node: Node3D) -> float:
	var tank_class: String = tank_node.get("tank_class") if "tank_class" in tank_node else "medium"
	var class_scale = 1.3
	if tank_class == "light":
		class_scale = 0.98
	elif tank_class == "heavy":
		class_scale = 1.52
	return class_scale / 1.3

static func get_health_color(hp: float) -> Color:
	if hp >= 0.99:
		return Color(0.62, 0.68, 0.72) # Gri (sağlam)
	elif hp >= 0.55:
		return Color(0.95, 0.82, 0.16) # Sarı (hafif hasar)
	elif hp >= 0.20:
		return Color(0.92, 0.22, 0.16) # Normal kırmızı (ağır hasar)
	else:
		return Color(0.22, 0.04, 0.04) # Çok koyu kırmızı / siyah (yok edildi)

static func _get_turret_node(tank_node: Node3D) -> Node3D:
	if "model" in tank_node and tank_node.model != null and "turret" in tank_node.model and is_instance_valid(tank_node.model.turret):
		return tank_node.model.turret
	return null

static func _get_crew_local_pos(idx: int, turret_node: Node3D) -> Vector3:
	var base_pos: Vector3 = CREW_POSITIONS[idx]
	if idx >= 1 and idx <= 3 and turret_node != null:
		var pivot := Vector3(0.0, 0.0, -0.195)
		var rel := base_pos - pivot
		return pivot + rel.rotated(Vector3.UP, turret_node.rotation.y)
	return base_pos

static func get_penetration_at_distance(spec: Dictionary, distance_m: float, current_speed := -1.0) -> float:
	if spec.has("pen_table"):
		var table: Array = spec["pen_table"]
		if not table.is_empty():
			var d := maxf(0.0, distance_m)
			if d <= float(table[0][0]):
				return float(table[0][1])
			for i in range(1, table.size()):
				var d0 := float(table[i - 1][0])
				var p0 := float(table[i - 1][1])
				var d1 := float(table[i][0])
				var p1 := float(table[i][1])
				if d <= d1:
					var t := (d - d0) / maxf(d1 - d0, 0.001)
					return lerpf(p0, p1, t)
			return float(table[table.size() - 1][1])
	var speed_ratio := 1.0
	if current_speed > 0.0 and spec.get("muzzle_speed", 0.0) > 0.0:
		speed_ratio = clampf(current_speed / float(spec.muzzle_speed), 0.25, 1.0)
	return float(spec.get("penetration", 0.0)) * speed_ratio

static func _get_armor_info(tank_node: Node3D, hit_pos: Vector3, hit_normal: Vector3) -> Dictionary:
	var tank_class: String = tank_node.get("tank_class") if "tank_class" in tank_node else "medium"
	var cfg: Dictionary = ARMOR_SPECS.get(tank_class, ARMOR_SPECS["medium"])
	var local_pos = tank_node.to_local(hit_pos) / _get_geometry_scale(tank_node)
	var local_n = (tank_node.global_transform.basis.inverse() * hit_normal).normalized()

	# Palet / tekerlek bölgesi
	if abs(local_pos.x) > 1.75 and local_pos.y < 1.35:
		return {"mm": float(cfg["track"]), "min_slope_deg": 0.0}

	# Taret bölgesi
	if local_pos.y > 1.80:
		var turret_node = _get_turret_node(tank_node)
		var t_n = (turret_node.global_transform.basis.inverse() * hit_normal).normalized() if turret_node != null else local_n
		var t_pos = turret_node.to_local(hit_pos) * 1.3 if turret_node != null else local_pos
		if t_pos.z < -2.4:
			return {"mm": 38.0, "min_slope_deg": 0.0}
		if t_n.y > 0.65:
			return {"mm": float(cfg["turret_roof"]), "min_slope_deg": 0.0}
		elif t_n.z < -0.5:
			return {"mm": float(cfg["turret_front"]), "min_slope_deg": 0.0}
		elif abs(t_n.x) > 0.5:
			return {"mm": float(cfg["turret_side"]), "min_slope_deg": 25.0 if tank_class == "medium" else 0.0}
		else:
			return {"mm": float(cfg["turret_rear"]), "min_slope_deg": 0.0}
	else:
		if local_n.y > 0.7:
			return {"mm": float(cfg["hull_roof"]), "min_slope_deg": 0.0}
		elif local_n.y < -0.7:
			return {"mm": float(cfg["hull_belly"]), "min_slope_deg": 0.0}
		elif local_n.z < -0.5:
			if local_pos.y < 0.85:
				return {"mm": float(cfg["hull_lower_front"]), "min_slope_deg": float(cfg["hull_lower_slope_deg"])}
			return {"mm": float(cfg["hull_upper_front"]), "min_slope_deg": float(cfg["hull_upper_slope_deg"])}
		elif abs(local_n.x) > 0.5:
			return {"mm": float(cfg["hull_side"]), "min_slope_deg": 0.0}
		else:
			return {"mm": float(cfg["hull_rear"]), "min_slope_deg": 0.0}

static func get_armor_thickness_mm(tank_node: Node3D, hit_pos: Vector3, hit_normal: Vector3) -> float:
	return float(_get_armor_info(tank_node, hit_pos, hit_normal)["mm"])

static func evaluate_hit(spec: Dictionary, tank_node: Node3D, hit_pos: Vector3, hit_normal: Vector3, ray_dir: Vector3, current_speed := -1.0, distance_m := -1.0) -> Dictionary:
	var info := _get_armor_info(tank_node, hit_pos, hit_normal)
	var base_mm := float(info["mm"])
	var min_slope_deg := float(info["min_slope_deg"])

	var cos_theta := clampf(abs(ray_dir.normalized().dot(hit_normal)), 0.05, 1.0)
	if min_slope_deg > 0.0:
		# Box collider eğimi yansıtmadığı için tarihsel ön/taret eğimini efektif kalınlığa uygula
		cos_theta = minf(cos_theta, cos(deg_to_rad(min_slope_deg)))
	var effective_mm := base_mm / cos_theta

	var pen_mm := get_penetration_at_distance(spec, distance_m, current_speed)

	var can_ric: bool = spec.get("can_ricochet", false)
	var hit_cos := clampf(abs(ray_dir.normalized().dot(hit_normal)), 0.05, 1.0)
	if can_ric and hit_cos < 0.28:
		return {"status": 0, "ricochet": true, "effective_mm": effective_mm, "pen_mm": pen_mm}

	if can_ric and hit_cos < 0.44:
		var ratio_r := pen_mm / maxf(effective_mm, 1.0)
		return {
			"status": 2 if ratio_r >= 1.0 else 0,
			"ricochet": ratio_r < 1.0,
			"effective_mm": effective_mm,
			"pen_mm": pen_mm,
		}

	var ratio := pen_mm / maxf(effective_mm, 1.0)
	# Yeşil: rahat deler (>= 1.12x), Sarı: sınırda (0.95x..1.12x), Kırmızı: delemez (< 0.95x)
	var status := 1 if ratio >= 1.12 else (2 if ratio >= 0.95 else 0)
	return {"status": status, "ricochet": false, "effective_mm": effective_mm, "pen_mm": pen_mm}

static func apply_internal_spall(tank_node: Node3D, crew_hp: Array, modules: Dictionary, hit_pos: Vector3, ray_dir: Vector3, spec: Dictionary) -> Dictionary:
	var local_hit = tank_node.to_local(hit_pos) / _get_geometry_scale(tank_node)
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

	var turret_node = _get_turret_node(tank_node)
	var t_hit = turret_node.to_local(hit_pos) * 1.3 if turret_node != null else local_hit
	if t_hit.z < -2.2 and local_hit.y > 1.7 and abs(t_hit.x) < 0.8:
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
		var cpos: Vector3 = _get_crew_local_pos(i, turret_node)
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
