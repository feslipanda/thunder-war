extends CharacterBody3D

const GameMaterials = preload("res://scripts/game_materials.gd")
const TankShell = preload("res://scripts/tank_shell.gd")
const TankVFX = preload("res://scripts/tank_vfx.gd")
const AircraftModel = preload("res://scripts/aircraft_model.gd")
const AircraftBomb = preload("res://scripts/aircraft_bomb.gd")
const WorldBuilder = preload("res://scripts/world_builder.gd")

const GRAVITY := 9.81
const MAX_SPEED := 980.0 / 3.6
const MASS := 6200.0
const WING_AREA := 24.0
const MAX_THRUST := 38000.0
const STALL_ANGLE := 16.5 * PI / 180.0
# --- Aero model (lift curve, stall) ---
const CL0 := 0.20                 # lift coefficient at zero AoA
const CL_ALPHA := 4.6             # lift slope per radian
const CL_MAX := 1.36              # clean-wing max lift coefficient
const CL_FLAP := 0.45             # CL shift at full flaps
const FLAP_CLMAX_GAIN := 0.28     # CLmax increase at full flaps
# --- Control law ---
const Q_REF := 3445.0             # dynamic pressure of full control authority (0.5 * 1.225 * 75^2)
const N_MAX := 9.0                # G limiter for the pitch command
const ALPHA_GAIN := 4.5           # 1/s, AoA error -> pitch rate
# --- Ground handling ---
const VR := 50.0                  # m/s, rotation speed (tune)
const MAX_GROUND_PITCH := 0.21    # rad (~12 deg), tail-strike limit (tune to model geometry)
const ROLLING_DECEL := 0.4        # m/s^2
const BRAKE_DECEL := 6.0          # m/s^2
const LATERAL_GRIP := 25.0        # m/s^2, tires resist sideways sliding
const BOMB_COUNT_MAX := 4
const BOMB_RELEASE_OFFSET := Vector3(0.0, 0.38, 1.45)
const FLAP_NAMES := ["TOPLU", "KALKIŞ", "MUHAREBE", "İNİŞ"]
const FLAP_AMOUNTS := [0.0, 0.42, 0.68, 1.0]
const CAMERA_DISTANCE := 16.0
const CAMERA_HEIGHT := 2.6        # measured from the pivot (CG), not the node origin
const CAMERA_LOOK_HEIGHT := 0.6
# --- Mouse / stick feel ---
const MOUSE_SENSITIVITY := 0.35   # cursor pixels per mouse count (was 1.15)
const STICK_RANGE := 0.30         # fraction of the viewport that equals full stick
const STICK_EXPO := 0.45          # 0 = linear, 1 = cubic (finer control near the centre)
# --- Lateral control ---
const BANK_GAIN := 5.0            # 1/s, bank error -> roll rate
const MAX_ROLL_RATE := 4.2        # rad/s
const ROLL_KEY_RATE := 3.6        # rad/s, A/D barrel roll
const SLIP_GAIN := 2.2            # 1/s, sideslip -> yaw rate (weathervane)
# --- Aim cursors / bomb sight ---
const CROSSHAIR_FOLLOW := 7.0     # 1/s, how fast the + catches up with the circle (lower = more lag)
const BOMB_SIGHT_SCREEN_FRAC := 0.11 # sight diameter as a fraction of its distance (keeps it big on screen)
const BOMB_SIGHT_MIN_ALT := 35.0  # m above ground: sight is fully hidden below this
const BOMB_SIGHT_FULL_ALT := 90.0 # m above ground: sight is fully visible above this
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

@onready var world: Node = get_node_or_null("../World")

# Rotation pivot (CG) in node-local space. The node origin sits at gear level, so every rotation
# pivots here instead. Y must lie on the fuselage centreline (the cannon muzzle is at y = 1.4)
# or A/D roll will swing the nose and tail around a circle. Turn on debug_flight to see a red
# marker at this point and a printout of the model bounds, then tune it.
@export var cg_local := Vector3(0.0, 1.4, 0.45)
@export var debug_flight := false

var mats: GameMaterials
var model: AircraftModel
var cam: Camera3D
var muzzle: Node3D
var flight_hud: CanvasLayer
var flight_panel: ColorRect
var flight_readout: Label
var aim_widget: FlightAimWidget

var throttle := 0.0
var health := 100.0
var is_dead := false
var angular_velocity_local := Vector3.ZERO
var circle_position := Vector2.ZERO
var crosshair_position := Vector2.ZERO
var cam_direction := Vector3.FORWARD
var gear_deployed := true
var gear_animation := 1.0
var flap_state_index := 1
var throttle_increase_pressed := false
var throttle_decrease_pressed := false
var pitch_up_pressed := false
var pitch_down_pressed := false
var roll_left_pressed := false
var roll_right_pressed := false
var yaw_left_pressed := false
var yaw_right_pressed := false
var flap_amount := 0.0
var bomb_count := BOMB_COUNT_MAX
var fire_timer := 0.0
var bomb_sight_timer := 0.0
var airspeed := 0.0
var angle_of_attack := 0.0
var stalled := false
var stall_timer := 0.0  # legacy, unused (stall is now _separation)
var _separation := 0.0        # 0 = attached flow, 1 = fully stalled
var _path_rate_pitch := 0.0   # rad/s the velocity vector rotates in the pitch plane
var _path_rate_yaw := 0.0     # rad/s the velocity vector rotates about the body yaw axis
var _ground_timer := 0.0      # > 0 while the gear is (recently) on the ground
var ground_contact := false
var bomb_sight: MeshInstance3D
var bomb_sight_mat: StandardMaterial3D
var _roll_latch := 0.0        # keeps the roll direction stable when the bank error is ~180 deg
var _suppress_fire_until_release := false
var free_look_pressed := false
var free_look_yaw := 0.0
var free_look_pitch := 0.0
var rearm_timer := 0.0
var _hud_stalled := false

