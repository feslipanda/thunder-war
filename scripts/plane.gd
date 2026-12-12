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
const BOMB_COUNT_MAX := 4
const FLAP_NAMES := ["TOPLU", "KALKIŞ", "MUHAREBE", "İNİŞ"]
const FLAP_AMOUNTS := [0.0, 0.42, 0.68, 1.0]
const CAMERA_DISTANCE := 16.0
const CAMERA_HEIGHT := 4.0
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

var mats: GameMaterials
var model: AircraftModel
var cam: Camera3D
var muzzle: Node3D
var flight_hud: CanvasLayer
var flight_panel: ColorRect
var flight_readout: Label
var aim_widget: FlightAimWidget
var bomb_sight: MeshInstance3D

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
var stall_timer := 0.0
var ground_contact := false
var _suppress_fire_until_release := false

class FlightAimWidget extends Control:
	var circle_position := Vector2.ZERO
	var crosshair_position := Vector2.ZERO

	func _draw():
		var circle_color = Color(0.94, 0.96, 0.91, 0.92)
		var cross_color = Color(1.0, 0.95, 0.65, 0.95)
		# Bağımsız yuvarlak (mouse)
		draw_arc(circle_position, 13.0, 0.0, TAU, 36, circle_color, 1.8, true)
		# Yuvarlağı takip eden bağımlı + (uçak yönü)
		draw_line(crosshair_position + Vector2(-9.0, 0.0), crosshair_position + Vector2(9.0, 0.0), cross_color, 2.0)
		draw_line(crosshair_position + Vector2(0.0, -9.0), crosshair_position + Vector2(0.0, 9.0), cross_color, 2.0)

func _ready():
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	add_to_group("tank")
	add_to_group("player")
	add_to_group("aircraft")
	mats = GameMaterials.new()
	_build_aircraft()
	_build_camera()
	_build_hud()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _exit_tree():
	if is_instance_valid(bomb_sight):
		bomb_sight.queue_free()

func _notification(what: int):
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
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
	cam.global_position = global_position - cam_direction * CAMERA_DISTANCE + Vector3.UP * CAMERA_HEIGHT
	cam.current = true
	cam.look_at(global_position + cam_direction * 22.0 + Vector3.UP * 2.0, Vector3.UP)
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

	var ring = TorusMesh.new()
	ring.inner_radius = 1.4
	ring.outer_radius = 1.8
	ring.rings = 24
	ring.ring_segments = 8
	bomb_sight = MeshInstance3D.new()
	bomb_sight.mesh = ring
	bomb_sight.material_override = GameMaterials.make_mat(Color(1.0, 0.52, 0.12, 0.86), 0.25, 0.1, Color(1.0, 0.25, 0.05), 1.8)
	bomb_sight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bomb_sight.visible = false
	_get_scene_root().add_child(bomb_sight)

func _input(event: InputEvent):
	if is_dead:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		circle_position += event.relative * 1.15
		_clamp_circle_position()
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

