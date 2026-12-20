extends RefCounted

# Coordinates are fractions of the playable map, from its northwest corner.
# The city layout follows the supplied overhead reference.
const CITY_ROADS := [
	[Vector2(0.00, 0.11), Vector2(0.24, 0.12), Vector2(0.47, 0.10), Vector2(0.72, 0.10), Vector2(1.00, 0.01)],
	[Vector2(0.23, 0.00), Vector2(0.25, 0.23), Vector2(0.25, 0.47), Vector2(0.25, 0.70), Vector2(0.23, 1.00)],
	[Vector2(0.46, 0.10), Vector2(0.45, 0.29), Vector2(0.46, 0.49), Vector2(0.45, 0.72), Vector2(0.44, 1.00)],
	[Vector2(0.46, 0.21), Vector2(0.61, 0.21), Vector2(0.71, 0.24)],
	[Vector2(0.70, 0.10), Vector2(0.69, 0.16), Vector2(0.77, 0.24), Vector2(0.81, 0.37), Vector2(0.79, 0.43), Vector2(0.68, 0.51), Vector2(0.48, 0.52)],
	[Vector2(1.00, 0.33), Vector2(0.84, 0.50), Vector2(0.74, 0.62), Vector2(0.65, 0.76), Vector2(0.56, 0.88), Vector2(0.49, 1.00)],
	[Vector2(0.25, 0.74), Vector2(0.31, 0.67), Vector2(0.45, 0.67)],
	[Vector2(0.62, 0.83), Vector2(0.73, 0.72), Vector2(0.84, 0.61), Vector2(0.85, 0.54)]
]
const ARCTIC_ROADS := [
	[Vector2(0.03, 0.82), Vector2(0.19, 0.69), Vector2(0.29, 0.49), Vector2(0.40, 0.36), Vector2(0.53, 0.28), Vector2(0.57, 0.15)],
	[Vector2(0.18, 0.96), Vector2(0.35, 0.83), Vector2(0.52, 0.78), Vector2(0.68, 0.70), Vector2(0.87, 0.58)],
	[Vector2(0.39, 0.36), Vector2(0.56, 0.42), Vector2(0.69, 0.40), Vector2(0.83, 0.35)],
	[Vector2(0.51, 0.78), Vector2(0.59, 0.62), Vector2(0.68, 0.52), Vector2(0.69, 0.40)],
	[Vector2(0.26, 0.56), Vector2(0.43, 0.58), Vector2(0.55, 0.56), Vector2(0.59, 0.62)]
]
const CITY_RAILS := [
	[Vector2(0.12, 0.00), Vector2(0.13, 0.24), Vector2(0.14, 0.49), Vector2(0.15, 0.76), Vector2(0.15, 1.00)],
	[Vector2(0.15, 0.00), Vector2(0.16, 0.24), Vector2(0.17, 0.49), Vector2(0.18, 0.76), Vector2(0.18, 1.00)],
	[Vector2(0.19, 0.00), Vector2(0.21, 0.22), Vector2(0.21, 0.49), Vector2(0.22, 0.74), Vector2(0.22, 1.00)],
	[Vector2(0.22, 0.96), Vector2(0.34, 0.87), Vector2(0.38, 0.76), Vector2(0.38, 0.69)]
]
const RURAL_ROADS := [
	[Vector2(0.00, 0.30), Vector2(0.20, 0.36), Vector2(0.39, 0.31), Vector2(0.59, 0.43), Vector2(0.78, 0.40), Vector2(1.00, 0.27)],
	[Vector2(0.18, 1.00), Vector2(0.26, 0.76), Vector2(0.43, 0.58), Vector2(0.59, 0.43), Vector2(0.66, 0.18), Vector2(0.64, 0.00)],
	[Vector2(0.43, 0.58), Vector2(0.64, 0.66), Vector2(0.84, 0.73), Vector2(1.00, 0.68)]
]
const PLATEAU_ROADS := [
	[Vector2(0.00, 0.72), Vector2(0.23, 0.67), Vector2(0.45, 0.52), Vector2(0.67, 0.45), Vector2(1.00, 0.31)],
	[Vector2(0.45, 0.52), Vector2(0.40, 0.32), Vector2(0.49, 0.13), Vector2(0.48, 0.00)],
	[Vector2(0.67, 0.45), Vector2(0.70, 0.69), Vector2(0.82, 0.84), Vector2(0.88, 1.00)]
]
const RIVER_ROADS := [
	[Vector2(0.00, 0.38), Vector2(0.19, 0.40), Vector2(0.36, 0.34), Vector2(0.58, 0.37), Vector2(0.80, 0.32), Vector2(1.00, 0.40)],
	[Vector2(0.00, 0.76), Vector2(0.21, 0.69), Vector2(0.42, 0.73), Vector2(0.64, 0.61), Vector2(0.83, 0.65), Vector2(1.00, 0.58)],
	[Vector2(0.42, 0.73), Vector2(0.47, 0.55), Vector2(0.43, 0.34), Vector2(0.51, 0.00)]
]
const HIGHLAND_ROADS := [
	[Vector2(0.13, 1.00), Vector2(0.28, 0.80), Vector2(0.40, 0.65), Vector2(0.36, 0.48), Vector2(0.49, 0.34), Vector2(0.61, 0.15), Vector2(0.58, 0.00)],
	[Vector2(0.36, 0.48), Vector2(0.57, 0.47), Vector2(0.74, 0.35), Vector2(0.91, 0.39), Vector2(1.00, 0.32)],
	[Vector2(0.40, 0.65), Vector2(0.58, 0.72), Vector2(0.75, 0.79), Vector2(0.93, 0.73)]
]