class FlightAimWidget extends Control:
	var circle_position := Vector2.ZERO
	var crosshair_position := Vector2.ZERO
	var markers: Array[Dictionary] = []

	# Black symbol with a thin white halo so it stays readable on dark and bright backgrounds
	func _halo_arc(c: Vector2, r: float, ink_w: float) -> void:
		draw_arc(c, r, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.9), ink_w + 2.4, true)
		draw_arc(c, r, 0.0, TAU, 40, Color(0.0, 0.0, 0.0, 1.0), ink_w, true)

	func _halo_line(a: Vector2, b: Vector2, ink_w: float) -> void:
		draw_line(a, b, Color(1.0, 1.0, 1.0, 0.9), ink_w + 2.4)
		draw_line(a, b, Color(0.0, 0.0, 0.0, 1.0), ink_w)

	func _draw():
		# Hedef işaretleyicileri (Düşman uçak / tank)
		var font = ThemeDB.fallback_font
		for m in markers:
			var p: Vector2 = m["pos"]
			var col: Color = m["color"]
			var dist_m: int = m["dist"]
			if m.get("is_air", false):
				draw_rect(Rect2(p - Vector2(10, 10), Vector2(20, 20)), col, false, 1.8)
				if m.has("lead"):
					draw_arc(m["lead"], 8.0, 0.0, TAU, 20, Color(1.0, 0.85, 0.25, 0.85), 1.5, true)
			else:
				var pts = PackedVector2Array([p + Vector2(0, -8), p + Vector2(8, 0), p + Vector2(0, 8), p + Vector2(-8, 0), p + Vector2(0, -8)])
				draw_polyline(pts, col, 1.6)
			draw_string(font, p + Vector2(12, 4), "%dm" % dist_m, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)

		# Bağımsız yuvarlak (mouse): anında takip eder
		_halo_arc(circle_position, 13.0, 2.2)
		# Yuvarlağı geriden takip eden + (uçak yönü)
		_halo_line(crosshair_position + Vector2(-10.0, 0.0), crosshair_position + Vector2(10.0, 0.0), 2.4)
		_halo_line(crosshair_position + Vector2(0.0, -10.0), crosshair_position + Vector2(0.0, 10.0), 2.4)

func _ready():
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	add_to_group("tank")
	add_to_group("player")
	add_to_group("aircraft")
	mats = GameMaterials.new()
	_build_aircraft()
	_build_camera()
	_build_hud()
	if debug_flight:
		_debug_report_model_bounds()
		_build_debug_pivot_marker()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _notification(what: int):
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		_clear_flight_controls()

func _clear_flight_controls():
	throttle_increase_pressed = false
	throttle_decrease_pressed = false
	pitch_up_pressed = false
	pitch_down_pressed = false
	roll_left_pressed = false
	roll_right_pressed = false
	yaw_left_pressed = false
	yaw_right_pressed = false
	free_look_pressed = false

func _get_scene_root() -> Node:
	var tree = get_tree()
	if tree != null and tree.current_scene != null:
		return tree.current_scene
	return get_parent()

func _build_aircraft():
	model = AircraftModel.new()
	model.build(self, mats)

	var col = CollisionShape3D.new()
	var body_shape = BoxShape3D.new()
	body_shape.size = Vector3(11.4, 1.75, 11.5)
	col.shape = body_shape
	col.position = Vector3(0.0, 1.6, 0.45)
	add_child(col)

	muzzle = Node3D.new()
	muzzle.position = Vector3(0.0, 1.4, -6.9)
	add_child(muzzle)

func _build_camera():
	cam = Camera3D.new()
	cam.fov = 66.0
	cam.far = 3000.0
	cam.top_level = true
	add_child(cam)
	cam_direction = (-global_transform.basis.z).normalized()
	cam.global_position = _pivot_world() - cam_direction * CAMERA_DISTANCE + Vector3.UP * CAMERA_HEIGHT
	cam.current = true
	cam.look_at(_pivot_world() + cam_direction * 22.0 + Vector3.UP * CAMERA_LOOK_HEIGHT, Vector3.UP)
	var old_hud = get_node_or_null("../HUD")
	if old_hud != null:
		old_hud.visible = false

func _build_hud():
	flight_hud = CanvasLayer.new()
	flight_hud.layer = 20
	add_child(flight_hud)

	flight_panel = ColorRect.new()
	flight_panel.anchor_left = 0.0
	flight_panel.anchor_top = 0.0
	flight_panel.anchor_right = 0.0
	flight_panel.anchor_bottom = 0.0
	flight_panel.offset_left = 14.0
	flight_panel.offset_top = 14.0
	flight_panel.offset_right = 260.0
	flight_panel.offset_bottom = 210.0
	flight_panel.color = Color(0.035, 0.045, 0.055, 0.76)
	flight_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flight_hud.add_child(flight_panel)

	flight_readout = Label.new()
	flight_readout.anchor_left = 0.0
	flight_readout.anchor_top = 0.0
	flight_readout.anchor_right = 0.0
	flight_readout.anchor_bottom = 0.0
	flight_readout.offset_left = 24.0
	flight_readout.offset_top = 22.0
	flight_readout.offset_right = 250.0
	flight_readout.offset_bottom = 202.0
	flight_readout.add_theme_font_size_override("font_size", 17)
	flight_readout.add_theme_color_override("font_color", Color(0.84, 0.86, 0.87))
	flight_readout.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	flight_readout.add_theme_constant_override("outline_size", 3)
	flight_hud.add_child(flight_readout)

	var center = get_viewport().get_visible_rect().size * 0.5
	circle_position = center
	crosshair_position = center
	aim_widget = FlightAimWidget.new()
	aim_widget.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	aim_widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim_widget.circle_position = circle_position
	aim_widget.crosshair_position = crosshair_position
	flight_hud.add_child(aim_widget)
	_build_bomb_sight()

