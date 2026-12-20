extends "res://scripts/world_terrain_base.gd"

var building_rects: Array[Rect2] = []

func city_roads() -> Array:
	return map_profile.get("roads", [-100.0, 0.0, 100.0])

func _near_city_road(coordinate: float, extent: float) -> bool:
	for road in city_roads():
		var half_width := 11.0 if float(road) == 0.0 else 7.5
		if absf(coordinate - float(road)) < half_width + extent + 1.0:
			return true
	return false

func _commit_batched_boxes(st: SurfaceTool, mat: Material, cast_shadows := true, vis_end := 0.0):
	var mi = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(mi)

func _append_box(st: SurfaceTool, unit_box: BoxMesh, pos: Vector3, size: Vector3):
	var xf = Transform3D(Basis.from_scale(size), pos)
	st.append_from(unit_box, 0, xf)

func _append_gabled_roof(st: SurfaceTool, center: Vector3, width: float, depth: float, rise: float) -> void:
	var a := center + Vector3(-width * 0.5, 0, -depth * 0.5)
	var b := center + Vector3(width * 0.5, 0, -depth * 0.5)
	var c := center + Vector3(width * 0.5, 0, depth * 0.5)
	var d := center + Vector3(-width * 0.5, 0, depth * 0.5)
	var r0 := center + Vector3(0, rise, -depth * 0.5)
	var r1 := center + Vector3(0, rise, depth * 0.5)
	for p in [a, r0, r1, a, r1, d, r0, b, c, r0, c, r1, a, b, r0, d, r1, c]:
		st.add_vertex(p)

func build_streets():
	var unit_box = BoxMesh.new()
	unit_box.size = Vector3.ONE

	var st_asphalt = SurfaceTool.new()
	st_asphalt.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_lines = SurfaceTool.new()
	st_lines.begin(Mesh.PRIMITIVE_TRIANGLES)

	var street_len = 380.0
	for off in city_roads():
		var w = 22.0 if off == 0.0 else 15.0
		_append_box(st_asphalt, unit_box, Vector3(off, 0.04, 0.0), Vector3(w, 0.08, street_len))
		_append_box(st_asphalt, unit_box, Vector3(0.0, 0.045, off), Vector3(street_len, 0.08, w))

		for d in range(-182, 186, 14):
			if _near_city_road(float(d), 3.0):
				continue
			_append_box(st_lines, unit_box, Vector3(off, 0.09, float(d)), Vector3(0.32, 0.02, 5.5))
			_append_box(st_lines, unit_box, Vector3(float(d), 0.095, off), Vector3(5.5, 0.02, 0.32))

	_append_box(st_asphalt, unit_box, Vector3(0.0, 0.05, 0.0), Vector3(72.0, 0.08, 72.0))

	_commit_batched_boxes(st_asphalt, mats.mat_asphalt, false)
	_commit_batched_boxes(st_lines, GameMaterials.make_mat(Color(0.75, 0.72, 0.55), 0.8, 0.05), false)

