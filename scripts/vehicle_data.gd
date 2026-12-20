class_name VehicleData
extends RefCounted

const TANK_LIST := [
	{
		"id": "light",
		"name": "Hafif Tank (M24)",
		"max_speed": "56 km/h",
		"forward_speed_str": "56 km/h",
		"reverse_speed_str": "24 km/h",
		"reload_str": "4.2 sn",
		"optics": "3.0x - 6.0x",
		"forward_speed": 56.0 / 3.6,
		"reverse_speed": 24.0 / 3.6,
		"engine_accel": 4.6,
		"brake_decel": 8.5,
		"coast_drag": 2.8,
		"turn_speed": 1.05,
		"turn_accel": 4.2,
		"turret_turn_speed": 0.65,
		"reload_time": 4.2,
		"crew_count": 3,
		"sp_cost": 100,
		"short_name": "M24",
		"ai_patrol_speed": 10.5,
		"ai_turn_speed": 1.05,
		"ai_turret_speed": 0.65,
		"ai_reload_time": 5.5,
	},
	{
		"id": "medium",
		"name": "Orta Tank (Panther)",
		"max_speed": "40 km/h",
		"forward_speed_str": "40 km/h",
		"reverse_speed_str": "18 km/h",
		"reload_str": "6.2 sn",
		"optics": "4.0x - 8.0x",
		"forward_speed": 40.0 / 3.6,
		"reverse_speed": 18.0 / 3.6,
		"engine_accel": 3.1,
		"brake_decel": 6.5,
		"coast_drag": 3.2,
		"turn_speed": 0.72,
		"turn_accel": 3.0,
		"turret_turn_speed": 0.42,
		"reload_time": 6.2,
		"crew_count": 4,
		"sp_cost": 120,
		"short_name": "Panther",
		"ai_patrol_speed": 6.5,
		"ai_turn_speed": 0.72,
		"ai_turret_speed": 0.42,
		"ai_reload_time": 7.4,
	},
	{
		"id": "heavy",
		"name": "Ağır Tank (Tiger II)",
		"max_speed": "28 km/h",
		"forward_speed_str": "28 km/h",
		"reverse_speed_str": "12 km/h",
		"reload_str": "8.6 sn",
		"optics": "5.0x - 10.0x",
		"forward_speed": 28.0 / 3.6,
		"reverse_speed": 12.0 / 3.6,
		"engine_accel": 2.0,
		"brake_decel": 4.8,
		"coast_drag": 3.6,
		"turn_speed": 0.45,
		"turn_accel": 2.0,
		"turret_turn_speed": 0.28,
		"reload_time": 8.6,
		"crew_count": 5,
		"sp_cost": 150,
		"short_name": "Tiger II",
		"ai_patrol_speed": 4.5,
		"ai_turn_speed": 0.45,
		"ai_turret_speed": 0.28,
		"ai_reload_time": 9.8,
	},
]

const TANK_SPECS := {
	"light": TANK_LIST[0],
	"medium": TANK_LIST[1],
	"heavy": TANK_LIST[2],
}

const PLANE_LIST := [
	{
		"id": "fighter",
		"name": "Avcı Uçağı (F-86)",
		"max_speed": "980 km/h",
		"forward_speed_str": "980 km/h",
		"reverse_speed_str": "-",
		"reload_str": "0.10 sn (20mm)",
		"optics": "Reflektör Nişangah",
	},
]

const VEHICLES := {
	"tank": TANK_LIST,
	"plane": PLANE_LIST,
}

