extends CharacterBody3D

const CAMERA_DISTANCE := 16.0
const CAMERA_HEIGHT := 2.6        # measured from the pivot (CG), not the node origin
const CAMERA_LOOK_HEIGHT := 0.6

# Rotation pivot (CG) in node-local space. The node origin sits at gear level, so every rotation
# pivots here instead. Y must lie on the fuselage centreline (the cannon muzzle is at y = 1.4)
# or A/D roll will swing the nose and tail around a circle. Turn on debug_flight to see a red
# marker at this point and a printout of the model bounds, then tune it.
@export var cg_local := Vector3(0.0, 1.4, 0.45)
@export var debug_flight := false

var cam: Camera3D

var cam_direction := Vector3.FORWARD

var free_look_pressed := false
var free_look_yaw := 0.0
var free_look_pitch := 0.0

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


func _pivot_world() -> Vector3:
	return global_transform * cg_local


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
