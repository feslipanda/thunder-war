extends "res://scripts/world_city_base.gd"

const EnemyTank = preload("res://scripts/enemy_tank.gd")
const EnemyPlane = preload("res://scripts/enemy_plane.gd")
const BattleManager = preload("res://scripts/battle_manager.gd")
const MapEnvironmentLayout = preload("res://scripts/map_environment_layout.gd")

const AIRFIELD_SPAWN_POSITION := Vector3(0.0, 0.52, -2770.0)
const AIR_SPAWN_POSITION := Vector3(0.0, 450.0, -1400.0)

var bunker_rects: Array[Rect2] = []
var occupied_spawn_zones: Array[Dictionary] = []
var map_road_paths: Array = []
var map_rail_paths: Array = []
var _pause_overlay: Control
var _is_paused := false
var battle_manager: BattleManager
var nav_region: NavigationRegion3D
var nav_ready := false

func _ready():
	mats = GameMaterials.new()
	configure_environment()
	terrain_noise = FastNoiseLite.new()
	terrain_noise.seed = int(map_profile["seed"])
	terrain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	terrain_noise.frequency = float(map_profile["frequency"])
	terrain_noise.fractal_octaves = 4

	build_terrain()
	build_water_surface()
	build_environment_details()
	build_minimap_texture()
	var layout := MapEnvironmentLayout.build(self, map_profile, rendered_height, water_mask, mats)
	building_rects.assign(layout["buildings"])
	map_road_paths = layout["roads"]
	map_rail_paths = layout["rails"]
	build_arena_bounds()
	spawn_destructible_trees(roundi(140.0 * float(map_profile["trees"])))
	build_airfield()
	build_navigation_mesh()

	battle_manager = BattleManager.new()
	add_child(battle_manager)
	battle_manager.setup(self)

	spawn_initial_forces()
	_build_game_ui()

class PauseKey extends Node:
	signal pressed

	func _input(event: InputEvent):
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
			if get_tree().paused:
				get_viewport().set_input_as_handled()
			pressed.emit()

func _build_game_ui():
	var layer = CanvasLayer.new()
	layer.layer = 50
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)

	var pause_key = PauseKey.new()
	pause_key.pressed.connect(_toggle_pause)
	layer.add_child(pause_key)

	_pause_overlay = ColorRect.new()
	_pause_overlay.color = Color(0.02, 0.03, 0.05, 0.65)
	_pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.visible = false
	layer.add_child(_pause_overlay)

	var panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.12, 0.95)
	sb.border_color = Color(0.45, 0.50, 0.55, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", sb)
	_pause_overlay.add_child(panel)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title = Label.new()
	title.text = tr("UI_PAUSED")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.98, 0.85, 0.35))
	vbox.add_child(title)

	var map_label := Label.new()
	map_label.text = tr("UI_MAP_NAME") % tr("MAP_" + str(map_profile["id"]).to_upper())
	map_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(map_label)

	var btn_resume = Button.new()
	btn_resume.text = tr("UI_RESUME")
	btn_resume.custom_minimum_size = Vector2(220, 42)
	btn_resume.pressed.connect(_toggle_pause)
	vbox.add_child(btn_resume)

	var btn_restart = Button.new()
	btn_restart.text = tr("UI_RESTART_MATCH")
	btn_restart.custom_minimum_size = Vector2(220, 42)
	btn_restart.pressed.connect(func():
		if battle_manager != null:
			battle_manager.restore_initial_vehicle_meta()
		Engine.time_scale = 1.0
		get_tree().paused = false
		get_tree().reload_current_scene()
	)
	vbox.add_child(btn_restart)

	var btn_hangar = Button.new()
	btn_hangar.text = tr("UI_HANGAR")
	btn_hangar.custom_minimum_size = Vector2(220, 42)
	btn_hangar.pressed.connect(func():
		Engine.time_scale = 1.0
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://scenes/hangar.tscn")
	)
	vbox.add_child(btn_hangar)

	var btn_quit = Button.new()
	btn_quit.text = tr("UI_QUIT")
	btn_quit.custom_minimum_size = Vector2(220, 42)
	btn_quit.pressed.connect(func():
		get_tree().quit()
	)
	vbox.add_child(btn_quit)

