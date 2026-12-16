extends Node3D

const GameMaterials = preload("res://scripts/game_materials.gd")
const EnemyTank = preload("res://scripts/enemy_tank.gd")
const EnemyPlane = preload("res://scripts/enemy_plane.gd")
const BattleManager = preload("res://scripts/battle_manager.gd")
const DestructibleProp = preload("res://scripts/destructible_prop.gd")

const ARENA_HALF_SIZE = 900.0
const TERRAIN_HALF_SIZE = 4000.0
const TERRAIN_RESOLUTION = 320
const AIRFIELD_CENTER_Z := -2100.0
const AIRFIELD_RUNWAY_LENGTH := 1500.0
const AIRFIELD_SPAWN_POSITION := Vector3(0.0, 0.52, -2770.0)
const AIR_SPAWN_POSITION := Vector3(0.0, 450.0, -1400.0)

const ALLY_SPAWNS := [
	Vector3(-340.0, 0.0, 720.0),
	Vector3(340.0, 0.0, 720.0),
]
const ENEMY_SPAWNS := [
	Vector3(-340.0, 0.0, -720.0),
	Vector3(340.0, 0.0, -720.0),
]

var mats: GameMaterials
var terrain_noise: FastNoiseLite
var building_rects: Array[Rect2] = []
var bunker_rects: Array[Rect2] = []
var occupied_spawn_zones: Array[Dictionary] = []
var minimap_terrain_tex: ImageTexture
var _pause_overlay: Control
var _is_paused := false
var battle_manager: BattleManager

func _ready():
	mats = GameMaterials.new()
	terrain_noise = FastNoiseLite.new()
	terrain_noise.seed = 42
	terrain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	terrain_noise.frequency = 0.0055
	terrain_noise.fractal_octaves = 4

	build_terrain()
	build_minimap_texture()
	build_streets()
	build_city_blocks()
	build_arena_bounds()
	build_west_flank()
	build_east_flank()
	build_city_props_and_covers()
	spawn_bunkers(10)
	spawn_hedgehogs(30)
	spawn_obstacles(56)
	spawn_destructible_trees(140)
	build_airfield()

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
	title.text = "DURAKLATILDI"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.98, 0.85, 0.35))
	vbox.add_child(title)

	var btn_resume = Button.new()
	btn_resume.text = "DEVAM ET"
	btn_resume.custom_minimum_size = Vector2(220, 42)
	btn_resume.pressed.connect(_toggle_pause)
	vbox.add_child(btn_resume)

	var btn_restart = Button.new()
	btn_restart.text = "YENİDEN BAŞLAT"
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
	btn_hangar.text = "HANGARA DÖN"
	btn_hangar.custom_minimum_size = Vector2(220, 42)
	btn_hangar.pressed.connect(func():
		Engine.time_scale = 1.0
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://scenes/hangar.tscn")
	)
	vbox.add_child(btn_hangar)

	var btn_quit = Button.new()
	btn_quit.text = "ÇIKIŞ"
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
	spawn_enemy_planes(2)

func spawn_bot_tank(team := "enemy", index_hint := -1):
	var classes := ["light", "medium", "heavy", "medium", "light", "heavy"]
	var idx := index_hint if index_hint >= 0 else randi()
	var tank_cls: String = classes[idx % classes.size()]
	var team_sign := 1 if team == "ally" else -1
	var spawn_pt := find_safe_tank_spawn(team_sign)
	var bot := CharacterBody3D.new()
	bot.set_script(EnemyTank)
	bot.setup(mats, self, tank_cls, team, idx)
	bot.position = spawn_pt
	bot.rotation.y = 0.0 if team == "ally" else PI
	add_child(bot)
	if battle_manager != null:
		battle_manager.register_bot(bot, team, tank_cls)

func spawn_enemy_planes(count: int):
	for i in range(count):
		var phase = TAU * float(i) / float(max(count, 1))
		var orbit_radius = randf_range(320.0, 460.0)
		var orbit_height = randf_range(170.0, 250.0)
		var plane = CharacterBody3D.new()
		plane.set_script(EnemyPlane)
		plane.position = Vector3(cos(phase) * orbit_radius, orbit_height, sin(phase) * orbit_radius)
		var tangent = Vector3(-sin(phase), 0.0, cos(phase))
		plane.rotation.y = atan2(-tangent.x, -tangent.z)
		add_child(plane)
		plane.setup(mats, self, phase, orbit_radius, orbit_height)
		if battle_manager != null:
			battle_manager.register_enemy_plane(plane)

func _can_place_world_object(pos: Vector2, radius: float) -> bool:
	if abs(pos.x) + radius > ARENA_HALF_SIZE - 8.0 or abs(pos.y) + radius > ARENA_HALF_SIZE - 8.0:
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

