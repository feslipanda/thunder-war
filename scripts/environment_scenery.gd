extends RefCounted

static func _instances(parent: Node3D, mesh: Mesh, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	for i in range(transforms.size()):
		batch.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	parent.add_child(instance)

static func build(parent: Node3D, profile: Dictionary, height_at: Callable, water_at: Callable, water_level: float, terrain_material: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(profile["seed"]) + 531
	var rocks: Array[Transform3D] = []
	var dry := str(profile["id"]) == "plateau"
	for i in range(210):
		var x := rng.randf_range(-1100.0, 1100.0)
		var z := rng.randf_range(-1100.0, 1100.0)
		if maxf(absf(x), absf(z)) < 245.0 or float(water_at.call(x, z)) > 0.15:
			continue
		var y := float(height_at.call(x, z))
		var size := rng.randf_range(1.0, 4.5)
		if dry:
			size *= rng.randf_range(1.2, 2.2)
		for j in range(rng.randi_range(1, 3)):
			var offset := Vector3(rng.randf_range(-size, size), 0.0, rng.randf_range(-size, size))
			var point := Vector3(x, y, z) + offset
			point.y = float(height_at.call(point.x, point.z)) - size * 0.18
			var scale := Vector3(size * rng.randf_range(0.7, 1.6), size * rng.randf_range(0.4, 0.9), size * rng.randf_range(0.7, 1.4))
			var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled_local(scale)
			rocks.append(Transform3D(basis, point))
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 1.0
	rock_mesh.height = 2.0
	rock_mesh.radial_segments = 8
	rock_mesh.rings = 4
	rock_mesh.material = terrain_material
	_instances(parent, rock_mesh, rocks)

	if float(profile.get("snow", 0.0)) < 0.5:
		return
	var floes: Array[Transform3D] = []
	for i in range(230):
		var x := rng.randf_range(-1050.0, 1050.0)
		var z := rng.randf_range(-1100.0, -720.0)
		if float(water_at.call(x, z)) < 0.85 or float(height_at.call(x, z)) > water_level - 1.0:
			continue
		var scale := Vector3(rng.randf_range(2.0, 12.0), rng.randf_range(0.25, 0.65), rng.randf_range(2.0, 8.0))
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled_local(scale)
		floes.append(Transform3D(basis, Vector3(x, water_level + 0.06, z)))
	var ice := CylinderMesh.new()
	ice.top_radius = 0.86
	ice.bottom_radius = 1.0
	ice.height = 1.0
	ice.radial_segments = 7
	ice.rings = 1
	var ice_mat := StandardMaterial3D.new()
	ice_mat.albedo_color = Color(0.67, 0.77, 0.81)
	ice_mat.roughness = 0.68
	ice.material = ice_mat
	_instances(parent, ice, floes)