func _exit_tree():
	if is_instance_valid(bomb_sight):
		bomb_sight.queue_free()

func _input(event: InputEvent):
	if is_dead:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if free_look_pressed:
			free_look_yaw = clamp(free_look_yaw - event.relative.x * 0.004, -2.4, 2.4)
			free_look_pitch = clamp(free_look_pitch - event.relative.y * 0.004, -1.1, 1.2)
		else:
			circle_position += event.relative * MOUSE_SENSITIVITY
			_clamp_circle_position()
			if aim_widget != null:
				aim_widget.circle_position = circle_position
				aim_widget.queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_suppress_fire_until_release = true
		elif not event.pressed:
			_suppress_fire_until_release = false
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_W:
				throttle_increase_pressed = true
				return
			KEY_S:
				throttle_decrease_pressed = true
				return
			KEY_UP:
				pitch_up_pressed = true
				return
			KEY_DOWN:
				pitch_down_pressed = true
				return
			KEY_A:
				roll_left_pressed = true
				return
			KEY_D:
				roll_right_pressed = true
				return
			KEY_Q:
				yaw_left_pressed = true
				return
			KEY_E:
				yaw_right_pressed = true
				return
			KEY_C:
				free_look_pressed = true
				return
	if event is InputEventKey and not event.pressed:
		match event.physical_keycode:
			KEY_W:
				throttle_increase_pressed = false
				return
			KEY_S:
				throttle_decrease_pressed = false
				return
			KEY_UP:
				pitch_up_pressed = false
				return
			KEY_DOWN:
				pitch_down_pressed = false
				return
			KEY_A:
				roll_left_pressed = false
				return
			KEY_D:
				roll_right_pressed = false
				return
			KEY_Q:
				yaw_left_pressed = false
				return
			KEY_E:
				yaw_right_pressed = false
				return
			KEY_C:
				free_look_pressed = false
				return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			return
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		match event.physical_keycode:
			KEY_G:
				gear_deployed = not gear_deployed
			KEY_F:
				flap_state_index = (flap_state_index + 1) % FLAP_NAMES.size()
			KEY_SPACE:
				_drop_bomb()

func _clamp_circle_position():
	var viewport_size = get_viewport().get_visible_rect().size
	var center = viewport_size * 0.5
	var limit = viewport_size * 0.46
	circle_position.x = clamp(circle_position.x, center.x - limit.x, center.x + limit.x)
	circle_position.y = clamp(circle_position.y, center.y - limit.y, center.y + limit.y)

# Cursors are updated every rendered frame: the circle follows the mouse instantly,
# the + trails behind it (frame-rate independent), so fast flicks leave the + lagging.
func _process(delta: float) -> void:
	if is_dead or aim_widget == null:
		return
	crosshair_position = crosshair_position.lerp(circle_position, 1.0 - exp(-CROSSHAIR_FOLLOW * delta))
	aim_widget.circle_position = circle_position
	aim_widget.crosshair_position = crosshair_position
	aim_widget.queue_redraw()