func get_terrain_height(x: float, z: float) -> float:
	var box_dist = max(abs(x), abs(z))
	var city_blend = clamp((box_dist - 210.0) / 70.0, 0.0, 1.0)
	city_blend = city_blend * city_blend * (3.0 - 2.0 * city_blend)

	var h = (terrain_noise.get_noise_2d(x, z) + 0.35) * 18.0
	var outer_ridge = clamp((box_dist - 700.0) / 160.0, 0.0, 1.0) * 18.0

	var west_mask := clampf(1.0 - absf(x + 580.0) / 180.0, 0.0, 1.0)
	var west_hills := west_mask * (4.0 + sin(z * 0.016) * 3.5 + cos(x * 0.022) * 2.5)

	var east_mask := clampf(1.0 - absf(x - 580.0) / 180.0, 0.0, 1.0)
	var east_ridge_n := exp(-pow((z + 320.0) / 120.0, 2.0)) * 16.0
	var east_ridge_s := exp(-pow((z - 320.0) / 120.0, 2.0)) * 16.0
	var east_bowl := east_mask * (east_ridge_n + east_ridge_s)

	var terrain_height = max(0.0, h + outer_ridge + west_hills) * city_blend + east_bowl

	for sp_arr in [ALLY_SPAWNS, ENEMY_SPAWNS]:
		for sp in sp_arr:
			var d_sp := Vector2(x - sp.x, z - sp.z).length()
			if d_sp < 65.0:
				var flat_t := clampf((d_sp - 32.0) / 33.0, 0.0, 1.0)
				terrain_height = lerpf(5.0, terrain_height, flat_t * flat_t * (3.0 - 2.0 * flat_t))

	var airport_x_blend = clamp((abs(x) - 60.0) / 100.0, 0.0, 1.0)
	airport_x_blend = airport_x_blend * airport_x_blend * (3.0 - 2.0 * airport_x_blend)
	var airport_z_blend = clamp((abs(z - AIRFIELD_CENTER_Z) - AIRFIELD_RUNWAY_LENGTH * 0.5 - 100.0) / 250.0, 0.0, 1.0)
	airport_z_blend = airport_z_blend * airport_z_blend * (3.0 - 2.0 * airport_z_blend)
	var runway_flatten = (1.0 - airport_x_blend) * (1.0 - airport_z_blend)
	return terrain_height * (1.0 - runway_flatten)

func build_minimap_texture():
	var s = 256
	var img = Image.create(s, s, false, Image.FORMAT_RGBA8)
	for py in range(s):
		for px in range(s):
			var wx = (float(px) / (s - 1) * 2.0 - 1.0) * ARENA_HALF_SIZE
			var wz = (float(py) / (s - 1) * 2.0 - 1.0) * ARENA_HALF_SIZE
			var h = get_terrain_height(wx, wz)
			var h_right = get_terrain_height(wx + 6.0, wz)
			var h_down = get_terrain_height(wx, wz + 6.0)
			var shade = clamp((h_right - h) * 0.07 + (h_down - h) * 0.05, -0.20, 0.20)
			var elev_t = clamp(h / 28.0, 0.0, 1.0)
			var col = Color(0.18, 0.25, 0.14).lerp(Color(0.32, 0.36, 0.22), elev_t)
			col.r = clamp(col.r + shade, 0.05, 0.65)
			col.g = clamp(col.g + shade, 0.08, 0.68)
			col.b = clamp(col.b + shade * 0.7, 0.04, 0.55)
			img.set_pixel(px, py, col)
	minimap_terrain_tex = ImageTexture.create_from_image(img)

