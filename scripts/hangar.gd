extends Node3D

const GameMaterials = preload("res://scripts/game_materials.gd")
const TankModel = preload("res://scripts/tank_model.gd")
const VehicleSpecs = preload("res://scripts/vehicle_specs.gd")

const TANK_HANGAR_POS := Vector3(0.0, 0.0, 0.0)
const AIRFIELD_POS := Vector3(680.0, 50.0, -680.0)
const TANK_SLOTS := [Vector3(-11.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), Vector3(11.0, 0.0, 0.0)]

const VEHICLES := {
	"tank": [
		{
			"id": "light",
			"name": "Hafif Tank (M24)",
			"optics": "3.0x - 6.0x",
		},
		{
			"id": "medium",
			"name": "Orta Tank (Panther)",
			"optics": "4.0x - 8.0x",
		},
		{
			"id": "heavy",
			"name": "Ağır Tank (Tiger II)",
			"optics": "5.0x - 10.0x",
		},
	],
	"plane": [
		{
			"id": "fighter",
			"name": "Avcı Uçağı (F-86)",
			"optics": "Reflektör Nişangah",
		},
	],
}

var mats: GameMaterials
var cam: Camera3D

var current_mode := "tank"
var selected_tank_idx := 1 # medium
var selected_plane_idx := 0

var tank_preview_holder: Node3D
var plane_preview_holder: Node3D
var bg_tanks: Array[Dictionary] = []

# Kamera orbit ve geçiş
var orbit_yaw := 0.65
var orbit_pitch := 0.24
var orbit_dist := 11.5
var dragging := false

var cam_transitioning := false
var cam_trans_t := 0.0
var cam_from_pos := Vector3.ZERO
var cam_from_target := Vector3.ZERO
var cam_to_target := Vector3.ZERO
var cam_to_dist := 11.5

# UI
var info_panel: PanelContainer
var info_toggle_btn: Button
var info_open := true
var info_name_lbl: Label
var info_stats_lbl: Label
var cards_hbox: HBoxContainer
var btn_tank_mode: Button
var btn_plane_mode: Button

func _ready():
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	mats = GameMaterials.new()

	_build_environment_ground()
	_build_tank_hangar()
	_build_airfield()

	tank_preview_holder = Node3D.new()
	tank_preview_holder.position = TANK_HANGAR_POS
	add_child(tank_preview_holder)

	plane_preview_holder = Node3D.new()
	plane_preview_holder.position = AIRFIELD_POS
	add_child(plane_preview_holder)

	_spawn_all_tanks()
	_spawn_plane_preview()
	_spawn_trees_and_desert()

	cam = Camera3D.new()
	cam.fov = 50.0
	cam.far = 1400.0
	add_child(cam)
	cam.current = true
	_update_orbit_camera(0.0)

	_build_ui()
	_refresh_ui()

func _build_environment_ground():
	var ground = GameMaterials.make_box(Vector3(2400.0, 1.0, 2400.0), GameMaterials.make_mat(Color(0.24, 0.26, 0.19), 0.95, 0.0))
	ground.position = Vector3(300.0, -0.5, -300.0)
	add_child(ground)

	# Arkada büyük çöl / bozkır alanı ve uzakta karlı dağlar
	var desert = GameMaterials.make_box(Vector3(700.0, 0.2, 420.0), GameMaterials.make_mat(Color(0.46, 0.41, 0.28), 0.95, 0.0))
	desert.position = Vector3(0.0, -0.05, -240.0)
	add_child(desert)

	var mountain_mat = GameMaterials.make_mat(Color(0.38, 0.42, 0.46), 0.92, 0.0)
	var snow_mat = GameMaterials.make_mat(Color(0.88, 0.91, 0.94), 0.85, 0.0)
	for i in range(14):
		var mx = -360.0 + float(i) * 55.0 + randf_range(-12.0, 12.0)
		var mz = -360.0 + randf_range(-35.0, 25.0)
		var mh = randf_range(45.0, 95.0)
		var mr = randf_range(38.0, 62.0)
		var mtn = GameMaterials.make_cone(mr, mh, mountain_mat, 7)
		mtn.position = Vector3(mx, mh * 0.5 - 2.0, mz)
		add_child(mtn)
		var cap = GameMaterials.make_cone(mr * 0.36, mh * 0.36, snow_mat, 7)
		cap.position = Vector3(mx, mh * 0.82 - 2.0, mz)
		add_child(cap)