func _toggle_pause():
	if battle_manager != null and battle_manager.match_ended:
		return
	_is_paused = not _is_paused
	get_tree().paused = _is_paused
	if is_instance_valid(_pause_overlay):
		_pause_overlay.visible = _is_paused
	var modal_open := battle_manager != null and is_instance_valid(battle_manager.battle_hud) and battle_manager.battle_hud.deploy_overlay.visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if (_is_paused or modal_open) else Input.MOUSE_MODE_CAPTURED

func knock_destructibles_in_radius(pos: Vector3, radius: float):
	for d in get_tree().get_nodes_in_group("destructible"):
		if is_instance_valid(d) and d is Node3D and d.has_method("knock_over"):
			var dist: float = (d as Node3D).global_position.distance_to(pos)
			if dist <= radius:
				d.knock_over(d.global_position - pos)

func find_safe_tank_spawn(team := 1, spawn_idx := -1) -> Vector3:
	var bases: Array = ALLY_SPAWNS if team > 0 else ENEMY_SPAWNS
	var start_idx := spawn_idx if (spawn_idx >= 0 and spawn_idx < bases.size()) else (randi() % bases.size())
	var order: Array[int] = [start_idx, (start_idx + 1) % bases.size()]
	for b_idx in order:
		var base: Vector3 = bases[b_idx]
		for _attempt in range(12):
			var off := Vector3(randf_range(-28.0, 28.0), 0.0, randf_range(-22.0, 22.0))
			var c := base + off
			if not _can_place_world_object(Vector2(c.x, c.z), 4.5):
				continue
			var blocked := false
			for n in get_tree().get_nodes_in_group("damageable"):
				if is_instance_valid(n) and n is Node3D and not n.is_in_group("aircraft"):
					if n.global_position.distance_to(c) < 12.0:
						blocked = true
						break
			if not blocked:
				return Vector3(c.x, get_terrain_height(c.x, c.z) + 0.15, c.z)
	var fallback: Vector3 = bases[start_idx]
	return Vector3(fallback.x, get_terrain_height(fallback.x, fallback.z) + 0.15, fallback.z)

func spawn_initial_forces():
	for i in range(9):
		spawn_bot_tank("enemy", i)
	for i in range(4):
		spawn_bot_tank("ally", i)
	spawn_aa_tank("ally", 20)
	spawn_enemy_planes(2, true)
	spawn_ally_planes(1)

func spawn_bot_tank(team := "enemy", index_hint := -1, is_aa := false):
	var classes := ["light", "medium", "heavy", "medium", "light", "heavy"]
	var idx := index_hint if index_hint >= 0 else randi()
	var tank_cls: String = "light" if is_aa else classes[idx % classes.size()]
	var team_sign := 1 if team == "ally" else -1
	var spawn_pt := find_safe_tank_spawn(team_sign)
	var bot := CharacterBody3D.new()
	bot.set_script(EnemyTank)
	bot.setup(mats, self, tank_cls, team, idx, is_aa)
	bot.position = spawn_pt
	bot.rotation.y = 0.0 if team == "ally" else PI
	add_child(bot)
	if is_aa:
		bot.add_to_group("aa_tank")
	if battle_manager != null:
		battle_manager.register_bot(bot, team, tank_cls, is_aa)

func spawn_aa_tank(team := "ally", index_hint := -1):
	spawn_bot_tank(team, index_hint, true)

func spawn_enemy_planes(count: int, include_bomber := false):
	for i in range(count):
		var phase = TAU * float(i) / float(max(count, 1))
		var orbit_radius = randf_range(320.0, 460.0)
		var orbit_height = randf_range(170.0, 250.0)
		var role := "bomber" if (include_bomber and i == 0) else "fighter"
		var plane = CharacterBody3D.new()
		plane.set_script(EnemyPlane)
		plane.position = Vector3(cos(phase) * orbit_radius, orbit_height, sin(phase) * orbit_radius)
		var tangent = Vector3(-sin(phase), 0.0, cos(phase))
		plane.rotation.y = atan2(-tangent.x, -tangent.z)
		add_child(plane)
		plane.setup(mats, self, phase, orbit_radius, orbit_height, "enemy", role)
		if battle_manager != null:
			battle_manager.register_enemy_plane(plane, role)