func _physics_process(delta: float):
	if is_dead:
		return

	var throttle_input = int(throttle_increase_pressed) - int(throttle_decrease_pressed)
	throttle = clamp(throttle + throttle_input * 0.55 * delta, 0.0, 1.0)
	gear_animation = move_toward(gear_animation, 1.0 if gear_deployed else 0.0, delta / 1.25)
	var target_flaps: float = FLAP_AMOUNTS[flap_state_index]
	flap_amount = move_toward(flap_amount, target_flaps, delta * 1.3)

	var pitch_keys = int(pitch_down_pressed) - int(pitch_up_pressed)
	var roll_keys = int(roll_left_pressed) - int(roll_right_pressed)
	var yaw_input = int(yaw_right_pressed) - int(yaw_left_pressed)

	# Uçak bağımlı + işaretine göre yön değiştirir
	var viewport_size = get_viewport().get_visible_rect().size
	var aim_offset = crosshair_position - viewport_size * 0.5
	var stick_x := _stick(aim_offset.x, viewport_size.x * STICK_RANGE)
	var stick_y := _stick(aim_offset.y, viewport_size.y * STICK_RANGE)
	var pitch_control = clampf(float(pitch_keys) - stick_y, -1.8, 1.8)
	var roll_control = clampf(float(roll_keys) * 1.3 - stick_x, -1.8, 1.8)

	airspeed = velocity.length()
	var on_ground := _ground_timer > 0.0
	var control_speed := Vector2(velocity.x, velocity.z).length() if on_ground else airspeed
	var air_density := 1.225 * exp(-maxf(global_position.y, 0.0) / 8500.0)
	var q_bar := 0.5 * air_density * airspeed * airspeed
	var q_ctrl := 0.5 * air_density * control_speed * control_speed
	var authority := clampf(q_ctrl / Q_REF, 0.0, 1.0)   # control effectiveness follows dynamic pressure
	var local_velocity := global_transform.basis.inverse() * velocity
	if airspeed > 1.0:
		angle_of_attack = atan2(-local_velocity.y, maxf(-local_velocity.z, 0.1))
	else:
		angle_of_attack = 0.0
	_update_separation(angle_of_attack, delta)
	stalled = _separation > 0.5 and not on_ground

	var bank_angle := atan2(-global_transform.basis.x.y, global_transform.basis.y.y)
	var slip := local_velocity.x / maxf(airspeed, 1.0)
	var nose_sin := -global_transform.basis.z.y

	var pitch_target := 0.0
	var roll_target := 0.0
	var yaw_target := 0.0
	if on_ground:
		# Ground mode: wings level, nose only rises after Vr, limited by tail-strike angle
		var nose_elev := asin(clampf(-global_transform.basis.z.y, -1.0, 1.0))
		var pitch_goal := 0.0
		if control_speed > VR * 0.9 and pitch_control > 0.0:
			pitch_goal = MAX_GROUND_PITCH * clampf(pitch_control, 0.0, 1.0)
		pitch_target = clampf((pitch_goal - nose_elev) * 2.0, -0.12, 0.12)
		roll_target = clampf(-bank_angle * 6.0, -1.0, 1.0)
		yaw_target = float(yaw_input) * (0.85 * authority + clampf(control_speed / 22.0, 0.0, 1.0) * 0.42)
	else:
		var roll_gain := 1.0 - 0.6 * _separation
		if roll_keys != 0 and _separation < 0.3:
			# A/D held: pure barrel roll about the fuselage axis through the pivot. The nose is held
			# where it points (no path following, no sideslip correction), so the camera and the
			# flight path stay steady while the wings go round 360 deg.
			_roll_latch = 0.0
			roll_target = -float(roll_keys) * ROLL_KEY_RATE * authority * roll_gain
			pitch_target = float(pitch_keys) * 1.3 * authority
			yaw_target = float(yaw_input) * 0.6 * authority
		else:
			# Stick commands an angle of attack (limited by stall and G); nose follows the flight path
			# In a bank the wing must carry n = 1/cos(bank) g to hold altitude, so the turn does not sink
			var bank_cos := cos(bank_angle)
			var n_hold := minf(1.0 / maxf(bank_cos, 0.28), 3.5) if bank_cos > 0.0 else 1.0
			var alpha_cmd := _alpha_command(clampf(pitch_control, -1.0, 1.0), q_bar, n_hold)
			pitch_target = (_path_rate_pitch + (alpha_cmd - angle_of_attack) * ALPHA_GAIN - _separation * 0.8) * authority
			var mouse_bank := stick_x * _max_bank_angle(q_bar)
			# Bank hold fades out near vertical pitch, where bank angle is not well defined
			var level_weight := clampf((0.94 - absf(nose_sin)) / 0.14, 0.0, 1.0)
			var bank_err := angle_difference(bank_angle, mouse_bank)
			if absf(bank_err) > 2.8:
				# Nearly inverted vs. the command: commit to one roll direction instead of flip-flopping
				if _roll_latch == 0.0:
					_roll_latch = 1.0 if bank_err >= 0.0 else -1.0
				bank_err = absf(bank_err) * _roll_latch
			else:
				_roll_latch = 0.0
			roll_target = clampf(bank_err * BANK_GAIN, -MAX_ROLL_RATE, MAX_ROLL_RATE) * level_weight * authority * roll_gain
			roll_target += (-float(yaw_input) * 0.12 - slip * 0.15) * authority
			yaw_target = (_path_rate_yaw + float(yaw_input) * 1.1 - slip * SLIP_GAIN) * authority

	# Smooth first-order response (no slew-limit lag, so the nose can keep up with the flight path)
	var response := maxf(authority, 0.3)
	angular_velocity_local.x = lerpf(angular_velocity_local.x, clampf(pitch_target, -1.8, 1.8), 1.0 - exp(-delta * response / 0.09))
	angular_velocity_local.z = lerpf(angular_velocity_local.z, clampf(roll_target, -4.6, 4.6), 1.0 - exp(-delta * response / 0.06))
	angular_velocity_local.y = lerpf(angular_velocity_local.y, clampf(yaw_target, -1.4, 1.4), 1.0 - exp(-delta * maxf(authority, 0.2) / 0.10))

	var pitch_rotation := Quaternion(Vector3.RIGHT, angular_velocity_local.x * delta)
	var yaw_rotation := Quaternion(Vector3.UP, angular_velocity_local.y * delta)
	var roll_rotation := Quaternion(Vector3.FORWARD, angular_velocity_local.z * delta)
	# Rotate about the center of gravity, not the node origin
	var cg_before := global_transform * cg_local
	global_transform.basis = (global_transform.basis * Basis(pitch_rotation * yaw_rotation * roll_rotation)).orthonormalized()
	global_position += cg_before - global_transform * cg_local

	ground_contact = false
	var ground_support := _get_ground_support()
	if ground_contact:
		_ground_timer = 0.3   # short hysteresis so ray flicker does not toggle ground mode
	else:
		_ground_timer = maxf(_ground_timer - delta, 0.0)
	var forward := -global_transform.basis.z
	var air_up := global_transform.basis.y
	local_velocity = global_transform.basis.inverse() * velocity
	airspeed = velocity.length()
	if airspeed > 1.0:
		angle_of_attack = atan2(-local_velocity.y, maxf(-local_velocity.z, 0.1))
	else:
		angle_of_attack = 0.0

	q_bar = 0.5 * air_density * airspeed * airspeed
	var sideslip := local_velocity.x / maxf(airspeed, 1.0)
	var lift_coefficient := _lift_coefficient(angle_of_attack)

	var airflow := velocity.normalized() if airspeed > 0.1 else -forward
	var lift_direction := air_up - airflow * air_up.dot(airflow)
	if lift_direction.length_squared() > 0.001:
		lift_direction = lift_direction.normalized()
	else:
		lift_direction = Vector3.UP

	var lift_force := lift_direction * q_bar * WING_AREA * lift_coefficient
	var drag_coefficient := _drag_coefficient(lift_coefficient, angle_of_attack, sideslip)
	var drag_force := -airflow * q_bar * WING_AREA * drag_coefficient
	var side_force := -global_transform.basis.x * q_bar * WING_AREA * 0.25 * clampf(sideslip, -0.3, 0.3)
	var thrust_factor := clampf(1.0 - airspeed / 1150.0, 0.72, 1.0)
	var thrust_force := forward * MAX_THRUST * throttle * thrust_factor

	var acceleration := (lift_force + drag_force + side_force + thrust_force) / MASS + Vector3.DOWN * GRAVITY
	# How fast the velocity vector is rotating; the nose tracks it (replaces the old x4 yaw hack)
	var v_path := maxf(airspeed, 20.0)
	_path_rate_pitch = clampf(acceleration.dot(lift_direction) / v_path, -1.8, 1.8)
	_path_rate_yaw = clampf(-acceleration.dot(global_transform.basis.x) / v_path, -1.4, 1.4)
	acceleration.y += ground_support
	velocity += acceleration * delta

	if _touching_ground():
		_apply_ground_friction(delta, throttle < 0.05)

	if velocity.length() > MAX_SPEED * 1.12:
		velocity = velocity.normalized() * MAX_SPEED * 1.12

	var pre_slide_velocity := velocity
	move_and_slide()
	_check_crash_impact(pre_slide_velocity)
	if is_dead:
		return

	if debug_flight and Engine.get_physics_frames() % 15 == 0:
		print("V=%.1f Vs=%.1f a=%.1f deg b=%.1f deg sep=%.2f gnd=%s vy=%.1f" % [airspeed, _get_stall_speed(), rad_to_deg(angle_of_attack), rad_to_deg(asin(clampf(sideslip, -1.0, 1.0))), _separation, str(ground_contact), velocity.y])

	model.update_controls(clamp(roll_control, -1.0, 1.0), clamp(pitch_control, -1.0, 1.0), float(yaw_input), flap_amount, gear_animation, airspeed, delta)
	_update_camera(delta)
	_update_target_markers()
	_update_airfield_rearm(delta)
	_update_bomb_sight(delta)
	_update_hud()

	if fire_timer > 0.0:
		fire_timer -= delta
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_suppress_fire_until_release = false
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not _suppress_fire_until_release:
		if fire_timer <= 0.0:
			fire_timer = 0.085
			var shell = Node3D.new()
			shell.set_script(TankShell)
			_get_scene_root().add_child(shell)
			shell.global_position = muzzle.global_position
			shell.setup(self, mats, null, world, CANNON_SPEC, -global_transform.basis.z, true)

