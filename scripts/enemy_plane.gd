extends CharacterBody3D

const GameMaterials = preload("res://scripts/game_materials.gd")
const TankShell = preload("res://scripts/tank_shell.gd")
const TankVFX = preload("res://scripts/tank_vfx.gd")
const AircraftModel = preload("res://scripts/aircraft_model.gd")

const CANNON_SPEC := {
	"id": "20MM",
	"muzzle_speed": 980.0,
	"gravity": 9.81,
	"drag": 0.02,
	"penetration": 28.0,
	"explosive_kg": 0.1,
	"blast_radius": 1.2,
	"blast_scale": 0.35,
	"can_ricochet": true,
	"tracer_color": Color(1.0, 0.72, 0.25),
}

var mats: GameMaterials
var model: AircraftModel
var world: Node
var muzzle: Node3D
var orbit_phase := 0.0
var orbit_radius := 155.0
var orbit_height := 145.0
var health := 100.0
var fire_timer := 0.0
var is_dead := false
var flight_speed := 118.0
var strafe_pullup := false
var last_attacker: Node = null
var last_weapon_name := "20MM"
var damagers: Array = []

func _ready():
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	add_to_group("damageable")
	add_to_group("aircraft")
	add_to_group("enemy_aircraft")

func setup(p_mats: GameMaterials, p_world: Node, p_orbit_phase: float, p_orbit_radius: float, p_orbit_height: float):
	mats = p_mats
	world = p_world
	orbit_phase = p_orbit_phase
	orbit_radius = p_orbit_radius
	orbit_height = p_orbit_height
	model = AircraftModel.new()
	model.build(self, mats, true)
	var collider = CollisionShape3D.new()
	var shape = BoxShape3D.new()
	shape.size = Vector3(11.4, 1.75, 11.5)
	collider.shape = shape
	collider.position = Vector3(0.0, 1.6, 0.45)
	add_child(collider)
	muzzle = Node3D.new()
	muzzle.position = Vector3(0.0, 1.4, -6.9)
	add_child(muzzle)
	velocity = -global_transform.basis.z * flight_speed

