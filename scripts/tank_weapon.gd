extends RefCounted

const GameMaterials = preload("res://scripts/game_materials.gd")
const TankVFX = preload("res://scripts/tank_vfx.gd")
const TankCamera = preload("res://scripts/tank_camera.gd")
const TankShell = preload("res://scripts/tank_shell.gd")

const RELOAD_TIME = 2.0
const MG_FIRE_INTERVAL = 0.085

const SHELL_SETS = {
	"light": [ # M24 Chaffee
		{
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
			"tracer_color": Color(0.75, 0.92, 1.0),
		},
		{
			"id": "APHE",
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
	"medium": [ # Panther Ausf. A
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
	"heavy": [ # Tiger II (Ausf. B)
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
const SHELL_TYPES = SHELL_SETS["medium"]

const MG_SPEC = {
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

var current_shells: Array = SHELL_SETS["medium"]
var current_shell_idx := 0
var reload_timer := 0.0
var reload_time := RELOAD_TIME
var mg_timer := 0.0
var barrel_recoil := 0.0

func set_tank_class(tank_class: String):
	current_shells = SHELL_SETS.get(tank_class, SHELL_SETS["medium"])
	current_shell_idx = 0

func select_shell(idx: int):
	if idx >= 0 and idx < current_shells.size() and idx != current_shell_idx:
		current_shell_idx = idx
		reload_timer = max(reload_timer, 0.7)

func get_current_spec() -> Dictionary:
	return current_shells[current_shell_idx]

func update(delta: float, barrel_group: Node3D, reload_mult := 1.0):
	if reload_timer > 0.0:
		reload_timer = max(0.0, reload_timer - delta * reload_mult)
	if mg_timer > 0.0:
		mg_timer = max(0.0, mg_timer - delta)
	barrel_recoil = move_toward(barrel_recoil, 0.0, 2.2 * delta)
	barrel_group.position.z = barrel_recoil

func fire(tank: CharacterBody3D, muzzle: Node3D, mats: GameMaterials, cam: TankCamera, world: Node) -> bool:
	if reload_timer > 0.0:
		return false
	reload_timer = reload_time
	barrel_recoil = 0.65
	if cam != null:
		cam.add_shake(0.24)

	var dir = -muzzle.global_transform.basis.z
	TankVFX.spawn_muzzle_flash(tank, mats, muzzle.global_position, dir)

	var shell = Node3D.new()
	shell.set_script(TankShell)
	shell.position = muzzle.global_position
	tank.get_tree().current_scene.add_child(shell)
	shell.setup(tank, mats, cam, world, get_current_spec(), dir, false)
	return true

func fire_mg(tank: CharacterBody3D, mg_muzzle: Node3D, mats: GameMaterials, world: Node):
	if mg_timer > 0.0:
		return
	mg_timer = MG_FIRE_INTERVAL
	var base_dir = -mg_muzzle.global_transform.basis.z
	var spread = Vector3(randf_range(-0.008, 0.008), randf_range(-0.008, 0.008), randf_range(-0.008, 0.008))
	var dir = (base_dir + spread).normalized()

	var bullet = Node3D.new()
	bullet.set_script(TankShell)
	bullet.position = mg_muzzle.global_position
	tank.get_tree().current_scene.add_child(bullet)
	bullet.setup(tank, mats, null, world, MG_SPEC, dir, true)