func _check_crash_impact(pre_slide_velocity: Vector3):
	var count = get_slide_collision_count()
	if count == 0:
		return
	var max_impact := 0.0
	for i in range(count):
		var collision = get_slide_collision(i)
		var normal_speed = abs(pre_slide_velocity.dot(collision.get_normal()))
		max_impact = max(max_impact, normal_speed)
	if max_impact > 18.0:
		_apply_damage((max_impact - 15.0) * 3.5)

func _get_ground_support() -> float:
	if gear_animation < 0.98:
		return 0.0
	var space = get_world_3d().direct_space_state
	var compression_sum := 0.0
	var contacts := 0
	for contact_point in model.gear_contact_points():
		var wheel_center = global_transform * contact_point
		var ray_start = wheel_center + Vector3.UP * 0.55
		var ray_end = wheel_center - Vector3.UP * 0.9
		var query = PhysicsRayQueryParameters3D.create(ray_start, ray_end)
		query.exclude = [get_rid()]
		query.collide_with_areas = false
		var hit = space.intersect_ray(query)
		if hit.is_empty():
			continue
		var penetration = 0.44 - (wheel_center.y - hit.position.y)
		compression_sum += clamp(penetration / 0.25, 0.0, 1.0)
		contacts += 1
	if contacts == 0 or compression_sum <= 0.0:
		return 0.0
	var compression = compression_sum / float(contacts)
	ground_contact = compression > 0.04
	return clamp(compression * 25.0 - velocity.y * 5.0, 0.0, 28.0)

# 1 g stall speed (HUD / AI reference only; the actual stall is driven by AoA)
func _get_stall_speed() -> float:
	var rho := 1.225 * exp(-maxf(global_position.y, 0.0) / 8500.0)
	var cl_max_eff := CL_MAX * (1.0 + flap_amount * FLAP_CLMAX_GAIN)
	return sqrt((2.0 * MASS * GRAVITY) / (rho * WING_AREA * cl_max_eff))

# Flow separation state with hysteresis: sets in above the critical AoA, clears well below it
func _update_separation(alpha: float, delta: float) -> void:
	var a := absf(alpha)
	if a > STALL_ANGLE:
		_separation = move_toward(_separation, 1.0, delta / 0.25)
	elif a < STALL_ANGLE * 0.85:
		_separation = move_toward(_separation, 0.0, delta / 0.6)
	# between 0.85x and 1.0x the critical angle the current state is kept