func _physics_process(delta: float):
	if is_dead or model == null:
		return
	var player = get_tree().get_first_node_in_group("player")
	var target: Node3D = null
	var target_is_air := false
	if player is Node3D and not player.get("is_dead"):
		var dist_to_player = global_position.distance_to(player.global_position)
		if player.is_in_group("aircraft"):
			var player_velocity: Vector3 = player.get("velocity") if "velocity" in player else Vector3.ZERO
			if player.global_position.y > 18.0 and player_velocity.length() > 28.0 and dist_to_player < 1100.0:
				target = player
				target_is_air = true
		elif dist_to_player < 520.0:
			target = player

	var aim_point: Vector3
	var desired_speed = 118.0
	if target != null and target_is_air:
		var distance = global_position.distance_to(target.global_position)
		var target_velocity: Vector3 = target.get("velocity") if "velocity" in target else Vector3.ZERO
		aim_point = target.global_position + Vector3.UP * 0.6 + target_velocity * clamp(distance / CANNON_SPEC.muzzle_speed, 0.0, 1.5)
		desired_speed = 165.0
	elif target != null and not strafe_pullup:
		# Yer hedefine dalış (strafing run)
		var dist_xz = Vector2(global_position.x - target.global_position.x, global_position.z - target.global_position.z).length()
		if global_position.y < target.global_position.y + 42.0 or dist_xz < 55.0:
			strafe_pullup = true
		aim_point = target.global_position + Vector3.UP * 1.5
		desired_speed = 148.0
	else:
		if strafe_pullup and global_position.y > orbit_height - 15.0:
			strafe_pullup = false
		orbit_phase += delta * flight_speed / orbit_radius
		aim_point = Vector3(cos(orbit_phase) * orbit_radius, orbit_height + sin(orbit_phase * 0.5) * 12.0, sin(orbit_phase) * orbit_radius)

	# Arazi çarpışma önleme (Terrain avoidance)
	if world != null and world.has_method("get_terrain_height"):
		var min_y: float = world.get_terrain_height(global_position.x, global_position.z) + 28.0
		if aim_point.y < min_y:
			aim_point.y = min_y + 18.0

	var direction = (aim_point - global_position).normalized()
	if direction.length_squared() < 0.001:
		direction = -global_transform.basis.z
	var forward_now = -global_transform.basis.z
	var turn_sign = sign(forward_now.cross(direction).y)
	var bank = clamp(forward_now.angle_to(direction) * turn_sign * 1.2, -0.55, 0.55)
	var ref_up := Vector3.RIGHT if absf(direction.dot(Vector3.UP)) > 0.98 else Vector3.UP
	var target_up = ref_up.rotated(direction, -bank)
	var target_basis = Basis.looking_at(direction, target_up)
	global_transform.basis = global_transform.basis.slerp(target_basis, clamp(delta * 0.72, 0.0, 1.0)).orthonormalized()
	var forward = -global_transform.basis.z
	flight_speed = move_toward(flight_speed, desired_speed, delta * 8.0)
	velocity = velocity.move_toward(forward * flight_speed, delta * 16.0)
	model.update_controls(0.0, 0.0, 0.0, 0.0, 0.0, flight_speed, delta)
	var pre_slide_velocity := velocity
	move_and_slide()
	if get_slide_collision_count() > 0:
		var max_impact := 0.0
		for i in range(get_slide_collision_count()):
			var normal_speed := absf(pre_slide_velocity.dot(get_slide_collision(i).get_normal()))
			max_impact = maxf(max_impact, normal_speed)
		if max_impact > 18.0:
			_apply_damage({"penetration": 0.0, "explosive_kg": (max_impact - 15.0) * 0.5, "muzzle_speed": 1.0}, 1.0)
			if is_dead:
				return

	if fire_timer > 0.0:
		fire_timer -= delta
	if target != null and global_position.distance_to(target.global_position) < 780.0:
		var to_target = (aim_point - muzzle.global_position).normalized()
		if forward.dot(to_target) > 0.985 and fire_timer <= 0.0:
			fire_timer = 0.13
			var shell = Node3D.new()
			shell.set_script(TankShell)
			get_tree().current_scene.add_child(shell)
			shell.global_position = muzzle.global_position
			shell.setup(self, mats, null, world, CANNON_SPEC, forward, true)

func receive_mg_hit(_hit_pos: Vector3, _hit_normal: Vector3, _ray_dir: Vector3, spec: Dictionary, speed: float, attacker: Node = null) -> bool:
	_apply_damage(spec, speed, attacker)
	return true

func receive_projectile_hit(_hit_pos: Vector3, spec: Dictionary, speed: float, attacker: Node = null):
	_apply_damage(spec, speed, attacker)

func receive_he_splash(hit_pos: Vector3, spec: Dictionary, attacker: Node = null):
	var blast_radius: float = spec.get("blast_radius", 0.0)
	var distance = global_position.distance_to(hit_pos)
	if blast_radius > 0.0 and distance < blast_radius and spec.get("explosive_kg", 0.0) > 0.0:
		_apply_damage(spec, spec.get("muzzle_speed", 0.0) * (1.0 - distance / blast_radius), attacker)

func _apply_damage(spec: Dictionary, speed: float, attacker: Node = null):
	if is_dead:
		return
	if is_instance_valid(attacker):
		last_attacker = attacker
		if not damagers.has(attacker):
			damagers.append(attacker)
	last_weapon_name = str(spec.get("id", "20MM"))
	var damage = max(8.0, spec.get("penetration", 0.0) * clamp(speed / max(spec.get("muzzle_speed", 1.0), 1.0), 0.25, 1.0) * 0.48 + spec.get("explosive_kg", 0.0) * 8.0)
	health = max(0.0, health - damage)
	if health <= 0.0:
		is_dead = true
		remove_from_group("damageable")
		remove_from_group("aircraft")
		remove_from_group("enemy_aircraft")
		if world != null and "battle_manager" in world and world.battle_manager != null:
			world.battle_manager.record_kill(last_attacker, self, last_weapon_name, false, damagers)
		TankVFX.spawn_explosion(self, mats, global_position + Vector3.UP, 1.8)
		queue_free()