func spawn_ally_planes(count: int):
	for i in range(count):
		var phase = PI + TAU * float(i) / float(max(count, 1))
		var orbit_radius = randf_range(300.0, 430.0)
		var orbit_height = randf_range(180.0, 260.0)
		var plane = CharacterBody3D.new()
		plane.set_script(EnemyPlane)
		plane.position = Vector3(cos(phase) * orbit_radius, orbit_height, sin(phase) * orbit_radius)
		var tangent = Vector3(-sin(phase), 0.0, cos(phase))
		plane.rotation.y = atan2(-tangent.x, -tangent.z)
		add_child(plane)
		plane.setup(mats, self, phase, orbit_radius, orbit_height, "ally", "fighter")
		if battle_manager != null:
			battle_manager.register_ally_plane(plane)

func _can_place_world_object(pos: Vector2, radius: float) -> bool:
	if abs(pos.x) + radius > ARENA_HALF_SIZE - 8.0 or abs(pos.y) + radius > ARENA_HALF_SIZE - 8.0:
		return false
	if not MapEnvironmentLayout._clear_of_paths(pos, radius + 9.0, map_road_paths + map_rail_paths):
		return false
	for zone in occupied_spawn_zones:
		var zone_pos: Vector2 = zone["position"]
		if pos.distance_to(zone_pos) < radius + float(zone["radius"]):
			return false
	for rect in building_rects:
		var closest = Vector2(
			clampf(pos.x, rect.position.x, rect.end.x),
			clampf(pos.y, rect.position.y, rect.end.y)
		)
		if pos.distance_to(closest) < radius:
			return false
	return true

func _reserve_world_object(pos: Vector2, radius: float):
	occupied_spawn_zones.append({"position": pos, "radius": radius})

func _find_open_spawn_position(min_x: float, max_x: float, min_z: float, max_z: float, radius: float) -> Vector2:
	for _attempt in range(48):
		var pos = Vector2(randf_range(min_x, max_x), randf_range(min_z, max_z))
		if _can_place_world_object(pos, radius):
			_reserve_world_object(pos, radius)
			return pos
	return Vector2.INF

func build_city_props_and_covers():
	var unit_box := BoxMesh.new(); unit_box.size = Vector3.ONE
	var st_poles := SurfaceTool.new(); st_poles.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_sandbags := SurfaceTool.new(); st_sandbags.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Yol kenarı direkleri
	for off in [-100.0, 0.0, 100.0]:
		var side_x := 12.5 if off == 0.0 else 9.0
		for d in range(-170, 175, 28):
			if abs(d) < 42 or abs(abs(d) - 100) < 12:
				continue
			_append_box(st_poles, unit_box, Vector3(off + side_x, 2.4, float(d)), Vector3(0.24, 4.8, 0.24))
			_append_box(st_poles, unit_box, Vector3(float(d), 2.4, off + side_x), Vector3(0.24, 4.8, 0.24))

	# Beton/kum torbası siperler (B meydanı ve kavşak çevreleri)
	var cover_body := StaticBody3D.new()
	add_child(cover_body)
	var cover_pts := [
		Vector3(-28.0, 0.0, -28.0), Vector3(28.0, 0.0, -28.0),
		Vector3(-28.0, 0.0, 28.0), Vector3(28.0, 0.0, 28.0),
		Vector3(-90.0, 0.0, -90.0), Vector3(90.0, 0.0, -90.0),
		Vector3(-90.0, 0.0, 90.0), Vector3(90.0, 0.0, 90.0),
	]
	for cp in cover_pts:
		var sz := Vector3(5.4, 1.35, 1.2)
		_append_box(st_sandbags, unit_box, cp + Vector3(0.0, 0.675, 0.0), sz)
		var col := CollisionShape3D.new()
		var b := BoxShape3D.new(); b.size = sz
		col.shape = b; col.position = cp + Vector3(0.0, 0.675, 0.0)
		cover_body.add_child(col)

	_commit_batched_boxes(st_poles, mats.mat_gunmetal, false, 360.0)
	_commit_batched_boxes(st_sandbags, mats.mat_concrete, true, 480.0)

	# Yıkılabilir ahşap sandıklar & çitler
	var crate_mesh := BoxMesh.new(); crate_mesh.size = Vector3.ONE; crate_mesh.material = mats.mat_wood
	for _i in 45:
		var pos := _find_open_spawn_position(-650.0, 650.0, -560.0, 560.0, 1.8)
		if pos == Vector2.INF:
			continue
		var py := get_terrain_height(pos.x, pos.y)
		var prop := StaticBody3D.new()
		prop.set_script(DestructibleProp)
		prop.position = Vector3(pos.x, py, pos.y)
		prop.rotation.y = randf() * TAU
		add_child(prop)
		if randf() < 0.55:
			prop.setup_box_prop(crate_mesh, Vector3(1.6, 1.3, 1.6))
		else:
			prop.setup_box_prop(crate_mesh, Vector3(4.5, 1.2, 0.28))