func _physics_process(delta: float):
	if is_dead:
		return

	# + işareti yuvarlağın arkasından gelir ve HUD güncellenir
	crosshair_position = crosshair_position.lerp(circle_position, clamp(delta * 6.5, 0.0, 1.0))
	aim_widget.circle_position = circle_position
	aim_widget.crosshair_position = crosshair_position
	aim_widget.queue_redraw()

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
	var pitch_control = clamp(float(pitch_keys) - aim_offset.y / max(viewport_size.y * 0.27, 1.0), -1.8, 1.8)
	var roll_control = clamp(float(roll_keys) * 1.3 - aim_offset.x / max(viewport_size.x * 0.27, 1.0), -1.8, 1.8)

	airspeed = velocity.length()
	var control_speed = airspeed
	if ground_contact:
		control_speed = Vector2(velocity.x, velocity.z).length()
	var authority = clamp(control_speed / 75.0, 0.0, 1.0)
	var local_velocity = global_transform.basis.inverse() * velocity
	if airspeed > 1.0:
		angle_of_attack = atan2(-local_velocity.y, max(-local_velocity.z, 0.1))
	else:
		angle_of_attack = 0.0
	var stall_candidate = not ground_contact and (airspeed < _get_stall_speed() or abs(angle_of_attack) > STALL_ANGLE)
	if stall_candidate:
		stall_timer = move_toward(stall_timer, 0.55, delta)
	else:
		var recovered = airspeed > _get_stall_speed() * 1.12 and abs(angle_of_attack) < STALL_ANGLE * 0.82
		if recovered:
			stall_timer = move_toward(stall_timer, 0.0, delta * 0.85)
		else:
			stall_timer = move_toward(stall_timer, 0.0, delta * 0.25)
	stalled = stall_timer >= 0.18
	var stall_recovery = 1.0
	if stalled:
		stall_recovery = 0.32
	elif abs(angle_of_attack) > STALL_ANGLE * 0.82:
		stall_recovery = 0.60

	var bank_angle = atan2(-global_transform.basis.x.y, global_transform.basis.y.y)
	var upright_factor = clamp(global_transform.basis.y.y, 0.0, 1.0)

	var pitch_target = (
		pitch_control * 1.10
		- clamp(angle_of_attack - 0.08, -0.25, 0.45) * 0.38
		- max(abs(angle_of_attack) - STALL_ANGLE, 0.0) * sign(angle_of_attack) * 1.45
	) * authority
	if stalled:
		pitch_target = -clamp(0.42 + abs(angle_of_attack) * 0.15, 0.42, 0.95) * authority

	var slip = local_velocity.x / max(airspeed, 1.0)
	var rudder_roll = -float(yaw_input) * 0.12 - slip * 0.28

	var target_bank_angle = clamp(-roll_control * deg_to_rad(65.0), deg_to_rad(-75.0), deg_to_rad(75.0))
	var roll_target = (target_bank_angle - bank_angle) * 2.2 * stall_recovery + rudder_roll

	var coordinated_yaw = -GRAVITY * tan(clamp(bank_angle, deg_to_rad(-70.0), deg_to_rad(70.0))) / max(airspeed, 24.0)
	var yaw_target = (float(yaw_input) * 0.85 - slip * 0.7) * authority
	if gear_animation > 0.95 and ground_contact:
		yaw_target += float(yaw_input) * clamp(control_speed / 22.0, 0.0, 1.0) * 0.42
	var coordinated_yaw_rotation = Quaternion(Vector3.UP, coordinated_yaw * upright_factor * authority * 4.0 * delta)

	if ground_contact and control_speed < 1.0:
		angular_velocity_local.x = 0.0
		angular_velocity_local.z = 0.0
	else:
		angular_velocity_local.x = move_toward(angular_velocity_local.x, clamp(pitch_target, -1.15, 1.15), delta * 6.0 * max(authority, 0.25))
		angular_velocity_local.z = move_toward(angular_velocity_local.z, clamp(roll_target, -2.5, 2.5), delta * 10.0 * max(authority, 0.25))
	angular_velocity_local.y = move_toward(angular_velocity_local.y, clamp(yaw_target, -1.0, 1.0), delta * 6.0 * max(authority, 0.15))

	var pitch_rotation = Quaternion(Vector3.RIGHT, angular_velocity_local.x * delta)
	var yaw_rotation = Quaternion(Vector3.UP, angular_velocity_local.y * delta)
	var roll_rotation = Quaternion(Vector3.FORWARD, angular_velocity_local.z * delta)
	global_transform.basis = (Basis(coordinated_yaw_rotation) * global_transform.basis * Basis(pitch_rotation * yaw_rotation * roll_rotation)).orthonormalized()

	ground_contact = false
	var ground_support = _get_ground_support()
	var forward = -global_transform.basis.z
	var air_up = global_transform.basis.y
	local_velocity = global_transform.basis.inverse() * velocity
	airspeed = velocity.length()
	if airspeed > 1.0:
		angle_of_attack = atan2(-local_velocity.y, max(-local_velocity.z, 0.1))
	else:
		angle_of_attack = 0.0

	var altitude = max(global_position.y, 0.0)
	var air_density = 1.225 * exp(-altitude / 8500.0)
	var dynamic_pressure = 0.5 * air_density * airspeed * airspeed
	var sideslip = local_velocity.x / max(airspeed, 1.0)
	var lift_coefficient = clamp(0.20 + angle_of_attack * 4.6 + flap_amount * 0.45, -0.55, 1.36)
	var stall_loss = clamp((abs(angle_of_attack) - STALL_ANGLE) / deg_to_rad(22.0), 0.0, 0.78)
	lift_coefficient *= 1.0 - stall_loss

	var airflow = velocity.normalized() if airspeed > 0.1 else -forward
	var lift_direction = air_up - airflow * air_up.dot(airflow)
	if lift_direction.length_squared() > 0.001:
		lift_direction = lift_direction.normalized()
	else:
		lift_direction = Vector3.UP

	var lift_force = lift_direction * dynamic_pressure * WING_AREA * lift_coefficient
	var drag_coefficient = 0.022 + 0.047 * lift_coefficient * lift_coefficient + flap_amount * 0.035 + abs(sideslip) * 0.18
	var drag_force = -airflow * dynamic_pressure * WING_AREA * drag_coefficient
	var side_force = -global_transform.basis.x * dynamic_pressure * WING_AREA * 0.45 * sideslip
	var thrust_factor = clamp(1.0 - airspeed / 1150.0, 0.72, 1.0)
	var thrust_force = forward * MAX_THRUST * throttle * thrust_factor

	var acceleration = (lift_force + drag_force + side_force + thrust_force) / MASS + Vector3.DOWN * GRAVITY
	acceleration.y += ground_support
	velocity += acceleration * delta

	if ground_contact:
		var taxi_friction = 0.45 if throttle > 0.05 else 7.0
		var horizontal_velocity = Vector3(velocity.x, 0.0, velocity.z).move_toward(Vector3.ZERO, taxi_friction * delta)
		velocity.x = horizontal_velocity.x
		velocity.z = horizontal_velocity.z

	if velocity.length() > MAX_SPEED * 1.12:
		velocity = velocity.normalized() * MAX_SPEED * 1.12

	var pre_slide_velocity := velocity
	move_and_slide()
	_check_crash_impact(pre_slide_velocity)
	if is_dead:
		return

	model.update_controls(clamp(roll_control, -1.0, 1.0), clamp(pitch_control, -1.0, 1.0), float(yaw_input), flap_amount, gear_animation, airspeed, delta)
	_update_camera(delta)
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
	if contacts == 0:
		return 0.0
	var compression = compression_sum / float(contacts)
	ground_contact = compression > 0.04
	return clamp(compression * 25.0 - velocity.y * 5.0, 0.0, 28.0)