static func _curve(points: Array, phase: float, warp: float) -> PackedVector2Array:
	var curve := Curve2D.new()
	curve.bake_interval = 8.0
	var world := PackedVector2Array()
	for p: Vector2 in points:
		var q := p
		q.x += warp * sin(p.y * TAU + phase) * sin(p.x * PI)
		q.y += warp * sin(p.x * TAU + phase) * sin(p.y * PI)
		world.append((q * 2.0 - Vector2.ONE) * 900.0)
	for i in range(world.size()):
		var tangent := (world[mini(i + 1, world.size() - 1)] - world[maxi(i - 1, 0)]) / 6.0
		curve.add_point(world[i], -tangent, tangent)
	return curve.get_baked_points()

static func _ribbon(parent: Node3D, path: PackedVector2Array, width: float, lateral: float, lift: float, height_at: Callable, material: Material) -> void:
	if path.size() < 2:
		return
	var edges: Array[Vector3] = []
	for i in range(path.size()):
		var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := Vector2(-tangent.y, tangent.x)
		for d in [lateral - width * 0.5, lateral + width * 0.5]:
			var p: Vector2 = path[i] + side * float(d)
			edges.append(Vector3(p.x, float(height_at.call(p.x, p.y)) + lift, p.y))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(path.size() - 1):
		var a := i * 2
		for idx in [a, a + 2, a + 3, a, a + 3, a + 1]:
			st.set_uv(Vector2(edges[idx].x, edges[idx].z) / 14.0)
			st.set_normal(Vector3.UP)
			st.add_vertex(edges[idx])
	var instance := MeshInstance3D.new()
	instance.mesh = st.commit()
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)

static func _clear_of_paths(p: Vector2, radius: float, paths: Array) -> bool:
	for path: PackedVector2Array in paths:
		for i in range(0, path.size() - 1, 3):
			var end := mini(i + 3, path.size() - 1)
			var nearest := Geometry2D.get_closest_point_to_segment(p, path[i], path[end])
			if p.distance_squared_to(nearest) < radius * radius:
				return false
	return true

static func _rect_clear_of_paths(rect: Rect2, paths: Array) -> bool:
	var margin := rect.grow(9.0)
	for path: PackedVector2Array in paths:
		for p in path:
			if margin.has_point(p):
				return false
	return true