func build_west_flank():
	_reserve_world_object(Vector2(-580.0, 0.0), 34.0)
	var trunk_mesh = CylinderMesh.new()
	trunk_mesh.top_radius = 0.30; trunk_mesh.bottom_radius = 0.38; trunk_mesh.height = 3.8; trunk_mesh.radial_segments = 7
	trunk_mesh.material = mats.mat_wood
	var cone_mesh = CylinderMesh.new()
	cone_mesh.top_radius = 0.05; cone_mesh.bottom_radius = 2.4; cone_mesh.height = 3.5; cone_mesh.radial_segments = 7
	cone_mesh.material = mats.foliage_shader_material

	for _i in range(roundi(95.0 * float(map_profile.get("trees", 1.0)))):
		var pos := _find_open_spawn_position(-740.0, -400.0, -560.0, 560.0, 3.0)
		if pos == Vector2.INF:
			continue
		var s := randf_range(0.95, 1.7)
		var ty := get_terrain_height(pos.x, pos.y)
		if ty < WATER_LEVEL + 0.6:
			continue
		var tree := StaticBody3D.new()
		tree.set_script(DestructibleProp)
		tree.position = Vector3(pos.x, ty, pos.y)
		add_child(tree)
		tree.setup_tree(trunk_mesh, cone_mesh, s)

func build_east_flank():
	_reserve_world_object(Vector2(580.0, 0.0), 34.0)
	var ruins_body := StaticBody3D.new()
	add_child(ruins_body)
	var unit_box := BoxMesh.new(); unit_box.size = Vector3.ONE
	var st_ruins := SurfaceTool.new(); st_ruins.begin(Mesh.PRIMITIVE_TRIANGLES)

	for _i in 24:
		var pos := _find_open_spawn_position(410.0, 740.0, -480.0, 480.0, 5.5)
		if pos == Vector2.INF:
			continue
		var ry := get_terrain_height(pos.x, pos.y)
		var size := Vector3(randf_range(5.5, 10.5), randf_range(1.6, 3.0), randf_range(1.2, 2.2))
		var yaw := randf_range(-0.6, 0.6)
		var xf := Transform3D(Basis.from_euler(Vector3(0, yaw, 0)).scaled(size), Vector3(pos.x, ry + size.y * 0.45, pos.y))
		st_ruins.append_from(unit_box, 0, xf)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new(); box.size = size
		col.shape = box
		col.transform = Transform3D(Basis.from_euler(Vector3(0, yaw, 0)), Vector3(pos.x, ry + size.y * 0.45, pos.y))
		ruins_body.add_child(col)

	_commit_batched_boxes(st_ruins, mats.mat_brick, true, 850.0)

func spawn_bunkers(count: int):
	for _i in count:
		var spawn_pos = _find_open_spawn_position(-720.0, 720.0, -520.0, 520.0, 6.5)
		if spawn_pos == Vector2.INF:
			continue
		var bx = spawn_pos.x
		var bz = spawn_pos.y
		if abs(bx) < 220.0 and abs(bz) < 220.0:
			continue
		var by = get_terrain_height(bx, bz)

		var bunker = StaticBody3D.new()
		bunker.position = Vector3(bx, by, bz)
		bunker.rotation.y = atan2(bz, bx) + PI
		bunker_rects.append(Rect2(bx - 4.0, bz - 4.0, 8.0, 8.0))

		var wall_l = GameMaterials.make_box(Vector3(1.2, 2.8, 7.0), mats.mat_concrete)
		wall_l.position = Vector3(-3.2, 1.4, 0)
		bunker.add_child(wall_l)

		var wall_r = GameMaterials.make_box(Vector3(1.2, 2.8, 7.0), mats.mat_concrete)
		wall_r.position = Vector3(3.2, 1.4, 0)
		bunker.add_child(wall_r)

		var wall_b = GameMaterials.make_box(Vector3(7.6, 2.8, 1.2), mats.mat_concrete)
		wall_b.position = Vector3(0, 1.4, 3.0)
		bunker.add_child(wall_b)

		var roof = GameMaterials.make_box(Vector3(8.2, 0.7, 7.8), mats.mat_concrete)
		roof.position = Vector3(0, 3.1, 0)
		bunker.add_child(roof)

		var col = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = Vector3(8.0, 3.5, 7.6)
		col.shape = box
		col.position.y = 1.75
		bunker.add_child(col)
		add_child(bunker)