func _lift_coefficient(alpha: float) -> float:
	var cl_max_eff := CL_MAX * (1.0 + flap_amount * FLAP_CLMAX_GAIN)
	var attached := clampf(CL0 + flap_amount * CL_FLAP + CL_ALPHA * alpha, -0.55, cl_max_eff)
	var separated := 0.95 * sin(2.0 * alpha)   # flat-plate-like post-stall lift
	return lerpf(attached, separated, _separation)

func _drag_coefficient(cl: float, alpha: float, sideslip: float) -> float:
	var cd := 0.022 + 0.047 * cl * cl + flap_amount * 0.035 + gear_animation * 0.012 + absf(sideslip) * 0.18
	return cd + _separation * 1.1 * sin(alpha) * sin(alpha)   # post-stall drag rise

# Pitch stick (-1..1) -> target angle of attack. Neutral = 1 g trim; max is below the stall angle and the G limit.
func _alpha_command(stick: float, q_bar: float, n_hold: float = 1.0) -> float:
	var qs := maxf(q_bar * WING_AREA, 1.0)
	var cl_flap := flap_amount * CL_FLAP
	var alpha_trim := clampf((n_hold * MASS * GRAVITY / qs - CL0 - cl_flap) / CL_ALPHA, -0.05, STALL_ANGLE * 0.8)
	var alpha_g := (N_MAX * MASS * GRAVITY / qs - CL0 - cl_flap) / CL_ALPHA
	var alpha_up := maxf(minf(STALL_ANGLE * 0.82, alpha_g), alpha_trim)
	if stick >= 0.0:
		return lerpf(alpha_trim, alpha_up, stick)
	return lerpf(alpha_trim, -STALL_ANGLE * 0.5, -stick)

# Largest bank the wing can sustain in level flight (load factor n = 1 / cos(bank))
func _max_bank_angle(q_bar: float) -> float:
	var n_avail := q_bar * WING_AREA * CL_MAX / (MASS * GRAVITY)
	return clampf(acos(clampf(1.0 / maxf(n_avail, 1.0), -1.0, 1.0)), deg_to_rad(25.0), deg_to_rad(80.0))

func _touching_ground() -> bool:
	if ground_contact:
		return true
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_normal().y > 0.5:
			return true
	return false

# Rolling resistance / braking along the heading, strong grip sideways
func _apply_ground_friction(delta: float, braking: bool) -> void:
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		return
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var v_f := move_toward(velocity.dot(fwd), 0.0, (BRAKE_DECEL if braking else ROLLING_DECEL) * delta)
	var v_r := move_toward(velocity.dot(right), 0.0, LATERAL_GRIP * delta)
	velocity = fwd * v_f + right * v_r + Vector3.UP * velocity.y

func _update_camera(delta: float):
	if not free_look_pressed:
		free_look_yaw = move_toward(free_look_yaw, 0.0, delta * 5.0)
		free_look_pitch = move_toward(free_look_pitch, 0.0, delta * 5.0)
	# Sadece burun yönünü takip eder, A/D yatışıyla (roll) dönmez
	var target_dir = (-global_transform.basis.z).normalized()
	cam_direction = cam_direction.lerp(target_dir, clamp(delta * 8.0, 0.0, 1.0)).normalized()
	var view_dir = cam_direction.rotated(Vector3.UP, free_look_yaw)
	var side_axis = view_dir.cross(Vector3.UP).normalized()
	if side_axis.length_squared() > 0.001:
		view_dir = view_dir.rotated(side_axis, free_look_pitch)
	# Mesafe sabit tutulur, hızlandıkça kamera geride kalmaz
	var pivot := _pivot_world()
	cam.global_position = pivot - view_dir * CAMERA_DISTANCE + Vector3.UP * CAMERA_HEIGHT
	var look_target = pivot + view_dir * 22.0 + Vector3.UP * CAMERA_LOOK_HEIGHT
	var look_vec = (look_target - cam.global_position).normalized()
	var safe_up = Vector3.UP if abs(look_vec.dot(Vector3.UP)) < 0.98 else cam.global_transform.basis.y
	cam.look_at(look_target, safe_up)

func _update_target_markers():
	var list: Array[Dictionary] = []
	var vp_size = get_viewport().get_visible_rect().size
	for group_name in ["enemy_aircraft", "target"]:
		var is_air: bool = (group_name == "enemy_aircraft")
		for n in get_tree().get_nodes_in_group(group_name):
			if not (n is Node3D) or not is_instance_valid(n) or n == self or ("is_dead" in n and n.is_dead):
				continue
			var wp: Vector3 = n.global_position + Vector3.UP * 1.4
			if cam.is_position_behind(wp):
				continue
			var sp = cam.unproject_position(wp)
			if sp.x < 10.0 or sp.x > vp_size.x - 10.0 or sp.y < 10.0 or sp.y > vp_size.y - 10.0:
				continue
			var d = global_position.distance_to(wp)
			if d > 2200.0:
				continue
			var entry := {
				"pos": sp,
				"dist": int(round(d)),
				"is_air": is_air,
				"color": Color(1.0, 0.35, 0.25, 0.92) if is_air else Color(1.0, 0.58, 0.22, 0.85),
			}
			if is_air and d < 1000.0 and "velocity" in n:
				var lead_world = wp + n.velocity * (d / CANNON_SPEC.muzzle_speed)
				if not cam.is_position_behind(lead_world):
					entry["lead"] = cam.unproject_position(lead_world)
			list.append(entry)
	aim_widget.markers = list

