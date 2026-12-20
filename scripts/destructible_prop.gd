class_name DestructibleProp
extends StaticBody3D

var visual_pivot: Node3D
var col_shape: CollisionShape3D
var is_destroyed := false
var _fall_dir := Vector3.FORWARD
var _fall_axis := Vector3.RIGHT
var _fall_progress := 0.0
var _despawn_timer := 0.0

func setup_tree(trunk_mesh: Mesh, cone_mesh: Mesh, s: float):
	add_to_group("destructible")
	add_to_group("no_cam_clip")
	visual_pivot = Node3D.new()
	add_child(visual_pivot)

	var trunk := MeshInstance3D.new()
	trunk.mesh = trunk_mesh
	trunk.scale = Vector3(s, s, s)
	trunk.position = Vector3(0.0, 1.9 * s, 0.0)
	visual_pivot.add_child(trunk)

	for tier in range(3):
		var cs := s * (1.0 - tier * 0.22)
		var cone := MeshInstance3D.new()
		cone.mesh = cone_mesh
		cone.scale = Vector3(cs, s, cs)
		cone.position = Vector3(0.0, (3.5 + tier * 1.65) * s, 0.0)
		visual_pivot.add_child(cone)

	col_shape = CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.42 * s
	cyl.height = 3.8 * s
	col_shape.shape = cyl
	col_shape.position = Vector3(0.0, 1.9 * s, 0.0)
	add_child(col_shape)
	set_process(false)

func setup_box_prop(box_mesh: Mesh, size: Vector3):
	add_to_group("destructible")
	add_to_group("no_cam_clip")
	visual_pivot = Node3D.new()
	add_child(visual_pivot)

	var mi := MeshInstance3D.new()
	mi.mesh = box_mesh
	mi.scale = size
	mi.position = Vector3(0.0, size.y * 0.5, 0.0)
	visual_pivot.add_child(mi)

	col_shape = CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	col_shape.shape = b
	col_shape.position = Vector3(0.0, size.y * 0.5, 0.0)
	add_child(col_shape)
	set_process(false)

func knock_over(impulse_dir: Vector3):
	if is_destroyed:
		return
	is_destroyed = true
	remove_from_group("destructible")
	if is_instance_valid(col_shape):
		col_shape.set_deferred("disabled", true)
	var flat_dir := Vector3(impulse_dir.x, 0.0, impulse_dir.z)
	if flat_dir.length_squared() < 0.001:
		flat_dir = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	_fall_dir = flat_dir.normalized()
	_fall_axis = Vector3.UP.cross(_fall_dir).normalized()
	if _fall_axis.length_squared() < 0.001:
		_fall_axis = Vector3.RIGHT
	_fall_progress = 0.0
	_despawn_timer = 3.5
	set_process(true)

func _process(delta: float):
	if _fall_progress < 1.0:
		_fall_progress = minf(1.0, _fall_progress + delta * 1.65)
		var eased := _fall_progress * _fall_progress
		if is_instance_valid(visual_pivot):
			visual_pivot.basis = Basis(_fall_axis, eased * deg_to_rad(86.0))
	else:
		_despawn_timer -= delta
		if _despawn_timer <= 0.0:
			queue_free()