func spawn_hedgehogs(count: int):
	var beam_mesh = BoxMesh.new()
	beam_mesh.size = Vector3(0.22, 2.6, 0.22)
	beam_mesh.material = mats.mat_gunmetal

	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = beam_mesh
	mm.instance_count = count * 3

	var hh_body = StaticBody3D.new()
	add_child(hh_body)

	var rots = [Vector3(45, 0, 35), Vector3(-45, 60, -35), Vector3(35, -60, 45)]
	var idx = 0
	for _i in count:
		var spawn_pos = _find_open_spawn_position(-680.0, 680.0, -520.0, 520.0, 2.8)
		if spawn_pos == Vector2.INF:
			continue
		var hx = spawn_pos.x
		var hz = spawn_pos.y
		var hy = get_terrain_height(hx, hz)
		var yaw = randf() * TAU
		var base_pos = Vector3(hx, hy + 0.8, hz)

		for r in rots:
			var b = Basis.from_euler(Vector3(deg_to_rad(r.x), yaw + deg_to_rad(r.y), deg_to_rad(r.z)))
			mm.set_instance_transform(idx, Transform3D(b, base_pos))
			idx += 1

		var col = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = Vector3(1.8, 1.8, 1.8)
		col.shape = box
		col.position = base_pos
		hh_body.add_child(col)

	mm.instance_count = idx
	var mmi = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.visibility_range_end = 560.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(mmi)

func _make_organic_boulder_mesh() -> ArrayMesh:
	var sph = SphereMesh.new()
	sph.radius = 1.0
	sph.height = 1.7
	sph.radial_segments = 12
	sph.rings = 7
	var mdt = MeshDataTool.new()
	var arr_mesh = ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sph.get_mesh_arrays())
	mdt.create_from_surface(arr_mesh, 0)
	var n = FastNoiseLite.new()
	n.seed = 99
	n.frequency = 0.7
	for vi in range(mdt.get_vertex_count()):
		var v = mdt.get_vertex(vi)
		var disp = 1.0 + n.get_noise_3dv(v) * 0.35
		mdt.set_vertex(vi, v * disp)
	arr_mesh.clear_surfaces()
	mdt.commit_to_surface(arr_mesh)
	var st = SurfaceTool.new()
	st.create_from(arr_mesh, 0)
	st.generate_normals()
	var out = st.commit()
	out.surface_set_material(0, mats.mat_rock)
	return out

