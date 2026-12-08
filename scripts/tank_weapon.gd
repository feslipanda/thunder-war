extends RefCounted

const GameMaterials = preload("res://scripts/game_materials.gd")
const TankVFX = preload("res://scripts/tank_vfx.gd")
const TankCamera = preload("res://scripts/tank_camera.gd")
const TankShell = preload("res://scripts/tank_shell.gd")

const RELOAD_TIME = 2.0
const MG_FIRE_INTERVAL = 0.085

const SHELL_TYPES = [
	{
		"id": "AP",
		"full_name": "Armor Piercing",
		"muzzle_speed": 950.0,
		"gravity": 9.81,
		"drag": 0.025,
		"penetration": 210.0,
		"explosive_kg": 0.0,
		"blast_radius": 0.0,
		"blast_scale": 0.45,
		"can_ricochet": true,
		"tracer_color": Color(0.75, 0.92, 1.0),
	},
	{
		"id": "APHE",
		"full_name": "AP High Explosive",
		"muzzle_speed": 860.0,
		"gravity": 9.81,
		"drag": 0.032,
		"penetration": 165.0,
		"explosive_kg": 1.8,
		"blast_radius": 5.0,
		"blast_scale": 0.95,
		"can_ricochet": true,
		"tracer_color": Color(1.0, 0.85, 0.35),
	},
	{
		"id": "HE",
		"full_name": "High Explosive",
		"muzzle_speed": 720.0,
		"gravity": 10.5,
		"drag": 0.045,
		"penetration": 42.0,
		"explosive_kg": 8.5,
		"blast_radius": 12.0,
		"blast_scale": 1.55,
		"can_ricochet": false,
		"tracer_color": Color(1.0, 0.45, 0.15),
	},
]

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

var current_shell_idx := 0
var reload_timer := 0.0
var reload_time := RELOAD_TIME
var mg_timer := 0.0
var barrel_recoil := 0.0

func select_shell(idx: int):
	if idx >= 0 and idx < SHELL_TYPES.size() and idx != current_shell_idx:
		current_shell_idx = idx
		reload_timer = max(reload_timer, 0.7)

func get_current_spec() -> Dictionary:
	return SHELL_TYPES[current_shell_idx]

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