const ARMOR_SPECS := {
	"light": {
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
	"medium": {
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
	"heavy": {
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

const SHELL_SETS := {
	"light": [
		{
			"id": "APHE",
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
			"tracer_color": Color(0.75, 0.92, 1.0),
		},
		{
			"id": "AP",
			"full_name": "M72 (AP)",
			"muzzle_speed": 619.0,
			"gravity": 9.81,
			"drag": 0.036,
			"penetration": 89.0,
			"pen_table": [[10.0, 91.0], [100.0, 89.0], [500.0, 78.0], [1000.0, 67.0], [1500.0, 57.0], [2000.0, 49.0]],
			"explosive_kg": 0.0,
			"blast_radius": 0.0,
			"blast_scale": 0.45,
			"can_ricochet": true,
			"tracer_color": Color(1.0, 0.85, 0.35),
		},
		{
			"id": "HE",
			"full_name": "M48 (HE)",
			"muzzle_speed": 580.0,
			"gravity": 10.5,
			"drag": 0.048,
			"penetration": 18.0,
			"explosive_kg": 0.7,
			"blast_radius": 6.5,
			"blast_scale": 1.0,
			"can_ricochet": false,
			"tracer_color": Color(1.0, 0.45, 0.15),
		},
	],
	"medium": [
		{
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
			"tracer_color": Color(1.0, 0.85, 0.35),
		},
		{
			"id": "AP",
			"full_name": "PzGr 40/42 (APCR)",
			"muzzle_speed": 1120.0,
			"gravity": 9.81,
			"drag": 0.032,
			"penetration": 224.0,
			"pen_table": [[10.0, 228.0], [100.0, 224.0], [500.0, 204.0], [1000.0, 182.0], [1500.0, 162.0], [2000.0, 145.0]],
			"explosive_kg": 0.0,
			"blast_radius": 0.0,
			"blast_scale": 0.45,
			"can_ricochet": true,
			"tracer_color": Color(0.75, 0.92, 1.0),
		},
		{
			"id": "HE",
			"full_name": "Sprgr. 42 (HE)",
			"muzzle_speed": 700.0,
			"gravity": 10.5,
			"drag": 0.045,
			"penetration": 22.0,
			"explosive_kg": 0.9,
			"blast_radius": 8.0,
			"blast_scale": 1.25,
			"can_ricochet": false,
			"tracer_color": Color(1.0, 0.45, 0.15),
		},
	],
	"heavy": [
		{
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
			"tracer_color": Color(1.0, 0.85, 0.35),
		},
		{
			"id": "AP",
			"full_name": "PzGr 40/43 (APCR)",
			"muzzle_speed": 1130.0,
			"gravity": 9.81,
			"drag": 0.030,
			"penetration": 273.0,
			"pen_table": [[10.0, 279.0], [100.0, 273.0], [500.0, 252.0], [1000.0, 227.0], [1500.0, 205.0], [2000.0, 185.0]],
			"explosive_kg": 0.0,
			"blast_radius": 0.0,
			"blast_scale": 0.50,
			"can_ricochet": true,
			"tracer_color": Color(0.75, 0.92, 1.0),
		},
		{
			"id": "HE",
			"full_name": "Sprgr. 43 (HE)",
			"muzzle_speed": 750.0,
			"gravity": 10.5,
			"drag": 0.042,
			"penetration": 32.0,
			"explosive_kg": 2.2,
			"blast_radius": 11.0,
			"blast_scale": 1.55,
			"can_ricochet": false,
			"tracer_color": Color(1.0, 0.45, 0.15),
		},
	],
}

const MG_SPEC := {
	"id": "MG",
	"muzzle_speed": 840.0,
	"gravity": 9.81,
	"drag": 0.04,
	"penetration": 12.0,
	"explosive_kg": 0.0,
	"blast_radius": 0.0,
	"blast_scale": 0.15,
	"can_ricochet": true,
	"tracer_color": Color(1.0, 0.85, 0.3),
}

static func get_tank_spec(tank_class: String) -> Dictionary:
	return TANK_SPECS.get(tank_class, TANK_SPECS["medium"])

# --- Araç açma / ilerleme sistemi temeli (sp_cost tabanlı) ---
static var unlocked_tanks: Array[String] = ["light", "medium"]

static func is_tank_unlocked(tank_class: String) -> bool:
	return unlocked_tanks.has(tank_class)

static func get_unlock_cost(tank_class: String) -> int:
	return int(get_tank_spec(tank_class).get("sp_cost", 120)) * 4

static func can_unlock_tank(tank_class: String, available_points: int) -> bool:
	return (not is_tank_unlocked(tank_class)) and available_points >= get_unlock_cost(tank_class)

static func unlock_tank(tank_class: String, available_points: int) -> int:
	if not can_unlock_tank(tank_class, available_points):
		return available_points
	unlocked_tanks.append(tank_class)
	return available_points - get_unlock_cost(tank_class)

static func make_crew_hp(tank_class: String) -> Array:
	var count: int = int(get_tank_spec(tank_class).get("crew_count", 4))
	var arr: Array = []
	for _i in range(count):
		arr.append(1.0)
	return arr

static func is_enemy_side(node: Node) -> bool:
	return is_instance_valid(node) and (node.is_in_group("enemy") or node.is_in_group("enemy_aircraft"))

static func is_ally_side(node: Node) -> bool:
	return is_instance_valid(node) and (node.is_in_group("player") or node.is_in_group("ally"))

static func same_side(a: Node, b: Node) -> bool:
	return (is_enemy_side(a) and is_enemy_side(b)) or (is_ally_side(a) and is_ally_side(b))