func _build_tank_hangar():
	var pad = GameMaterials.make_box(Vector3(48.0, 0.2, 36.0), mats.mat_concrete)
	pad.position = TANK_HANGAR_POS + Vector3(0.0, 0.05, 0.0)
	add_child(pad)

	# Arkada büyük hangar binası
	var roof = GameMaterials.make_box(Vector3(44.0, 0.6, 26.0), mats.mat_gunmetal)
	roof.position = TANK_HANGAR_POS + Vector3(0.0, 10.5, -14.0)
	add_child(roof)

	for sx in [-21.0, -7.0, 7.0, 21.0]:
		for sz in [-26.0, -2.0]:
			var pillar = GameMaterials.make_box(Vector3(0.7, 10.5, 0.7), mats.mat_gunmetal)
			pillar.position = TANK_HANGAR_POS + Vector3(sx, 5.25, sz)
			add_child(pillar)

	var back_wall = GameMaterials.make_box(Vector3(43.0, 10.5, 0.7), mats.mat_brick)
	back_wall.position = TANK_HANGAR_POS + Vector3(0.0, 5.25, -26.5)
	add_child(back_wall)

func _build_airfield():
	# Havalimanı platformu ve pist
	var base = GameMaterials.make_box(Vector3(110.0, 12.0, 160.0), mats.mat_concrete)
	base.position = AIRFIELD_POS + Vector3(0.0, -6.0, 0.0)
	add_child(base)

	var runway = GameMaterials.make_box(Vector3(28.0, 0.25, 145.0), mats.mat_asphalt)
	runway.position = AIRFIELD_POS + Vector3(0.0, 0.1, 0.0)
	add_child(runway)

	var line_mat = GameMaterials.make_mat(Color(0.88, 0.85, 0.7), 0.7, 0.0)
	for i in range(-6, 7):
		var stripe = GameMaterials.make_box(Vector3(0.5, 0.28, 5.5), line_mat)
		stripe.position = AIRFIELD_POS + Vector3(0.0, 0.12, float(i) * 11.0)
		add_child(stripe)

	# Kontrol kulesi
	var tower = GameMaterials.make_box(Vector3(6.0, 16.0, 6.0), mats.mat_concrete)
	tower.position = AIRFIELD_POS + Vector3(-24.0, 8.0, -18.0)
	add_child(tower)

	var tower_top = GameMaterials.make_box(Vector3(8.0, 3.2, 8.0), mats.mat_window)
	tower_top.position = AIRFIELD_POS + Vector3(-24.0, 17.5, -18.0)
	add_child(tower_top)

func _spawn_all_tanks():
	for ch in tank_preview_holder.get_children():
		ch.queue_free()

	for i in range(VEHICLES["tank"].size()):
		var dummy = CharacterBody3D.new()
		dummy.position = TANK_SLOTS[i]
		tank_preview_holder.add_child(dummy)
		var tm = TankModel.new()
		var tank_class: String = VEHICLES["tank"][i]["id"]
		var tank_stats: Dictionary = VehicleSpecs.TANKS[tank_class]
		tm.build(dummy, mats, false, tank_class, tank_stats["crew_count"])

func _spawn_trees_and_desert():
	# Etrafa ağaçlar
	for i in range(28):
		var angle = (float(i) / 28.0) * TAU + randf_range(-0.1, 0.1)
		var dist = randf_range(34.0, 68.0)
		var tx = cos(angle) * dist
		var tz = sin(angle) * dist
		if tz < -25.0 and abs(tx) < 35.0:
			continue
		var s = randf_range(0.9, 1.5)
		var trunk = GameMaterials.make_cyl(0.32 * s, 3.6 * s, mats.mat_wood, 6)
		trunk.position = Vector3(tx, 1.8 * s, tz)
		add_child(trunk)
		var crown = GameMaterials.make_cone(2.1 * s, 4.2 * s, mats.mat_foliage, 7)
		crown.position = Vector3(tx, 4.5 * s, tz)
		add_child(crown)

	# Çölde hareket eden göstermelik tanklar
	var classes = ["light", "medium", "heavy"]
	for i in range(3):
		var bot = CharacterBody3D.new()
		var start_x = -80.0 + float(i) * 80.0
		var start_z = -120.0 - float(i) * 35.0
		bot.position = Vector3(start_x, 0.0, start_z)
		bot.rotation.y = deg_to_rad(90.0 if i % 2 == 0 else -90.0)
		add_child(bot)
		var tm = TankModel.new()
		var tank_stats: Dictionary = VehicleSpecs.TANKS[classes[i]]
		tm.build(bot, mats, true, classes[i], tank_stats["crew_count"])
		bg_tanks.append({"node": bot, "model": tm, "dir": 1.0 if i % 2 == 0 else -1.0, "speed": 6.0 + float(i) * 2.0})