func build_city_blocks():
	var profile_id := str(map_profile.get("id", "harbor"))
	var pitched := profile_id in ["arctic", "woodland", "river", "highland"]
	var unit_box = BoxMesh.new()
	unit_box.size = Vector3.ONE

	var st_conc = SurfaceTool.new()
	st_conc.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_brick = SurfaceTool.new()
	st_brick.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_win = SurfaceTool.new()
	st_win.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_hvac = SurfaceTool.new()
	st_hvac.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_roofs := SurfaceTool.new()
	st_roofs.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_roofs.set_smooth_group(-1)

	var buildings_body = StaticBody3D.new()
	add_child(buildings_body)

	var boundaries: Array = [-190.0]
	boundaries.append_array(city_roads())
	boundaries.append(190.0)
	var block_centers: Array[float] = []
	for i in range(boundaries.size() - 1):
		block_centers.append((float(boundaries[i]) + float(boundaries[i + 1])) * 0.5)
	for bz in block_centers:
		for bx in block_centers:
			var count = 2 if abs(bx) < 80.0 and abs(bz) < 80.0 else 3
			for i in count:
				var px = bx + randf_range(-16.0, 16.0)
				var pz = bz + randf_range(-16.0, 16.0)
				if Vector2(px, pz).length() < 48.0:
					continue
				var floors = randi_range(3, 7) if profile_id == "harbor" else randi_range(1, 3)
				var w = randf_range(12.0, 18.0)
				var d = randf_range(12.0, 18.0)
				if _near_city_road(px, w * 0.5) or _near_city_road(pz, d * 0.5):
					continue
				var floor_h = 3.4
				var total_h = floors * floor_h

				building_rects.append(Rect2(px - w * 0.5, pz - d * 0.5, w, d))

				var wall_st = st_conc if randf() < 0.6 else st_brick
				_append_box(wall_st, unit_box, Vector3(px, total_h * 0.5, pz), Vector3(w, total_h, d))
				_append_box(st_conc, unit_box, Vector3(px, total_h + 0.25, pz), Vector3(w + 0.5, 0.55, d + 0.5))
				if not pitched:
					_append_box(st_hvac, unit_box, Vector3(px + randf_range(-w * 0.15, w * 0.15), total_h + 1.1, pz + randf_range(-d * 0.15, d * 0.15)), Vector3(w * 0.3, 1.4, d * 0.3))
				if pitched:
					_append_gabled_roof(st_roofs, Vector3(px, total_h + 0.55, pz), w + 1.0, d + 1.0, w * 0.20)
				_append_box(st_hvac, unit_box, Vector3(px, 1.15, pz - d * 0.5 - 0.06), Vector3(1.5, 2.3, 0.14))
				_append_box(st_conc, unit_box, Vector3(px, 2.45, pz - d * 0.5 - 0.55), Vector3(2.5, 0.18, 1.2))

				for f in range(floors):
					var wy = f * floor_h + floor_h * 0.55
					_append_box(st_win, unit_box, Vector3(px, wy, pz), Vector3(w + 0.14, 1.35, d - 1.8))
					_append_box(st_win, unit_box, Vector3(px, wy, pz), Vector3(w - 1.8, 1.35, d + 0.14))

				var col = CollisionShape3D.new()
				var box = BoxShape3D.new()
				box.size = Vector3(w, total_h, d)
				col.shape = box
				col.position = Vector3(px, total_h * 0.5, pz)
				buildings_body.add_child(col)

	_commit_batched_boxes(st_conc, mats.mat_concrete, true)
	_commit_batched_boxes(st_brick, mats.mat_brick, true)
	_commit_batched_boxes(st_win, mats.mat_window, false, 450.0)
	_commit_batched_boxes(st_hvac, mats.mat_gunmetal, true, 320.0)
	if pitched:
		st_roofs.generate_normals()
		var roof_color := Color(0.74, 0.80, 0.82) if profile_id == "arctic" else Color(0.34, 0.23, 0.17)
		_commit_batched_boxes(st_roofs, GameMaterials.make_mat(roof_color, 0.9, 0.0), true)


func build_arena_bounds():
	var wall_defs = [
		[Vector3(0, 14.0, ARENA_HALF_SIZE), Vector3(ARENA_HALF_SIZE * 2.0, 36.0, 4.0)],
		[Vector3(-ARENA_HALF_SIZE, 14.0, 0), Vector3(4.0, 36.0, ARENA_HALF_SIZE * 2.0)],
		[Vector3(ARENA_HALF_SIZE, 14.0, 0), Vector3(4.0, 36.0, ARENA_HALF_SIZE * 2.0)],
	]
	var runway_gap := 120.0
	var side_width := (ARENA_HALF_SIZE * 2.0 - runway_gap) * 0.5
	wall_defs.append([Vector3(-(runway_gap + side_width) * 0.5, 14.0, -ARENA_HALF_SIZE), Vector3(side_width, 36.0, 4.0)])
	wall_defs.append([Vector3((runway_gap + side_width) * 0.5, 14.0, -ARENA_HALF_SIZE), Vector3(side_width, 36.0, 4.0)])
	for wd in wall_defs:
		var wall = StaticBody3D.new()
		wall.position = wd[0]
		var col = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = wd[1]
		col.shape = box
		wall.add_child(col)
		add_child(wall)