func _update_airfield_rearm(delta: float):
	var on_airfield = abs(global_position.x) < 35.0 and abs(global_position.z - WorldBuilder.AIRFIELD_CENTER_Z) < WorldBuilder.AIRFIELD_RUNWAY_LENGTH * 0.5 and global_position.y < 12.0
	if on_airfield and (bomb_count < BOMB_COUNT_MAX or health < 100.0):
		rearm_timer += delta
		if rearm_timer >= 2.0:
			rearm_timer = 0.0
			bomb_count = BOMB_COUNT_MAX
			health = min(100.0, health + 35.0)
	else:
		rearm_timer = 0.0

func _update_hud():
	var gear_text = "AÇIK" if gear_animation > 0.98 else ("AÇILIYOR" if gear_deployed else ("TOPLANIYOR" if gear_animation > 0.02 else "KAPALI"))
	var flap_text: String = FLAP_NAMES[flap_state_index]
	flight_readout.text = "HIZ   %3d km/sa\nİRTİFA %4d m\nGAZ   %3d%%\nGÖVDE %3d%%\nFLAP  %s\nTAKIM %s\nBOMBA %d/%d" % [
		int(airspeed * 3.6),
		int(global_position.y),
		int(throttle * 100.0),
		int(health),
		flap_text,
		gear_text,
		bomb_count,
		BOMB_COUNT_MAX,
	]
	if stalled:
		flight_readout.text += "\nPERDELEME!"
	if stalled != _hud_stalled:
		_hud_stalled = stalled
		flight_readout.add_theme_color_override("font_color", Color(1.0, 0.42, 0.30) if stalled else Color(0.84, 0.86, 0.87))

func _update_bomb_sight(_delta: float):
	if bomb_count <= 0 or is_dead:
		bomb_sight.visible = false
		return

	var space := get_world_3d().direct_space_state
	var pivot := _pivot_world()

	# Fade out as the aircraft gets close to the ground
	var down_query := PhysicsRayQueryParameters3D.create(pivot, pivot + Vector3.DOWN * (BOMB_SIGHT_FULL_ALT + 10.0))
	down_query.exclude = [get_rid()]
	down_query.collide_with_areas = false
	var down_hit := space.intersect_ray(down_query)
	var alpha := 1.0
	if not down_hit.is_empty():
		var height: float = pivot.y - down_hit.position.y
		alpha = clampf((height - BOMB_SIGHT_MIN_ALT) / (BOMB_SIGHT_FULL_ALT - BOMB_SIGHT_MIN_ALT), 0.0, 1.0)
	if alpha <= 0.0:
		bomb_sight.visible = false
		return

	# Same integration step as the real bomb; evaluated every physics frame so the sight never lags
	var point := global_position + global_transform.basis * BOMB_RELEASE_OFFSET
	var ray_origin := point
	var bomb_velocity := velocity
	var found := false
	var hit_normal := Vector3.UP
	var step_delta := 1.0 / Engine.physics_ticks_per_second
	var max_steps := int(12.0 / step_delta) # bombanın ömrü 12 sn

	for step in range(max_steps):
		bomb_velocity.y -= GRAVITY * step_delta
		bomb_velocity -= bomb_velocity * (0.00008 * bomb_velocity.length() * step_delta)
		point += bomb_velocity * step_delta

		if step % 8 == 7 or step == max_steps - 1:
			var query := PhysicsRayQueryParameters3D.create(ray_origin, point)
			query.exclude = [get_rid()]
			query.collide_with_areas = false
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				point = hit.position
				hit_normal = hit.normal
				found = true
				break
			ray_origin = point

	if not found:
		bomb_sight.visible = false
		return

	# Lay the marker flat on the ground (follows gentle slopes, stays horizontal on walls/roofs' tops)
	var n := hit_normal.normalized() if hit_normal.y > 0.5 else Vector3.UP
	var dist := cam.global_position.distance_to(point)
	var diameter := clampf(dist * BOMB_SIGHT_SCREEN_FRAC, 14.0, 110.0)
	var x_axis := (Vector3.RIGHT - n * Vector3.RIGHT.dot(n)).normalized()
	var z_axis := x_axis.cross(n)
	bomb_sight.global_transform = Transform3D(
		Basis(x_axis * diameter, n, z_axis * diameter),
		point + n * (0.15 + dist * 0.0015)
	)
	bomb_sight_mat.albedo_color = Color(1.0, 1.0, 1.0, alpha)
	bomb_sight.visible = true

func _drop_bomb():
	if bomb_count <= 0:
		return
	bomb_count -= 1
	var bomb = Node3D.new()
	bomb.set_script(AircraftBomb)
	_get_scene_root().add_child(bomb)
	bomb.global_transform = global_transform
	bomb.global_position = global_position + global_transform.basis * BOMB_RELEASE_OFFSET
	bomb.setup(self, mats, velocity)
	_update_hud()

func receive_mg_hit(_hit_pos: Vector3, _hit_normal: Vector3, _ray_dir: Vector3, spec: Dictionary, speed: float) -> bool:
	_receive_projectile_damage(spec, speed)
	return true

func receive_projectile_hit(_hit_pos: Vector3, spec: Dictionary, speed: float):
	_receive_projectile_damage(spec, speed)

func receive_he_splash(hit_pos: Vector3, spec: Dictionary):
	var blast_radius: float = spec.get("blast_radius", 0.0)
	var distance = global_position.distance_to(hit_pos)
	if blast_radius > 0.0 and distance < blast_radius and spec.get("explosive_kg", 0.0) > 0.0:
		_receive_projectile_damage(spec, spec.get("muzzle_speed", 0.0) * (1.0 - distance / blast_radius))