static func build(parent: Node3D, profile: Dictionary, height_at: Callable, water_at: Callable, mats: GameMaterials) -> Dictionary:
	var id := str(profile["id"])
	var arctic := id == "arctic"
	var warp := 0.0
	var phase := float(profile["seed"]) * 0.017
	var roads: Array = []
	var rails: Array = []
	var buildings: Array[Rect2] = []
	var road_material := GameMaterials.make_mat(Color(0.48, 0.41, 0.28), 0.95, 0.0)
	var shoulder_material := GameMaterials.make_mat(Color(0.34, 0.30, 0.23), 0.98, 0.0)
	road_material.albedo_texture = GameMaterials.make_noise_tex(72, 0.12, 3)
	# Keep crossings above the water surface.
	var road_height := func(x: float, z: float) -> float:
		return maxf(float(height_at.call(x, z)), -1.5)
	var road_source: Array = CITY_ROADS
	if arctic:
		road_source = ARCTIC_ROADS
	elif id == "woodland":
		road_source = RURAL_ROADS
	elif id == "river":
		road_source = RIVER_ROADS
	elif id == "highland":
		road_source = HIGHLAND_ROADS
	elif id == "plateau":
		road_source = PLATEAU_ROADS
	for points: Array in road_source:
		var path := _curve(points, phase, warp)
		roads.append(path)
		_ribbon(parent, path, 15.0, 0.0, 0.20, road_height, shoulder_material)
		_ribbon(parent, path, 11.0, 0.0, 0.28, road_height, road_material)
	if id == "harbor":
		for points: Array in CITY_RAILS:
			var path := _curve(points, phase, warp)
			rails.append(path)
			_ribbon(parent, path, 7.0, 0.0, 0.22, height_at, mats.mat_rock)
			_ribbon(parent, path, 0.35, -1.1, 0.42, height_at, mats.mat_gunmetal)
			_ribbon(parent, path, 0.35, 1.1, 0.42, height_at, mats.mat_gunmetal)
		var sleepers := SurfaceTool.new()
		sleepers.begin(Mesh.PRIMITIVE_TRIANGLES)
		var tie := BoxMesh.new()
		tie.size = Vector3.ONE
		for path: PackedVector2Array in rails:
			var distance := 0.0
			for i in range(1, path.size()):
				distance += path[i].distance_to(path[i - 1])
				if distance < 5.0:
					continue
				distance = 0.0
				var p := path[i]
				var tangent := (p - path[i - 1]).normalized()
				var basis := Basis(Vector3.UP, atan2(tangent.x, tangent.y)).scaled_local(Vector3(3.2, 0.18, 0.65))
				sleepers.append_from(tie, 0, Transform3D(basis, Vector3(p.x, float(height_at.call(p.x, p.y)) + 0.32, p.y)))
		var ties := MeshInstance3D.new()
		ties.mesh = sleepers.commit()
		ties.material_override = mats.mat_wood
		parent.add_child(ties)

	var paths := roads + rails
	var rng := RandomNumberGenerator.new()
	rng.seed = int(profile["seed"]) + 893
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var walls := SurfaceTool.new()
	var roofs := SurfaceTool.new()
	var windows := SurfaceTool.new()
	for st in [walls, roofs, windows]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	parent.add_child(body)
	# Clusters follow the industrial blocks in the reference. Arctic is sparse.
	var clusters := [
		Vector2(0.34, 0.15), Vector2(0.58, 0.16), Vector2(0.67, 0.25),
		Vector2(0.38, 0.36), Vector2(0.57, 0.36), Vector2(0.35, 0.56),
		Vector2(0.58, 0.57), Vector2(0.78, 0.53), Vector2(0.35, 0.79),
		Vector2(0.63, 0.78), Vector2(0.34, 0.91)
	]
	if arctic:
		clusters = [Vector2(0.33, 0.24), Vector2(0.38, 0.55), Vector2(0.61, 0.55), Vector2(0.81, 0.48)]
	elif id == "woodland":
		clusters = [Vector2(0.22, 0.36), Vector2(0.43, 0.56), Vector2(0.63, 0.43), Vector2(0.78, 0.72)]
	elif id == "river":
		clusters = [Vector2(0.17, 0.46), Vector2(0.43, 0.68), Vector2(0.62, 0.40), Vector2(0.82, 0.61)]
	elif id == "highland":
		clusters = [Vector2(0.28, 0.77), Vector2(0.38, 0.50), Vector2(0.58, 0.45), Vector2(0.76, 0.76)]
	elif id == "plateau":
		clusters = [Vector2(0.22, 0.67), Vector2(0.45, 0.52), Vector2(0.67, 0.46), Vector2(0.81, 0.84)]
	var count := 5 if arctic else 14
	var candidates: Array = []
	if id == "harbor":
		# Large warehouses and smaller rows visible in the city reference.
		for entry in [
			[0.37, 0.36, 145.0, 83.0], [0.58, 0.36, 200.0, 45.0],
			[0.60, 0.15, 105.0, 42.0], [0.66, 0.19, 90.0, 38.0],
			[0.34, 0.24, 85.0, 32.0], [0.34, 0.29, 85.0, 32.0],
			[0.40, 0.58, 125.0, 32.0], [0.61, 0.55, 130.0, 32.0],
			[0.60, 0.64, 180.0, 38.0], [0.35, 0.76, 125.0, 75.0],
			[0.29, 0.89, 43.0, 140.0], [0.37, 0.89, 43.0, 140.0],
			[0.49, 0.43, 40.0, 95.0], [0.72, 0.28, 85.0, 34.0]
		]:
			candidates.append([Vector2(entry[0], entry[1]), Vector2(entry[2], entry[3])])
	for center: Vector2 in clusters:
		for attempt in range(count * 3):
			var uv := center + Vector2(rng.randf_range(-0.075, 0.075), rng.randf_range(-0.07, 0.07))
			candidates.append([uv, Vector2(rng.randf_range(13.0, 40.0), rng.randf_range(12.0, 30.0))])
	for candidate: Array in candidates:
		if buildings.size() >= (20 if arctic else 125):
			break
		var uv: Vector2 = candidate[0]
		var p := (uv * 2.0 - Vector2.ONE) * 900.0
		var footprint: Vector2 = candidate[1]
		if uv.x < 0.05 or uv.x > 0.95 or uv.y < 0.05 or uv.y > 0.95:
			continue
		var rect := Rect2(p - footprint * 0.5, footprint).grow(3.0)
		if float(water_at.call(p.x, p.y)) > 0.05 or not _rect_clear_of_paths(rect, paths):
			continue
		var overlaps := false
		for existing in buildings:
			if rect.intersects(existing):
				overlaps = true
				break
		if overlaps:
			continue
		var low := float(height_at.call(p.x, p.y))
		var high := low
		for dx in [-0.5, 0.5]:
			for dz in [-0.5, 0.5]:
				var corner := float(height_at.call(p.x + footprint.x * float(dx), p.y + footprint.y * float(dz)))
				low = minf(low, corner)
				high = maxf(high, corner)
		low -= 1.0
		var h := rng.randf_range(5.0, 15.0)
		var roof_y := high + h
		var pos := Vector3(p.x, (low + roof_y) * 0.5, p.y)
		walls.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(footprint.x, roof_y - low, footprint.y)), pos))
		roofs.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(footprint.x + 1.0, 0.65, footprint.y + 1.0)), Vector3(p.x, roof_y, p.y)))
		var window_count := clampi(int(footprint.x / 8.0), 2, 18)
		for k in range(window_count):
			var wx := p.x - footprint.x * 0.5 + (float(k) + 0.5) * footprint.x / window_count
			windows.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(2.5, 1.7, 0.18)), Vector3(wx, high + h * 0.64, p.y - footprint.y * 0.5)))
		if footprint.x > 45.0:
			for k in range(int(footprint.x / 28.0)):
				var vx := p.x - footprint.x * 0.5 + 14.0 + k * 28.0
				windows.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(5.0, 0.8, 3.0)), Vector3(vx, roof_y + 0.5, p.y)))
		var shape := BoxShape3D.new()
		shape.size = Vector3(footprint.x, roof_y - low, footprint.y)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position = pos
		body.add_child(collision)
		buildings.append(rect)
	var roof_material: Material = mats.mat_brick
	if arctic:
		roof_material = GameMaterials.make_mat(Color(0.79, 0.83, 0.85), 0.9, 0.0)
	for item in [[walls, mats.mat_concrete], [roofs, roof_material], [windows, mats.mat_window]]:
		var instance := MeshInstance3D.new()
		instance.mesh = item[0].commit()
		instance.material_override = item[1]
		parent.add_child(instance)
	return {"buildings": buildings, "roads": roads, "rails": rails}