func _spawn_plane_preview():
	for ch in plane_preview_holder.get_children():
		ch.queue_free()

	var plane = Node3D.new()
	plane_preview_holder.add_child(plane)

	var body_mat = GameMaterials.make_mat(Color(0.58, 0.62, 0.66), 0.32, 0.78)
	var dark_mat = mats.mat_gunmetal
	var canopy_mat = GameMaterials.make_mat(Color(0.12, 0.22, 0.30), 0.1, 0.85)

	# Gövde
	var fuselage = GameMaterials.make_cyl(0.65, 8.5, body_mat, 14)
	fuselage.rotation.x = deg_to_rad(90)
	fuselage.position = Vector3(0, 1.35, 0)
	plane.add_child(fuselage)

	# Burun
	var nose = GameMaterials.make_cone(0.65, 2.2, body_mat, 14)
	nose.rotation.x = deg_to_rad(-90)
	nose.position = Vector3(0, 1.35, -5.35)
	plane.add_child(nose)

	# Kokpit camı
	var canopy = GameMaterials.make_capsule(0.45, 2.4, canopy_mat, 10, 6)
	canopy.rotation.x = deg_to_rad(90)
	canopy.position = Vector3(0, 1.95, -1.6)
	plane.add_child(canopy)

	# Ana kanatlar
	var wing = GameMaterials.make_box(Vector3(10.5, 0.16, 2.1), body_mat)
	wing.position = Vector3(0, 1.25, -0.3)
	plane.add_child(wing)

	# Kuyruk kanatları
	var h_stab = GameMaterials.make_box(Vector3(3.8, 0.12, 1.1), body_mat)
	h_stab.position = Vector3(0, 1.45, 3.6)
	plane.add_child(h_stab)

	var v_stab = GameMaterials.make_box(Vector3(0.14, 2.1, 1.4), body_mat)
	v_stab.position = Vector3(0, 2.4, 3.5)
	plane.add_child(v_stab)

	# İniş takımları
	for pos in [Vector3(0, 0.65, -3.2), Vector3(-1.4, 0.65, 0.6), Vector3(1.4, 0.65, 0.6)]:
		var strut = GameMaterials.make_cyl(0.06, 0.9, dark_mat, 8)
		strut.position = pos
		plane.add_child(strut)
		var wheel = GameMaterials.make_cyl(0.28, 0.18, mats.mat_track, 10)
		wheel.rotation.z = deg_to_rad(90)
		wheel.position = pos - Vector3(0, 0.4, 0)
		plane.add_child(wheel)