func _receive_projectile_damage(spec: Dictionary, speed: float):
	var damage = max(10.0, spec.get("penetration", 0.0) * clamp(speed / max(spec.get("muzzle_speed", 1.0), 1.0), 0.25, 1.0) * 0.4 + spec.get("explosive_kg", 0.0) * 8.0)
	_apply_damage(damage)

func _apply_damage(damage: float):
	if is_dead or damage <= 0.0:
		return
	health = max(0.0, health - damage)
	_update_hud()
	if health <= 0.0:
		_clear_flight_controls()
		is_dead = true
		remove_from_group("player")
		bomb_sight.visible = false
		aim_widget.markers.clear()
		aim_widget.queue_redraw()
		TankVFX.spawn_explosion(_get_scene_root(), mats, global_position + Vector3(0.0, 1.0, 0.0), 1.8)
		velocity = Vector3.ZERO
		set_physics_process(false)
		get_tree().create_timer(2.0, false).timeout.connect(_respawn)

func _respawn():
	if not is_inside_tree():
		return
	health = 100.0
	airspeed = 0.0
	throttle = 0.0
	velocity = Vector3.ZERO
	angular_velocity_local = Vector3.ZERO
	stall_timer = 0.0
	stalled = false
	_separation = 0.0
	_path_rate_pitch = 0.0
	_path_rate_yaw = 0.0
	_ground_timer = 0.0
	ground_contact = false
	angle_of_attack = 0.0
	var center = get_viewport().get_visible_rect().size * 0.5
	circle_position = center
	crosshair_position = center
	aim_widget.circle_position = circle_position
	aim_widget.crosshair_position = crosshair_position
	aim_widget.queue_redraw()
	fire_timer = 0.0
	_suppress_fire_until_release = false
	gear_deployed = true
	gear_animation = 1.0
	flap_state_index = 1
	flap_amount = 0.0
	bomb_count = BOMB_COUNT_MAX
	global_position = WorldBuilder.AIRFIELD_SPAWN_POSITION
	rotation = Vector3(0.0, PI, 0.0)
	cam_direction = (-global_transform.basis.z).normalized()
	cam.global_position = _pivot_world() - cam_direction * CAMERA_DISTANCE + Vector3.UP * CAMERA_HEIGHT
	cam.look_at(_pivot_world() + cam_direction * 22.0 + Vector3.UP * CAMERA_LOOK_HEIGHT, Vector3.UP)
	is_dead = false
	add_to_group("player")
	_update_hud()
	set_physics_process(true)

# World position of the rotation pivot (CG). The camera follows this, not the node origin,
# so rolling never moves the camera.
func _pivot_world() -> Vector3:
	return global_transform * cg_local

# Cursor offset (pixels) -> stick deflection (-1..1) with a gentle expo curve
func _stick(offset: float, range_px: float) -> float:
	var x := clampf(offset / maxf(range_px, 1.0), -1.0, 1.0)
	var ax := absf(x)
	return signf(x) * lerpf(ax, ax * ax * ax, STICK_EXPO)

func _build_debug_pivot_marker() -> void:
	var marker := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.12
	sphere.height = 0.24
	marker.mesh = sphere
	var marker_mat := StandardMaterial3D.new()
	marker_mat.albedo_color = Color(1.0, 0.1, 0.1)
	marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_mat.no_depth_test = true
	marker.material_override = marker_mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.position = cg_local
	add_child(marker)

# Prints the bounding box of all model meshes in plane-local space, to help place cg_local
func _debug_report_model_bounds() -> void:
	var box := AABB()
	var first := true
	for n in find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var local_xf := global_transform.affine_inverse() * mi.global_transform
		var b: AABB = local_xf * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if not first:
		print("[plane] model bounds (plane-local): pos=%s size=%s centre=%s | cg_local=%s" % [box.position, box.size, box.get_center(), cg_local])

func _build_bomb_sight() -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.0, 1.0)
	bomb_sight = MeshInstance3D.new()
	bomb_sight.mesh = quad
	bomb_sight_mat = StandardMaterial3D.new()
	bomb_sight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bomb_sight_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bomb_sight_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bomb_sight_mat.disable_fog = true
	bomb_sight_mat.render_priority = 1
	bomb_sight_mat.albedo_texture = _make_bomb_sight_texture()
	bomb_sight.material_override = bomb_sight_mat
	bomb_sight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bomb_sight.visible = false
	_get_scene_root().add_child(bomb_sight)

func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)

# Light-gray ring with a large + and an X, thin dark outline (drawn once at startup)
func _make_bomb_sight_texture() -> ImageTexture:
	var size := 192
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5
	var ring_r := size * 0.44
	var line_w := size * 0.024
	var outline := size * 0.016
	var arm := ring_r * 0.92
	var xd := ring_r * 0.58
	var light := Color(0.86, 0.87, 0.89)
	for y in size:
		for x in size:
			var p := Vector2(x + 0.5, y + 0.5) - c
			var d := absf(p.length() - ring_r)
			d = minf(d, _seg_dist(p, Vector2(-arm, 0.0), Vector2(arm, 0.0)))
			d = minf(d, _seg_dist(p, Vector2(0.0, -arm), Vector2(0.0, arm)))
			d = minf(d, _seg_dist(p, Vector2(-xd, -xd), Vector2(xd, xd)))
			d = minf(d, _seg_dist(p, Vector2(-xd, xd), Vector2(xd, -xd)))
			var fill := 1.0 - smoothstep(line_w - 1.0, line_w + 1.0, d)
			var edge := 1.0 - smoothstep(line_w + outline - 1.0, line_w + outline + 1.0, d)
			var col := Color(0.0, 0.0, 0.0).lerp(light, fill)
			col.a = maxf(edge * 0.8, fill)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