func _get_stall_speed() -> float:
	var air_density = 1.225 * exp(-max(global_position.y, 0.0) / 8500.0)
	var lift_factor = 1.0 + flap_amount * 0.28
	return sqrt((2.0 * MASS * GRAVITY) / (air_density * WING_AREA * 1.36 * lift_factor))

func _update_camera(delta: float):
	# Sadece burun yönünü takip eder, A/D yatışıyla (roll) dönmez
	var target_dir = (-global_transform.basis.z).normalized()
	cam_direction = cam_direction.lerp(target_dir, clamp(delta * 8.0, 0.0, 1.0)).normalized()
	# Mesafe sabit tutulur, hızlandıkça kamera geride kalmaz
	cam.global_position = global_position - cam_direction * CAMERA_DISTANCE + Vector3.UP * CAMERA_HEIGHT
	var look_target = global_position + cam_direction * 22.0 + Vector3.UP * 2.0
	var look_vec = (look_target - cam.global_position).normalized()
	var safe_up = Vector3.UP if abs(look_vec.dot(Vector3.UP)) < 0.98 else cam.global_transform.basis.y
	cam.look_at(look_target, safe_up)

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
		flight_readout.add_theme_color_override("font_color", Color(1.0, 0.42, 0.30))
	else:
		flight_readout.add_theme_color_override("font_color", Color(0.84, 0.86, 0.87))

func _update_bomb_sight(delta: float):
	bomb_sight_timer -= delta
	if bomb_count <= 0:
		bomb_sight.visible = false
		return
	if bomb_sight_timer > 0.0:
		return
	bomb_sight_timer = 0.20

	var space = get_world_3d().direct_space_state
	var point = global_position + global_transform.basis * Vector3(0.0, 0.3, 1.5)
	var ray_origin = point
	var bomb_velocity = velocity
	var found := false
	var has_terrain_height = world != null and world.has_method("get_terrain_height")

	for step in range(48):
		var step_delta = 0.25
		bomb_velocity.y -= GRAVITY * step_delta
		bomb_velocity -= bomb_velocity * (0.00008 * bomb_velocity.length() * step_delta)
		var next_point = point + bomb_velocity * step_delta

		if step % 6 == 5 or step == 47:
			var query = PhysicsRayQueryParameters3D.create(ray_origin, next_point)
			query.exclude = [get_rid()]
			query.collide_with_areas = false
			var hit = space.intersect_ray(query)
			if not hit.is_empty():
				point = hit.position
				found = true
				break
			ray_origin = next_point

		if has_terrain_height:
			var terrain_y: float = world.get_terrain_height(next_point.x, next_point.z)
			if next_point.y <= terrain_y:
				point = Vector3(next_point.x, terrain_y, next_point.z)
				found = true
				break

		point = next_point

	bomb_sight.global_position = point + Vector3.UP * 0.14
	bomb_sight.visible = found

func _drop_bomb():
	if bomb_count <= 0:
		return
	bomb_count -= 1
	var bomb = Node3D.new()
	bomb.set_script(AircraftBomb)
	_get_scene_root().add_child(bomb)
	bomb.global_transform = global_transform
	bomb.global_position = global_position + global_transform.basis * Vector3(0.0, 0.38, 1.45)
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
		TankVFX.spawn_explosion(_get_scene_root(), mats, global_position + Vector3(0.0, 1.0, 0.0), 1.8)
		velocity = Vector3.ZERO
		set_physics_process(false)
		get_tree().create_timer(2.0).timeout.connect(_respawn)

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
	cam.global_position = global_position - cam_direction * CAMERA_DISTANCE + Vector3.UP * CAMERA_HEIGHT
	cam.look_at(global_position + cam_direction * 22.0 + Vector3.UP * 2.0, Vector3.UP)
	is_dead = false
	add_to_group("player")
	_update_hud()
	set_physics_process(true)