func spawn_obstacles(count: int):
	var rock_count = count / 2
	var barrier_count = count - rock_count

	var rock_mesh = _make_organic_boulder_mesh()
	var mm_rocks = MultiMesh.new()
	mm_rocks.transform_format = MultiMesh.TRANSFORM_3D
	mm_rocks.mesh = rock_mesh
	mm_rocks.instance_count = rock_count

	var barrier_mesh = BoxMesh.new()
	barrier_mesh.size = Vector3(1.0, 1.0, 1.0)
	barrier_mesh.material = mats.mat_concrete
	var mm_barriers = MultiMesh.new()
	mm_barriers.transform_format = MultiMesh.TRANSFORM_3D
	mm_barriers.mesh = barrier_mesh
	mm_barriers.instance_count = barrier_count

	var obs_body = StaticBody3D.new()
	add_child(obs_body)

	var r_idx = 0
	var b_idx = 0
	for _i in count:
		var is_barrier = _i % 2 == 0 and b_idx < barrier_count
		var size := Vector3.ZERO
		var sx := 0.0
		var sy := 0.0
		var sz := 0.0
		var radius: float
		if is_barrier:
			size = Vector3(randf_range(4.0, 7.0), randf_range(1.6, 2.6), randf_range(1.4, 2.2))
			radius = Vector2(size.x, size.z).length() * 0.5
		else:
			sx = randf_range(2.2, 4.2)
			sy = randf_range(1.6, 3.2)
			sz = randf_range(2.2, 4.2)
			radius = max(sx, sz)
		var spawn_pos = _find_open_spawn_position(-780.0, 780.0, -640.0, 640.0, radius)
		if spawn_pos == Vector2.INF:
			continue
		var ox = spawn_pos.x
		var oz = spawn_pos.y
		var oy = get_terrain_height(ox, oz)

		if is_barrier and b_idx < barrier_count:
			var yaw = randf_range(-0.5, 0.5)
			var xf = Transform3D(Basis.from_euler(Vector3(0, yaw, 0)).scaled(size), Vector3(ox, oy + size.y * 0.45, oz))
			mm_barriers.set_instance_transform(b_idx, xf)
			b_idx += 1

			var col = CollisionShape3D.new()
			var box = BoxShape3D.new()
			box.size = size
			col.shape = box
			col.transform = Transform3D(Basis.from_euler(Vector3(0, yaw, 0)), Vector3(ox, oy + size.y * 0.45, oz))
			obs_body.add_child(col)
		else:
			var yaw = randf() * TAU
			var xf = Transform3D(Basis.from_euler(Vector3(0, yaw, 0)).scaled(Vector3(sx, sy, sz)), Vector3(ox, oy + sy * 0.35, oz))
			mm_rocks.set_instance_transform(r_idx, xf)
			r_idx += 1

			var col = CollisionShape3D.new()
			var sph = SphereShape3D.new()
			sph.radius = max(sx, sz) * 0.85
			col.shape = sph
			col.position = Vector3(ox, oy + sy * 0.35, oz)
			obs_body.add_child(col)

	mm_rocks.instance_count = r_idx
	mm_barriers.instance_count = b_idx
	var mmi_r = MultiMeshInstance3D.new()
	mmi_r.multimesh = mm_rocks
	mmi_r.visibility_range_end = 700.0
	mmi_r.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(mmi_r)

	var mmi_b = MultiMeshInstance3D.new()
	mmi_b.multimesh = mm_barriers
	mmi_b.visibility_range_end = 700.0
	mmi_b.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(mmi_b)

func spawn_destructible_trees(count: int):
	var trunk_mesh = CylinderMesh.new()
	trunk_mesh.top_radius = 0.28
	trunk_mesh.bottom_radius = 0.35
	trunk_mesh.height = 3.8
	trunk_mesh.radial_segments = 7
	trunk_mesh.material = mats.mat_wood

	var cone_mesh = CylinderMesh.new()
	cone_mesh.top_radius = 0.04
	cone_mesh.bottom_radius = 2.2
	cone_mesh.height = 3.2
	cone_mesh.radial_segments = 7
	cone_mesh.material = mats.foliage_shader_material

	for _i in count:
		var s = randf_range(0.9, 1.65)
		var spawn_pos = _find_open_spawn_position(-840.0, 840.0, -760.0, 760.0, 2.4 * s)
		if spawn_pos == Vector2.INF:
			continue
		var tx = spawn_pos.x
		var tz = spawn_pos.y
		if abs(tx) < 220.0 and abs(tz) < 220.0:
			continue
		if tx > 380.0 and tx < 760.0 and abs(tz) < 480.0:
			continue
		var ty = get_terrain_height(tx, tz)
		if ty < WATER_LEVEL + 0.6:
			continue
		var tree := StaticBody3D.new()
		tree.set_script(DestructibleProp)
		tree.position = Vector3(tx, ty, tz)
		add_child(tree)
		tree.setup_tree(trunk_mesh, cone_mesh, s)

