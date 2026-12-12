extends CharacterBody3D

const GameMaterials = preload("res://scripts/game_materials.gd")
const TankShell = preload("res://scripts/tank_shell.gd")
const VehicleSpecs = preload("res://scripts/vehicle_specs.gd")

const MIN_SPEED := 0.0
const TAKEOFF_SPEED := 38.0
const GRAVITY := 18.0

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
	"tracer_color": Color(1.0, 0.85, 0.3),
}

var mats: GameMaterials
var cam: Camera3D
var muzzle: Node3D

var throttle := 0.0
var current_speed := 0.0
var pitch_input := 0.0
var yaw_input := 0.0
var fire_timer := 0.0
var max_speed := 165.0
var gun_reload_time := 0.09

func _ready():
	max_speed = VehicleSpecs.PLANE["max_speed_mps"]
	gun_reload_time = VehicleSpecs.PLANE["gun_reload_time"]
	add_to_group("player")
	add_to_group("tank")
	mats = GameMaterials.new()
	_build_plane()

	cam = Camera3D.new()
	cam.fov = 65.0
	cam.far = 2400.0
	cam.position = Vector3(0.0, 3.2, 13.5)
	add_child(cam)
	cam.current = true

	var hud = get_node_or_null("../HUD")
	if hud != null:
		hud.visible = false

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_plane():
	var col = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(10.0, 1.8, 9.0)
	col.shape = box
	col.position = Vector3(0, 1.1, 0)
	add_child(col)

	var body_mat = GameMaterials.make_mat(Color(0.58, 0.62, 0.66), 0.32, 0.78)
	var canopy_mat = GameMaterials.make_mat(Color(0.12, 0.22, 0.30), 0.1, 0.85)

	var fuselage = GameMaterials.make_cyl(0.65, 8.5, body_mat, 14)
	fuselage.rotation.x = deg_to_rad(90)
	fuselage.position = Vector3(0, 1.35, 0)
	add_child(fuselage)

	var nose = GameMaterials.make_cone(0.65, 2.2, body_mat, 14)
	nose.rotation.x = deg_to_rad(-90)
	nose.position = Vector3(0, 1.35, -5.35)
	add_child(nose)

	var canopy = GameMaterials.make_capsule(0.45, 2.4, canopy_mat, 10, 6)
	canopy.rotation.x = deg_to_rad(90)
	canopy.position = Vector3(0, 1.95, -1.6)
	add_child(canopy)

	var wing = GameMaterials.make_box(Vector3(10.5, 0.16, 2.1), body_mat)
	wing.position = Vector3(0, 1.25, -0.3)
	add_child(wing)

	var h_stab = GameMaterials.make_box(Vector3(3.8, 0.12, 1.1), body_mat)
	h_stab.position = Vector3(0, 1.45, 3.6)
	add_child(h_stab)

	var v_stab = GameMaterials.make_box(Vector3(0.14, 2.1, 1.4), body_mat)
	v_stab.position = Vector3(0, 2.4, 3.5)
	add_child(v_stab)

	muzzle = Node3D.new()
	muzzle.position = Vector3(0, 1.25, -6.6)
	add_child(muzzle)

func _input(event):
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw_input = clamp(yaw_input - event.relative.x * 0.0022, -1.0, 1.0)
		pitch_input = clamp(pitch_input - event.relative.y * 0.0022, -1.0, 1.0)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _physics_process(delta):
	var thr_in = int(Input.is_physical_key_pressed(KEY_W)) - int(Input.is_physical_key_pressed(KEY_S))
	throttle = clamp(throttle + thr_in * 0.45 * delta, 0.0, 1.0)
	var target_speed = lerp(MIN_SPEED, max_speed, throttle)
	current_speed = move_toward(current_speed, target_speed, 28.0 * delta)

	var roll_in = int(Input.is_physical_key_pressed(KEY_A)) - int(Input.is_physical_key_pressed(KEY_D))
	if current_speed > 12.0:
		rotate_object_local(Vector3.RIGHT, pitch_input * 1.35 * delta)
		rotate_object_local(Vector3.UP, yaw_input * 1.1 * delta)
		rotate_object_local(Vector3.FORWARD, float(roll_in) * 2.2 * delta)

	pitch_input = move_toward(pitch_input, 0.0, 2.5 * delta)
	yaw_input = move_toward(yaw_input, 0.0, 2.5 * delta)

	var fwd = -global_transform.basis.z
	velocity = fwd * current_speed
	if current_speed < TAKEOFF_SPEED and not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()

	if fire_timer > 0.0:
		fire_timer -= delta
	if Input.is_physical_key_pressed(KEY_SPACE) or (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		if fire_timer <= 0.0:
			fire_timer = gun_reload_time
			var sh = Node3D.new()
			sh.set_script(TankShell)
			sh.position = muzzle.global_position
			get_tree().current_scene.add_child(sh)
			sh.setup(self, mats, null, get_node_or_null("../World"), CANNON_SPEC, fwd, false, true)
