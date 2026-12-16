extends RefCounted

const GameMaterials = preload("res://scripts/game_materials.gd")
const TankVFX = preload("res://scripts/tank_vfx.gd")
const TankCamera = preload("res://scripts/tank_camera.gd")
const TankShell = preload("res://scripts/tank_shell.gd")
const VehicleData = preload("res://scripts/vehicle_data.gd")

const RELOAD_TIME = 2.0
const MG_FIRE_INTERVAL = 0.085

const SHELL_SETS := VehicleData.SHELL_SETS
const SHELL_TYPES = SHELL_SETS["medium"]
const MG_SPEC := VehicleData.MG_SPEC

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

	var dir = (-muzzle.global_transform.basis.z).normalized()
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