func build_airfield():
	var af_pos = Vector3(0.0, 0.0, AIRFIELD_CENTER_Z)
	var af_body = StaticBody3D.new()
	af_body.position = af_pos
	add_child(af_body)

	var runway = GameMaterials.make_box(Vector3(42.0, 0.4, AIRFIELD_RUNWAY_LENGTH), mats.mat_asphalt)
	runway.position = Vector3(0.0, 0.2, 0.0)
	af_body.add_child(runway)

	var col = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(50.0, 1.0, AIRFIELD_RUNWAY_LENGTH + 20.0)
	col.shape = box
	col.position = Vector3(0.0, -0.1, 0.0)
	af_body.add_child(col)

	var line_mat = GameMaterials.make_mat(Color(0.88, 0.85, 0.7), 0.7, 0.0)
	var unit_box = BoxMesh.new()
	unit_box.size = Vector3.ONE
	var st_stripes = SurfaceTool.new()
	st_stripes.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(-60, 61):
		_append_box(st_stripes, unit_box, af_pos + Vector3(0.0, 0.22, float(i) * 12.5), Vector3(0.6, 0.44, 6.0))
	_commit_batched_boxes(st_stripes, line_mat)

# Oynanabilir arena için çalışma anı navmesh üretir (45° maks eğim, su ve binalar geçilemez).
func build_navigation_mesh() -> void:
	nav_region = NavigationRegion3D.new()
	nav_region.name = "BattleNavRegion"
	var nav_mesh := NavigationMesh.new()
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.agent_radius = 4.0     # cell_size (2.0) tam katı -> hassasiyet uyarısı yok
	nav_mesh.agent_height = 3.0     # cell_height (0.5) tam katı
	nav_mesh.agent_max_climb = 1.5  # cell_height (0.5) tam katı
	nav_mesh.agent_max_slope = 45.0 # base_tank.gd CLIMB_LIMIT_DEG ile tutarlı
	nav_mesh.cell_size = 2.0
	nav_mesh.cell_height = 0.5
	nav_mesh.filter_baking_aabb = AABB(
		Vector3(-ARENA_HALF_SIZE, WATER_LEVEL + 0.35, -ARENA_HALF_SIZE),
		Vector3(ARENA_HALF_SIZE * 2.0, 120.0, ARENA_HALF_SIZE * 2.0)
	)
	nav_region.navigation_mesh = nav_mesh
	add_child(nav_region)

	var source := NavigationMeshSourceGeometryData3D.new()
	var faces := PackedVector3Array()

	# Arenadaki arazi üçgenlerinden yalnızca su üstündekileri ekle (add_faces ile GPU readback yok).
	var step := 25.0
	var half := ARENA_HALF_SIZE - 8.0
	var grid_n := int(floor((half * 2.0) / step))
	var hs := PackedFloat32Array()
	hs.resize((grid_n + 1) * (grid_n + 1))
	for gz in range(grid_n + 1):
		var wz := -half + float(gz) * step
		for gx in range(grid_n + 1):
			var wx := -half + float(gx) * step
			hs[gz * (grid_n + 1) + gx] = get_terrain_height(wx, wz)

	for gz in range(grid_n):
		var wz0 := -half + float(gz) * step
		var wz1 := wz0 + step
		for gx in range(grid_n):
			var wx0 := -half + float(gx) * step
			var wx1 := wx0 + step
			var h00 := hs[gz * (grid_n + 1) + gx]
			var h10 := hs[gz * (grid_n + 1) + gx + 1]
			var h01 := hs[(gz + 1) * (grid_n + 1) + gx]
			var h11 := hs[(gz + 1) * (grid_n + 1) + gx + 1]
			# Su altındaki kareleri navmesh'ten hariç tut.
			if minf(minf(h00, h10), minf(h01, h11)) < WATER_LEVEL + 0.35:
				continue
			# Bina kaplaması içindeki kareleri hariç tut.
			var cx := (wx0 + wx1) * 0.5
			var cz := (wz0 + wz1) * 0.5
			var in_building := false
			for rect in building_rects:
				if rect.grow(2.2).has_point(Vector2(cx, cz)):
					in_building = true
					break
			if in_building:
				continue
			var p00 := Vector3(wx0, h00, wz0)
			var p10 := Vector3(wx1, h10, wz0)
			var p01 := Vector3(wx0, h01, wz1)
			var p11 := Vector3(wx1, h11, wz1)
			faces.append(p00)
			faces.append(p10)
			faces.append(p11)
			faces.append(p00)
			faces.append(p11)
			faces.append(p01)

	if faces.is_empty():
		return
	source.add_faces(faces, Transform3D.IDENTITY)
	# Binalar yukarıdaki building_rects filtresiyle zaten hariç tutuldu (RenderingServer readback yok).

	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)
	nav_region.navigation_mesh = nav_mesh
	nav_ready = nav_mesh.get_polygon_count() > 0