func build_terrain():
	var res = TERRAIN_RESOLUTION
	var size = TERRAIN_HALF_SIZE * 2.0
	var step = size / float(res)
	var half = TERRAIN_HALF_SIZE

	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var heights := PackedFloat32Array()
	heights.resize((res + 1) * (res + 1))
	for gz in range(res + 1):
		for gx in range(res + 1):
			heights[gz * (res + 1) + gx] = get_terrain_height(-half + gx * step, -half + gz * step)

	for gz in range(res):
		for gx in range(res):
			var x0 = -half + gx * step
			var x1 = x0 + step
			var z0 = -half + gz * step
			var z1 = z0 + step

			var p00 = Vector3(x0, heights[gz * (res + 1) + gx], z0)
			var p10 = Vector3(x1, heights[gz * (res + 1) + gx + 1], z0)
			var p01 = Vector3(x0, heights[(gz + 1) * (res + 1) + gx], z1)
			var p11 = Vector3(x1, heights[(gz + 1) * (res + 1) + gx + 1], z1)

			var uv00 = Vector2(float(gx) / res, float(gz) / res) * 56.0
			var uv10 = Vector2(float(gx + 1) / res, float(gz) / res) * 56.0
			var uv01 = Vector2(float(gx) / res, float(gz + 1) / res) * 56.0
			var uv11 = Vector2(float(gx + 1) / res, float(gz + 1) / res) * 56.0

			st.set_uv(uv00); st.add_vertex(p00)
			st.set_uv(uv10); st.add_vertex(p10)
			st.set_uv(uv11); st.add_vertex(p11)

			st.set_uv(uv00); st.add_vertex(p00)
			st.set_uv(uv11); st.add_vertex(p11)
			st.set_uv(uv01); st.add_vertex(p01)

	st.generate_normals()
	var terrain_mesh = st.commit()

	var ground = StaticBody3D.new()
	var gm = MeshInstance3D.new()
	gm.mesh = terrain_mesh
	gm.material_override = mats.terrain_shader_material
	ground.add_child(gm)

	var gc = CollisionShape3D.new()
	gc.shape = terrain_mesh.create_trimesh_shape()
	ground.add_child(gc)
	add_child(ground)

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

func build_streets():
	var unit_box = BoxMesh.new()
	unit_box.size = Vector3.ONE

	var st_asphalt = SurfaceTool.new()
	st_asphalt.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_lines = SurfaceTool.new()
	st_lines.begin(Mesh.PRIMITIVE_TRIANGLES)

	var street_len = 380.0
	for off in [-100.0, 0.0, 100.0]:
		var w = 22.0 if off == 0.0 else 15.0
		_append_box(st_asphalt, unit_box, Vector3(off, 0.04, 0.0), Vector3(w, 0.08, street_len))
		_append_box(st_asphalt, unit_box, Vector3(0.0, 0.045, off), Vector3(street_len, 0.08, w))

		for d in range(-182, 186, 14):
			if abs(d) < 38 or abs(abs(d) - 100) < 10:
				continue
			_append_box(st_lines, unit_box, Vector3(off, 0.09, float(d)), Vector3(0.32, 0.02, 5.5))
			_append_box(st_lines, unit_box, Vector3(float(d), 0.095, off), Vector3(5.5, 0.02, 0.32))

	_append_box(st_asphalt, unit_box, Vector3(0.0, 0.05, 0.0), Vector3(72.0, 0.08, 72.0))

	_commit_batched_boxes(st_asphalt, mats.mat_asphalt, false)
	_commit_batched_boxes(st_lines, GameMaterials.make_mat(Color(0.75, 0.72, 0.55), 0.8, 0.05), false)

func build_city_blocks():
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

	var buildings_body = StaticBody3D.new()
	add_child(buildings_body)

	var block_centers = [-145.0, -50.0, 50.0, 145.0]
	for bz in block_centers:
		for bx in block_centers:
			var count = 2 if abs(bx) < 80.0 and abs(bz) < 80.0 else 3
			for i in count:
				var px = bx + randf_range(-16.0, 16.0)
				var pz = bz + randf_range(-16.0, 16.0)
				if Vector2(px, pz).length() < 48.0:
					continue
				if abs(px) < 19.0 or abs(pz) < 19.0 or abs(abs(px) - 100.0) < 15.0 or abs(abs(pz) - 100.0) < 15.0:
					continue

				var floors = randi_range(3, 7)
				var w = randf_range(12.0, 18.0)
				var d = randf_range(12.0, 18.0)
				var floor_h = 3.4
				var total_h = floors * floor_h

				building_rects.append(Rect2(px - w * 0.5, pz - d * 0.5, w, d))

				var wall_st = st_conc if randf() < 0.6 else st_brick
				_append_box(wall_st, unit_box, Vector3(px, total_h * 0.5, pz), Vector3(w, total_h, d))
				_append_box(st_conc, unit_box, Vector3(px, total_h + 0.25, pz), Vector3(w + 0.5, 0.55, d + 0.5))
				_append_box(st_hvac, unit_box, Vector3(px + randf_range(-w * 0.15, w * 0.15), total_h + 1.1, pz + randf_range(-d * 0.15, d * 0.15)), Vector3(w * 0.3, 1.4, d * 0.3))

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

	for _i in 95:
		var pos := _find_open_spawn_position(-740.0, -400.0, -560.0, 560.0, 3.0)
		if pos == Vector2.INF:
			continue
		var s := randf_range(0.95, 1.7)
		var ty := get_terrain_height(pos.x, pos.y)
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
		wall.add_child(GameMaterials.make_box(wd[1], mats.mat_concrete))
		var col = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = wd[1]
		col.shape = box
		wall.add_child(col)
		add_child(wall)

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
