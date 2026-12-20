class_name TankCamera
extends RefCounted

const MOUSE_SENS = 0.0028
const ZOOM_MOUSE_SENS = 0.0011
const THIRD_PERSON_OFFSET = Vector3(0, 2.3, 11.4)
const HATCH_OFFSET = Vector3(0, 0.14, -0.35)

var cam_yaw: Node3D
var cam_pitch: Node3D
var cam: Camera3D

var aim_yaw := 0.0
var aim_pitch := -0.14
var smooth_yaw := 0.0
var smooth_pitch := -0.14

var is_zoomed := false
var is_gunner_sight := false
var zoom_blend := 0.0
var shake_strength := 0.0
var current_cam_dist := THIRD_PERSON_OFFSET.length()
var current_pivot := Vector3.ZERO
var initialized := false

func setup(parent: Node3D):
	cam_yaw = Node3D.new()
	cam_yaw.top_level = true
	parent.add_child(cam_yaw)
	cam_pitch = Node3D.new()
	cam_yaw.add_child(cam_pitch)
	cam = Camera3D.new()
	cam.position = THIRD_PERSON_OFFSET
	cam.fov = 58.0
	cam.far = 650.0
	cam_pitch.add_child(cam)
	cam.current = true

func handle_mouse_motion(relative: Vector2):
	var sens: float = ZOOM_MOUSE_SENS * 0.65 if is_gunner_sight else lerp(MOUSE_SENS, ZOOM_MOUSE_SENS, zoom_blend)
	aim_yaw -= relative.x * sens
	aim_pitch -= relative.y * sens
	aim_pitch = clamp(aim_pitch, -0.75, 0.35)

func add_shake(amount: float):
	shake_strength = max(shake_strength, amount)

func update(delta: float, tank_pos: Vector3, cupola_pos: Vector3, speed_ratio: float, world_3d: World3D, exclude_rid: RID, gun_optic_pos := Vector3.ZERO, gun_optic_basis := Basis.IDENTITY, has_gun_optic := false) -> float:
	if not initialized:
		current_pivot = tank_pos + Vector3(0, 2.9, 0)
		initialized = true

	shake_strength = move_toward(shake_strength, 0.0, 1.4 * delta)

	if is_gunner_sight and has_gun_optic:
		var rot_smooth_g := 26.0
		smooth_yaw = lerp_angle(smooth_yaw, aim_yaw, clampf(rot_smooth_g * delta, 0.0, 1.0))
		smooth_pitch = lerp(smooth_pitch, aim_pitch, clampf(rot_smooth_g * delta, 0.0, 1.0))
		var shake_off := Vector3(randf_range(-shake_strength, shake_strength), randf_range(-shake_strength, shake_strength), 0.0) * 0.15
		cam_yaw.global_position = gun_optic_pos + shake_off
		cam_yaw.rotation = Vector3(0.0, smooth_yaw, 0.0)
		cam_pitch.rotation = Vector3(smooth_pitch, 0.0, 0.0)
		cam.position = Vector3.ZERO
		var target_fov := 11.0 if is_zoomed else 22.0
		cam.fov = lerpf(cam.fov, target_fov, clampf(16.0 * delta, 0.0, 1.0))
		return 1.0

	var target_zoom = 1.0 if is_zoomed else 0.0
	zoom_blend = move_toward(zoom_blend, target_zoom, 5.5 * delta)
	var smooth_t = zoom_blend * zoom_blend * (3.0 - 2.0 * zoom_blend)

	var rot_smooth = lerp(18.0, 24.0, smooth_t)
	smooth_yaw = lerp_angle(smooth_yaw, aim_yaw, clamp(rot_smooth * delta, 0.0, 1.0))
	smooth_pitch = lerp(smooth_pitch, aim_pitch, clamp(rot_smooth * delta, 0.0, 1.0))

	var third_person_pivot = tank_pos + Vector3(0, 2.9, 0)
	var hatch_pivot = cupola_pos + Vector3(0, 0.58, 0)
	var desired_pivot = third_person_pivot.lerp(hatch_pivot, smooth_t)
	var pos_follow = lerp(14.0, 28.0, smooth_t)
	current_pivot = current_pivot.lerp(desired_pivot, clamp(pos_follow * delta, 0.0, 1.0))

	var shake_offset = Vector3(
		randf_range(-shake_strength, shake_strength),
		randf_range(-shake_strength, shake_strength),
		0.0
	)
	cam_yaw.global_position = current_pivot + shake_offset
	cam_yaw.rotation = Vector3(0, smooth_yaw, 0)
	cam_pitch.rotation.x = smooth_pitch

	var base_offset = THIRD_PERSON_OFFSET.lerp(HATCH_OFFSET, smooth_t)
	var desired_dist = base_offset.length()
	if smooth_t < 0.85:
		var rot_basis = Basis.from_euler(Vector3(smooth_pitch, smooth_yaw, 0))
		var world_dir = (rot_basis * base_offset.normalized())
		var ray_to = current_pivot + world_dir * desired_dist
		var q = PhysicsRayQueryParameters3D.create(current_pivot, ray_to)
		q.exclude = [exclude_rid]
		var hit = world_3d.direct_space_state.intersect_ray(q)
		if hit and hit.collider is StaticBody3D and not hit.collider.is_in_group("no_cam_clip"):
			desired_dist = max(2.8, current_pivot.distance_to(hit.position) - 0.5)

	current_cam_dist = lerp(current_cam_dist, desired_dist, clamp(16.0 * delta, 0.0, 1.0))
	cam.position = base_offset.normalized() * current_cam_dist

	var base_fov = 58.0 + abs(speed_ratio) * 3.5
	cam.fov = lerp(base_fov, 25.0, smooth_t)
	return smooth_t

func get_aim_hit(world_3d: World3D, exclude_rid: RID) -> Dictionary:
	var from = cam.global_position
	var to = from - cam.global_transform.basis.z * 1200.0
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [exclude_rid]
	var hit = world_3d.direct_space_state.intersect_ray(query)
	if hit:
		return hit
	return {"position": to}