func _input(event):
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			orbit_dist = clamp(orbit_dist - 1.0, 7.0, 22.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			orbit_dist = clamp(orbit_dist + 1.0, 7.0, 22.0)
	elif event is InputEventMouseMotion and dragging and not cam_transitioning:
		orbit_yaw -= event.relative.x * 0.006
		orbit_pitch = clamp(orbit_pitch + event.relative.y * 0.005, 0.08, 0.85)

func _process(delta):
	for bt in bg_tanks:
		var n: CharacterBody3D = bt["node"]
		var spd: float = bt["speed"]
		n.position.x += bt["dir"] * spd * delta
		bt["model"].spin_wheels(spd, spd, delta)
		if abs(n.position.x) > 130.0:
			bt["dir"] *= -1.0
			n.rotation.y = deg_to_rad(90.0 if bt["dir"] > 0.0 else -90.0)

	if cam_transitioning:
		cam_trans_t = min(1.0, cam_trans_t + delta * 0.45)
		var t = cam_trans_t * cam_trans_t * (3.0 - 2.0 * cam_trans_t)
		var end_offset = _get_orbit_offset(cam_to_dist)
		var end_pos = cam_to_target + end_offset
		# Hangardan uzaklaşıp yukarı çıkarak havalimanına yukarıdan aşağıya yaklaşma yayı
		var arc_height = sin(t * PI) * 58.0
		var cur_pos = cam_from_pos.lerp(end_pos, t) + Vector3(0.0, arc_height, 0.0)
		var cur_target = cam_from_target.lerp(cam_to_target, t)
		cam.global_position = cur_pos
		cam.look_at(cur_target, Vector3.UP)
		if cam_trans_t >= 1.0:
			cam_transitioning = false
	else:
		if not dragging:
			orbit_yaw += delta * 0.12
		_update_orbit_camera(delta)

func _get_orbit_offset(dist: float) -> Vector3:
	var h_dist = cos(orbit_pitch) * dist
	var v_dist = sin(orbit_pitch) * dist
	return Vector3(sin(orbit_yaw) * h_dist, v_dist + 1.8, cos(orbit_yaw) * h_dist)

func _update_orbit_camera(_delta: float):
	var target = ((TANK_HANGAR_POS + TANK_SLOTS[selected_tank_idx]) if current_mode == "tank" else AIRFIELD_POS) + Vector3(0.0, 1.3, 0.0)
	cam.global_position = target + _get_orbit_offset(orbit_dist)
	cam.look_at(target, Vector3.UP)

func _switch_mode(new_mode: String):
	if new_mode == current_mode:
		return
	cam_from_pos = cam.global_position
	cam_from_target = ((TANK_HANGAR_POS + TANK_SLOTS[selected_tank_idx]) if current_mode == "tank" else AIRFIELD_POS) + Vector3(0.0, 1.3, 0.0)
	current_mode = new_mode
	cam_to_target = ((TANK_HANGAR_POS + TANK_SLOTS[selected_tank_idx]) if current_mode == "tank" else AIRFIELD_POS) + Vector3(0.0, 1.3, 0.0)
	cam_to_dist = 11.5 if current_mode == "tank" else 13.5
	orbit_dist = cam_to_dist
	cam_trans_t = 0.0
	cam_transitioning = true
	_refresh_ui()

func _build_ui():
	var ui = CanvasLayer.new()
	add_child(ui)

	# En üstte kırmızı üzerine beyaz yazı SAVAŞA butonu
	var battle_btn = Button.new()
	battle_btn.text = "SAVAŞA"
	battle_btn.set_anchors_preset(Control.PRESET_CENTER_TOP)
	battle_btn.grow_horizontal = Control.GROW_DIRECTION_BOTH
	battle_btn.offset_top = 14
	battle_btn.custom_minimum_size = Vector2(220, 48)
	var b_sb = StyleBoxFlat.new()
	b_sb.bg_color = Color(0.75, 0.12, 0.12, 0.96)
	b_sb.border_color = Color(0.95, 0.35, 0.30, 0.9)
	b_sb.set_border_width_all(2)
	b_sb.set_corner_radius_all(4)
	battle_btn.add_theme_stylebox_override("normal", b_sb)
	var b_hover = b_sb.duplicate()
	b_hover.bg_color = Color(0.88, 0.18, 0.18, 1.0)
	battle_btn.add_theme_stylebox_override("hover", b_hover)
	battle_btn.add_theme_color_override("font_color", Color.WHITE)
	battle_btn.add_theme_font_size_override("font_size", 22)
	battle_btn.pressed.connect(_on_battle_pressed)
	ui.add_child(battle_btn)

	# Solda açılıp kapanabilen bilgilendirme arayüzü
	var left_wrap = HBoxContainer.new()
	left_wrap.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	left_wrap.grow_vertical = Control.GROW_DIRECTION_BOTH
	left_wrap.offset_left = 14
	left_wrap.add_theme_constant_override("separation", 4)
	ui.add_child(left_wrap)

	info_panel = PanelContainer.new()
	info_panel.custom_minimum_size = Vector2(265, 210)
	var p_sb = StyleBoxFlat.new()
	p_sb.bg_color = Color(0.06, 0.08, 0.10, 0.86)
	p_sb.border_color = Color(0.35, 0.40, 0.45, 0.8)
	p_sb.set_border_width_all(1)
	p_sb.set_corner_radius_all(4)
	p_sb.set_content_margin_all(12)
	info_panel.add_theme_stylebox_override("panel", p_sb)
	left_wrap.add_child(info_panel)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	info_panel.add_child(vbox)

	info_name_lbl = Label.new()
	info_name_lbl.add_theme_font_size_override("font_size", 18)
	info_name_lbl.add_theme_color_override("font_color", Color(0.98, 0.85, 0.35))
	vbox.add_child(info_name_lbl)

	info_stats_lbl = Label.new()
	info_stats_lbl.add_theme_font_size_override("font_size", 14)
	info_stats_lbl.add_theme_color_override("font_color", Color(0.88, 0.90, 0.92))
	vbox.add_child(info_stats_lbl)

	info_toggle_btn = Button.new()
	info_toggle_btn.text = "◀"
	info_toggle_btn.custom_minimum_size = Vector2(28, 60)
	info_toggle_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info_toggle_btn.pressed.connect(func():
		info_open = not info_open
		info_panel.visible = info_open
		info_toggle_btn.text = "◀" if info_open else "▶"
	)
	left_wrap.add_child(info_toggle_btn)

	# Alt bar: Tank / Uçak geçişi ve araç kartları
	var bottom_bar = VBoxContainer.new()
	bottom_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom_bar.offset_left = 20
	bottom_bar.offset_right = -20
	bottom_bar.offset_top = -145
	bottom_bar.offset_bottom = -28
	bottom_bar.add_theme_constant_override("separation", 8)
	ui.add_child(bottom_bar)

	var mode_row = HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	bottom_bar.add_child(mode_row)

	btn_tank_mode = Button.new()
	btn_tank_mode.text = "TANK"
	btn_tank_mode.custom_minimum_size = Vector2(100, 32)
	btn_tank_mode.pressed.connect(func(): _switch_mode("tank"))
	mode_row.add_child(btn_tank_mode)

	btn_plane_mode = Button.new()
	btn_plane_mode.text = "UÇAK"
	btn_plane_mode.custom_minimum_size = Vector2(100, 32)
	btn_plane_mode.pressed.connect(func(): _switch_mode("plane"))
	mode_row.add_child(btn_plane_mode)

	cards_hbox = HBoxContainer.new()
	cards_hbox.add_theme_constant_override("separation", 10)
	bottom_bar.add_child(cards_hbox)

func _refresh_ui():
	var list: Array = VEHICLES[current_mode]
	var sel_idx := selected_tank_idx if current_mode == "tank" else selected_plane_idx
	var v: Dictionary = list[sel_idx]
	var max_speed_text: String
	var forward_speed_text: String
	var reverse_speed_text: String
	var reload_text: String
	if current_mode == "tank":
		var tank_stats: Dictionary = VehicleSpecs.TANKS[v["id"]]
		var forward_kmh := int(round(tank_stats["forward_speed_mps"] * 3.6))
		var reverse_kmh := int(round(tank_stats["reverse_speed_mps"] * 3.6))
		max_speed_text = "%d km/h" % forward_kmh
		forward_speed_text = max_speed_text
		reverse_speed_text = "%d km/h" % reverse_kmh
		reload_text = "%.1f sn" % tank_stats["reload_time"]
	else:
		max_speed_text = "%d km/h" % int(round(VehicleSpecs.PLANE["max_speed_mps"] * 3.6))
		forward_speed_text = max_speed_text
		reverse_speed_text = "-"
		reload_text = "%.2f sn (20mm)" % VehicleSpecs.PLANE["gun_reload_time"]

	info_name_lbl.text = v["name"]
	info_stats_lbl.text = "Maksimum Hız: %s\nİleri Hız: %s\nGeri Hız: %s\nYükleme Süresi: %s\nOptikler: %s" % [
		max_speed_text,
		forward_speed_text,
		reverse_speed_text,
		reload_text,
		v["optics"],
	]

	for ch in cards_hbox.get_children():
		ch.queue_free()

	for i in range(list.size()):
		var item: Dictionary = list[i]
		var card = Button.new()
		card.text = item["name"]
		card.custom_minimum_size = Vector2(190, 56)
		var c_sb = StyleBoxFlat.new()
		c_sb.bg_color = Color(0.14, 0.18, 0.22, 0.92) if i == sel_idx else Color(0.07, 0.09, 0.11, 0.85)
		c_sb.border_color = Color(0.95, 0.78, 0.25) if i == sel_idx else Color(0.32, 0.36, 0.40)
		c_sb.set_border_width_all(2 if i == sel_idx else 1)
		c_sb.set_corner_radius_all(4)
		card.add_theme_stylebox_override("normal", c_sb)
		card.add_theme_color_override("font_color", Color.WHITE)
		var idx := i
		card.pressed.connect(func():
			if current_mode == "tank":
				selected_tank_idx = idx
			else:
				selected_plane_idx = idx
			_refresh_ui()
		)
		cards_hbox.add_child(card)

func _on_battle_pressed():
	get_tree().root.set_meta("selected_vehicle_mode", current_mode)
	if current_mode == "tank":
		get_tree().root.set_meta("selected_tank_class", VEHICLES["tank"][selected_tank_idx]["id"])
	else:
		get_tree().root.set_meta("selected_plane_id", VEHICLES["plane"][selected_plane_idx]["id"])
	get_tree().change_scene_to_file("res://scenes/main.tscn")
