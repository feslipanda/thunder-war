extends CanvasLayer

signal deploy_requested(mode: String, tank_class: String, spawn_choice: int, loadout: String)
signal restart_requested
signal hangar_requested

var ally_bar: ProgressBar
var enemy_bar: ProgressBar
var ally_lbl: Label
var enemy_lbl: Label
var timer_lbl: Label
var sp_lbl: Label
var zone_badges: Array[PanelContainer] = []
var zone_fill_bars: Array[ColorRect] = []
var zone_labels: Array[Label] = []

var cap_ring_widget: CapProgressWidget
var death_banner_lbl: Label

var kill_feed_vbox: VBoxContainer
var _kill_entries: Array[Dictionary] = []

var deploy_overlay: ColorRect
var deploy_map: TacticalMapWidget
var deploy_sp_lbl: Label
var deploy_ticket_lbl: Label
var deploy_spawn_hint_lbl: Label
var deploy_cards: Dictionary = {}
var deploy_enter_btn: Button
var _selected_card_key := "medium"
var _selected_spawn_idx := 0
var _selected_air_spawn := 1 # 0: runway, 1: air spawn
var _current_sp := 450
var _current_costs: Dictionary = {}

var scoreboard_overlay: ColorRect
var sb_ally_vbox: VBoxContainer
var sb_enemy_vbox: VBoxContainer

var end_overlay: ColorRect
var end_title_lbl: Label
var end_sub_lbl: Label
var end_stats_lbl: Label

class CapProgressWidget extends Control:
	var active := false
	var zone_name := "B"
	var progress := 0.0
	var contested := false
	var pulse_t := 0.0

	func _draw():
		if not active:
			return
		var c := Vector2(size.x * 0.5, 42.0)
		var r := 24.0
		draw_circle(c, r, Color(0.04, 0.06, 0.08, 0.72))
		draw_arc(c, r, 0.0, TAU, 36, Color(0.35, 0.38, 0.42, 0.85), 3.5, true)
		var fill_col := Color(0.28, 0.72, 1.0, 0.96) if progress >= 0.0 else Color(0.95, 0.30, 0.25, 0.96)
		if contested:
			var a := 0.55 + 0.45 * sin(pulse_t * 8.0)
			fill_col = Color(1.0, 0.72, 0.20, a)
		var frac := clampf(absf(progress), 0.0, 1.0)
		if frac > 0.005:
			draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * frac, 40, fill_col, 4.0, true)

		var font := ThemeDB.fallback_font
		draw_string(font, c + Vector2(-6, 6), zone_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
		var pct := int(round(frac * 100.0))
		var txt := ("%s NOKTASI ÇEKİŞMELİ!" % zone_name) if contested else ("%s NOKTASI ELE GEÇİRİLİYOR — %%%d" % [zone_name, pct])
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string(font, Vector2((size.x - tw) * 0.5 + 1.0, 86.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0, 0, 0, 0.9))
		draw_string(font, Vector2((size.x - tw) * 0.5, 85.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, fill_col)

class TacticalMapWidget extends Control:
	signal spawn_selected(idx: int)
	var arena_half := 900.0
	var terrain_tex: Texture2D = null
	var building_rects: Array[Rect2] = []
	var capture_zones: Array = []
	var ally_positions: Array[Vector3] = []
	var ally_spawns: Array = []
	var enemy_spawns: Array = []
	var selected_spawn_idx := 0
	var is_plane_mode := false

	func _to_map(wx: float, wz: float) -> Vector2:
		var nx := (wx + arena_half) / (arena_half * 2.0)
		var nz := (wz + arena_half) / (arena_half * 2.0)
		return Vector2(nx * size.x, nz * size.y)

	func _gui_input(event: InputEvent):
		if is_plane_mode:
			return
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var best_idx := 0
			var best_d := 999999.0
			for i in range(ally_spawns.size()):
				var sp: Vector3 = ally_spawns[i]
				var p := _to_map(sp.x, sp.z)
				var d: float = (event as InputEventMouseButton).position.distance_to(p)
				if d < best_d:
					best_d = d
					best_idx = i
			if best_d < 48.0:
				selected_spawn_idx = best_idx
				spawn_selected.emit(best_idx)
				queue_redraw()

	func _draw():
		if terrain_tex != null:
			draw_texture_rect(terrain_tex, Rect2(Vector2.ZERO, size), false)
		else:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.22, 0.13, 0.95))

		var street_col := Color(0.18, 0.19, 0.20, 0.95)
		for off in [-100.0, 0.0, 100.0]:
			var w := (22.0 if off == 0.0 else 15.0) / (arena_half * 2.0) * size.x
			var p1 := _to_map(off, -190.0)
			var p2 := _to_map(off, 190.0)
			draw_rect(Rect2(p1.x - w * 0.5, p1.y, w, p2.y - p1.y), street_col)
			var p3 := _to_map(-190.0, off)
			var p4 := _to_map(190.0, off)
			draw_rect(Rect2(p3.x, p3.y - w * 0.5, p4.x - p3.x, w), street_col)
		var square_tl := _to_map(-36.0, -36.0)
		var square_br := _to_map(36.0, 36.0)
		draw_rect(Rect2(square_tl, square_br - square_tl), street_col)

		for r in building_rects:
			var tl := _to_map(r.position.x, r.position.y)
			var br := _to_map(r.end.x, r.end.y)
			draw_rect(Rect2(tl, br - tl), Color(0.45, 0.46, 0.48, 0.92))

		var font := ThemeDB.fallback_font
		for z in capture_zones:
			var zp := _to_map(z["pos"].x, z["pos"].z)
			var zr := float(z["radius"]) / (arena_half * 2.0) * size.x
			var o: int = int(z["owner"])
			var col := Color(0.30, 0.70, 1.0) if o > 0 else (Color(1.0, 0.30, 0.25) if o < 0 else Color(0.92, 0.94, 0.96))
			draw_circle(zp, maxf(zr, 10.0), Color(col.r, col.g, col.b, 0.22))
			draw_arc(zp, maxf(zr, 10.0), 0.0, TAU, 24, col, 2.0)
			draw_string(font, zp + Vector2(-5, 5), str(z["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)

		for ap in ally_positions:
			draw_circle(_to_map(ap.x, ap.z), 4.0, Color(0.35, 0.78, 1.0))

		for sp in enemy_spawns:
			var ep := _to_map(sp.x, sp.z)
			draw_circle(ep, 7.0, Color(0.92, 0.24, 0.20, 0.88))

		if not is_plane_mode:
			for i in range(ally_spawns.size()):
				var sp: Vector3 = ally_spawns[i]
				var p := _to_map(sp.x, sp.z)
				var sel := (i == selected_spawn_idx)
				draw_circle(p, 11.0 if sel else 8.0, Color(0.22, 0.65, 1.0, 0.95) if sel else Color(0.22, 0.52, 0.85, 0.75))
				if sel:
					draw_arc(p, 15.0, 0.0, TAU, 24, Color(1.0, 0.90, 0.30), 2.5)
				var lbl := "G-Batı" if i == 0 else "G-Doğu"
				draw_string(font, p + Vector2(-20, -16), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

		draw_rect(Rect2(Vector2.ZERO, size), Color(0.42, 0.48, 0.42, 0.9), false, 2.0)

func _ready():
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_top_ticket_hud()
	_build_cap_ring_and_death_banner()
	_build_kill_feed()
	_build_deploy_menu()
	_build_scoreboard()
	_build_end_screen()

func _process(delta: float):
	if cap_ring_widget != null and cap_ring_widget.active:
		cap_ring_widget.pulse_t += delta
		if cap_ring_widget.contested:
			cap_ring_widget.queue_redraw()

	for i in range(_kill_entries.size() - 1, -1, -1):
		var entry: Dictionary = _kill_entries[i]
		entry["time"] -= delta
		var rtl: RichTextLabel = entry["node"]
		if entry["time"] <= 0.0:
			if is_instance_valid(rtl):
				rtl.queue_free()
			_kill_entries.remove_at(i)
		elif entry["time"] < 1.2 and is_instance_valid(rtl):
			rtl.modulate.a = clampf(entry["time"] / 1.2, 0.0, 1.0)

func _build_top_ticket_hud():
	var top_wrap = VBoxContainer.new()
	top_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_wrap.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_wrap.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top_wrap.offset_top = 8
	top_wrap.add_theme_constant_override("separation", 3)
	add_child(top_wrap)

	var ticket_row = HBoxContainer.new()
	ticket_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ticket_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ticket_row.add_theme_constant_override("separation", 10)
	top_wrap.add_child(ticket_row)

	ally_lbl = Label.new()
	ally_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ally_lbl.text = "10000"
	ally_lbl.add_theme_font_size_override("font_size", 16)
	ally_lbl.add_theme_color_override("font_color", Color(0.35, 0.72, 1.0))
	ticket_row.add_child(ally_lbl)

	ally_bar = ProgressBar.new()
	ally_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ally_bar.custom_minimum_size = Vector2(200, 14)
	ally_bar.max_value = 10000.0
	ally_bar.value = 10000.0
	ally_bar.show_percentage = false
	ally_bar.fill_mode = ProgressBar.FILL_END_TO_BEGIN
	var a_fill = StyleBoxFlat.new()
	a_fill.bg_color = Color(0.22, 0.58, 0.95, 0.94)
	ally_bar.add_theme_stylebox_override("fill", a_fill)
	ticket_row.add_child(ally_bar)

	var zones_row = HBoxContainer.new()
	zones_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zones_row.alignment = BoxContainer.ALIGNMENT_CENTER
	zones_row.add_theme_constant_override("separation", 8)
	ticket_row.add_child(zones_row)

	for z_name in ["A", "B", "C"]:
		var panel = PanelContainer.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.custom_minimum_size = Vector2(34, 34)
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.14, 0.16, 0.88)
		sb.border_color = Color(0.68, 0.70, 0.74, 0.92)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(3)
		panel.add_theme_stylebox_override("panel", sb)

		var inner = Control.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.custom_minimum_size = Vector2(30, 30)
		panel.add_child(inner)

		var fill_rect = ColorRect.new()
		fill_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill_rect.color = Color(0.22, 0.58, 0.95, 0.85)
		fill_rect.anchor_left = 0.0
		fill_rect.anchor_right = 1.0
		fill_rect.anchor_top = 1.0
		fill_rect.anchor_bottom = 1.0
		inner.add_child(fill_rect)

		var lbl = Label.new()
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.text = z_name
		lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.add_theme_color_override("font_color", Color.WHITE)
		lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		lbl.add_theme_constant_override("shadow_offset_x", 1)
		lbl.add_theme_constant_override("shadow_offset_y", 1)
		inner.add_child(lbl)

		zones_row.add_child(panel)
		zone_badges.append(panel)
		zone_fill_bars.append(fill_rect)
		zone_labels.append(lbl)

	enemy_bar = ProgressBar.new()
	enemy_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	enemy_bar.custom_minimum_size = Vector2(200, 14)
	enemy_bar.max_value = 10000.0
	enemy_bar.value = 10000.0
	enemy_bar.show_percentage = false
	var e_fill = StyleBoxFlat.new()
	e_fill.bg_color = Color(0.92, 0.25, 0.22, 0.94)
	enemy_bar.add_theme_stylebox_override("fill", e_fill)
	ticket_row.add_child(enemy_bar)

	enemy_lbl = Label.new()
	enemy_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	enemy_lbl.text = "10000"
	enemy_lbl.add_theme_font_size_override("font_size", 16)
	enemy_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.30))
	ticket_row.add_child(enemy_lbl)

	var sub_row = HBoxContainer.new()
	sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sub_row.add_theme_constant_override("separation", 18)
	top_wrap.add_child(sub_row)

	timer_lbl = Label.new()
	timer_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_lbl.text = "15:00"
	timer_lbl.add_theme_font_size_override("font_size", 14)
	timer_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.96))
	sub_row.add_child(timer_lbl)

	sp_lbl = Label.new()
	sp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp_lbl.add_theme_font_size_override("font_size", 13)
	sp_lbl.add_theme_color_override("font_color", Color(0.98, 0.85, 0.35))
	sub_row.add_child(sp_lbl)

func _build_cap_ring_and_death_banner():
	cap_ring_widget = CapProgressWidget.new()
	cap_ring_widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_ring_widget.set_anchors_preset(Control.PRESET_CENTER_TOP)
	cap_ring_widget.grow_horizontal = Control.GROW_DIRECTION_BOTH
	cap_ring_widget.custom_minimum_size = Vector2(360, 100)
	cap_ring_widget.offset_top = 86
	add_child(cap_ring_widget)

	death_banner_lbl = Label.new()
	death_banner_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_banner_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	death_banner_lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	death_banner_lbl.offset_top = 110
	death_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_banner_lbl.add_theme_font_size_override("font_size", 24)
	death_banner_lbl.add_theme_color_override("font_color", Color(1.0, 0.32, 0.25))
	death_banner_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	death_banner_lbl.add_theme_constant_override("shadow_offset_x", 2)
	death_banner_lbl.add_theme_constant_override("shadow_offset_y", 2)
	death_banner_lbl.visible = false
	add_child(death_banner_lbl)

func show_death_banner(killer_text: String):
	death_banner_lbl.text = "İMHA EDİLDİN — %s" % killer_text
	death_banner_lbl.visible = true

func hide_death_banner():
	death_banner_lbl.visible = false

func update_player_cap_indicator(in_zone_name: String, progress: float, contested: bool):
	if in_zone_name == "":
		if cap_ring_widget.active:
			cap_ring_widget.active = false
			cap_ring_widget.queue_redraw()
		return
	cap_ring_widget.active = true
	cap_ring_widget.zone_name = in_zone_name
	cap_ring_widget.progress = progress
	cap_ring_widget.contested = contested
	cap_ring_widget.queue_redraw()

func _build_kill_feed():
	kill_feed_vbox = VBoxContainer.new()
	kill_feed_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kill_feed_vbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	kill_feed_vbox.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	kill_feed_vbox.offset_left = -520
	kill_feed_vbox.offset_right = -18
	kill_feed_vbox.offset_top = 274
	kill_feed_vbox.add_theme_constant_override("separation", 3)
	add_child(kill_feed_vbox)

func add_kill_feed_entry(attacker_name: String, attacker_ally: bool, victim_name: String, victim_ally: bool, weapon_name: String, ammo_rack := false):
	var rtl = RichTextLabel.new()
	rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.autowrap_mode = TextServer.AUTOWRAP_OFF
	rtl.custom_minimum_size = Vector2(480, 22)
	var a_col := "#5eb8ff" if attacker_ally else "#ff6054"
	var v_col := "#5eb8ff" if victim_ally else "#ff6054"
	var boom := " 💥" if ammo_rack else ""
	rtl.text = "[right][color=%s]%s[/color]  [color=#e6d88a][%s%s][/color]  [color=%s]%s[/color][/right]" % [a_col, attacker_name, weapon_name, boom, v_col, victim_name]
	rtl.add_theme_font_size_override("normal_font_size", 14)
	kill_feed_vbox.add_child(rtl)
	_kill_entries.append({"node": rtl, "time": 7.0})
	if _kill_entries.size() > 5:
		var old: Dictionary = _kill_entries.pop_front()
		if is_instance_valid(old["node"]):
			old["node"].queue_free()

func update_battle_status(ally_tickets: float, enemy_tickets: float, max_tickets: float, match_time_left: float, zones: Array, sp: int, plane_cost: int):
	ally_bar.max_value = max_tickets
	ally_bar.value = ally_tickets
	ally_lbl.text = "%d" % int(ceil(ally_tickets))

	enemy_bar.max_value = max_tickets
	enemy_bar.value = enemy_tickets
	enemy_lbl.text = "%d" % int(ceil(enemy_tickets))

	var mins := int(maxf(match_time_left, 0.0)) / 60
	var secs := int(maxf(match_time_left, 0.0)) % 60
	timer_lbl.text = "%02d:%02d" % [mins, secs]

	var _plane_hint := plane_cost
	sp_lbl.text = "SP: %d · [Tab] Skor" % sp

	for i in range(min(zones.size(), zone_badges.size())):
		var z: Dictionary = zones[i]
		var progress: float = float(z["progress"])
		var owner: int = int(z["owner"])
		var sb := zone_badges[i].get_theme_stylebox("panel") as StyleBoxFlat
		sb.border_color = Color(0.35, 0.72, 1.0) if owner > 0 else (Color(1.0, 0.35, 0.30) if owner < 0 else Color(0.72, 0.75, 0.78))
		var fill_rect := zone_fill_bars[i]
		fill_rect.color = Color(0.22, 0.58, 0.95, 0.88) if progress >= 0.0 else Color(0.92, 0.25, 0.22, 0.88)
		fill_rect.anchor_top = 1.0 - clampf(absf(progress), 0.0, 1.0)

func _build_deploy_menu():
	deploy_overlay = ColorRect.new()
	deploy_overlay.color = Color(0.05, 0.06, 0.08, 1.0)
	deploy_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	deploy_overlay.visible = false
	add_child(deploy_overlay)

	# Orta/Sol: Taktik Harita
	deploy_map = TacticalMapWidget.new()
	deploy_map.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	deploy_map.grow_vertical = Control.GROW_DIRECTION_BOTH
	deploy_map.offset_left = 40
	deploy_map.offset_right = 540
	deploy_map.offset_top = -280
	deploy_map.offset_bottom = 220
	deploy_map.spawn_selected.connect(func(idx: int):
		_selected_spawn_idx = idx
		_refresh_deploy_selection_ui()
	)
	deploy_overlay.add_child(deploy_map)

	# Sağ Üst: SP & Ticket bilgisi
	var top_info = PanelContainer.new()
	top_info.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_info.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	top_info.offset_left = -360
	top_info.offset_right = -32
	top_info.offset_top = 24
	var sb_i = StyleBoxFlat.new()
	sb_i.bg_color = Color(0.06, 0.08, 0.11, 0.94)
	sb_i.border_color = Color(0.42, 0.48, 0.54)
	sb_i.set_border_width_all(1)
	sb_i.set_corner_radius_all(5)
	sb_i.set_content_margin_all(14)
	top_info.add_theme_stylebox_override("panel", sb_i)
	deploy_overlay.add_child(top_info)

	var ivb = VBoxContainer.new()
	ivb.add_theme_constant_override("separation", 6)
	top_info.add_child(ivb)

	deploy_sp_lbl = Label.new()
	deploy_sp_lbl.add_theme_font_size_override("font_size", 22)
	deploy_sp_lbl.add_theme_color_override("font_color", Color(0.98, 0.85, 0.35))
	ivb.add_child(deploy_sp_lbl)

	deploy_ticket_lbl = Label.new()
	deploy_ticket_lbl.add_theme_font_size_override("font_size", 14)
	deploy_ticket_lbl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.92))
	ivb.add_child(deploy_ticket_lbl)

	deploy_spawn_hint_lbl = Label.new()
	deploy_spawn_hint_lbl.add_theme_font_size_override("font_size", 14)
	deploy_spawn_hint_lbl.add_theme_color_override("font_color", Color(0.65, 0.82, 0.98))
	ivb.add_child(deploy_spawn_hint_lbl)

	# Uçak doğuş seçimi butonları (sadece F-86 seçiliyken görünür)
	var air_row = HBoxContainer.new()
	air_row.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	air_row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	air_row.offset_right = -32
	air_row.offset_top = -30
	air_row.add_theme_constant_override("separation", 8)
	deploy_overlay.add_child(air_row)
	var btn_runway = Button.new(); btn_runway.text = "Havaalanı Pisti"; btn_runway.custom_minimum_size = Vector2(150, 36)
	var btn_air = Button.new(); btn_air.text = "Hava Doğuşu (450m)"; btn_air.custom_minimum_size = Vector2(170, 36)
	btn_runway.pressed.connect(func(): _selected_air_spawn = 0; _refresh_deploy_selection_ui())
	btn_air.pressed.connect(func(): _selected_air_spawn = 1; _refresh_deploy_selection_ui())
	air_row.add_child(btn_runway)
	air_row.add_child(btn_air)
	deploy_cards["_air_row"] = air_row

	# Alt Şerit: Araç Dizilimi (Lineup)
	var lineup = HBoxContainer.new()
	lineup.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	lineup.grow_vertical = Control.GROW_DIRECTION_BEGIN
	lineup.offset_left = 40
	lineup.offset_bottom = -28
	lineup.offset_top = -114
	lineup.add_theme_constant_override("separation", 10)
	deploy_overlay.add_child(lineup)

	var defs := [
		{"key": "light", "mode": "tank", "class": "light", "loadout": "std", "label": "M24 (Hafif)"},
		{"key": "medium", "mode": "tank", "class": "medium", "loadout": "std", "label": "Panther (Orta)"},
		{"key": "heavy", "mode": "tank", "class": "heavy", "loadout": "std", "label": "Tiger II (Ağır)"},
		{"key": "plane_guns", "mode": "plane", "class": "", "loadout": "guns", "label": "F-86 (20mm)"},
		{"key": "plane_cas", "mode": "plane", "class": "", "loadout": "cas", "label": "F-86 CAS (4x250kg)"},
	]
	for d in defs:
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(180, 74)
		var k: String = d["key"]
		btn.pressed.connect(func():
			_selected_card_key = k
			_refresh_deploy_selection_ui()
		)
		lineup.add_child(btn)
		deploy_cards[k] = {"btn": btn, "def": d}

	# Sağ Alt: Büyük Kırmızı SAVAŞA GİR butonu
	deploy_enter_btn = Button.new()
	deploy_enter_btn.text = "SAVAŞA GİR"
	deploy_enter_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	deploy_enter_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	deploy_enter_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	deploy_enter_btn.offset_right = -32
	deploy_enter_btn.offset_bottom = -28
	deploy_enter_btn.custom_minimum_size = Vector2(230, 74)
	var b_sb = StyleBoxFlat.new()
	b_sb.bg_color = Color(0.76, 0.14, 0.14, 0.96)
	b_sb.border_color = Color(0.98, 0.38, 0.32)
	b_sb.set_border_width_all(2)
	b_sb.set_corner_radius_all(5)
	deploy_enter_btn.add_theme_stylebox_override("normal", b_sb)
	deploy_enter_btn.add_theme_color_override("font_color", Color.WHITE)
	deploy_enter_btn.add_theme_font_size_override("font_size", 22)
	deploy_enter_btn.pressed.connect(func():
		if not deploy_cards.has(_selected_card_key):
			return
		var d: Dictionary = deploy_cards[_selected_card_key]["def"]
		var is_plane: bool = (d["mode"] == "plane")
		var sp_idx := _selected_air_spawn if is_plane else _selected_spawn_idx
		deploy_requested.emit(d["mode"], d["class"], sp_idx, d["loadout"])
	)
	deploy_overlay.add_child(deploy_enter_btn)

func show_deploy_menu(sp: int, costs: Dictionary, ally_t: float, enemy_t: float, world_node: Node, zones: Array, ally_pos_list: Array[Vector3]):
	_current_sp = sp
	_current_costs = costs
	death_banner_lbl.visible = false
	deploy_sp_lbl.text = "Spawn Puanı: %d SP" % sp
	deploy_ticket_lbl.text = "Müttefik: %d  |  Düşman: %d" % [int(ceil(ally_t)), int(ceil(enemy_t))]

	if world_node != null:
		if "ARENA_HALF_SIZE" in world_node:
			deploy_map.arena_half = float(world_node.ARENA_HALF_SIZE)
		if "minimap_terrain_tex" in world_node:
			deploy_map.terrain_tex = world_node.minimap_terrain_tex
		if "building_rects" in world_node:
			deploy_map.building_rects = world_node.building_rects
		deploy_map.ally_spawns = world_node.ALLY_SPAWNS
		deploy_map.enemy_spawns = world_node.ENEMY_SPAWNS
	deploy_map.capture_zones = zones
	deploy_map.ally_positions = ally_pos_list

	# En ucuz erişilebilir kartı seç
	if int(costs.get(_selected_card_key, 9999)) > sp:
		for k in ["medium", "light", "heavy", "plane_guns", "plane_cas"]:
			if int(costs.get(k, 9999)) <= sp:
				_selected_card_key = k
				break

	_refresh_deploy_selection_ui()
	deploy_overlay.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _refresh_deploy_selection_ui():
	var sel_def: Dictionary = deploy_cards[_selected_card_key]["def"]
	var is_plane: bool = (sel_def["mode"] == "plane")
	deploy_map.is_plane_mode = is_plane
	deploy_map.queue_redraw()
	(deploy_cards["_air_row"] as Control).visible = is_plane

	if is_plane:
		deploy_spawn_hint_lbl.text = "Doğuş: %s" % ("Hava Doğuşu (450m)" if _selected_air_spawn == 1 else "Havaalanı Pisti")
	else:
		deploy_spawn_hint_lbl.text = "Doğuş: %s (Haritadan seç)" % ("Güney-Batı" if _selected_spawn_idx == 0 else "Güney-Doğu")

	for k in deploy_cards:
		if str(k).begins_with("_"):
			continue
		var item: Dictionary = deploy_cards[k]
		var d: Dictionary = item["def"]
		var btn: Button = item["btn"]
		var cost: int = int(_current_costs.get(k, 120))
		btn.text = "%s\n%d SP" % [d["label"], cost]
		btn.disabled = _current_sp < cost
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color(0.16, 0.24, 0.32, 0.96) if k == _selected_card_key else Color(0.08, 0.10, 0.13, 0.90)
		sb.border_color = Color(0.98, 0.82, 0.28) if k == _selected_card_key else Color(0.34, 0.38, 0.42)
		sb.set_border_width_all(2 if k == _selected_card_key else 1)
		sb.set_corner_radius_all(4)
		btn.add_theme_stylebox_override("normal", sb)

	var sel_cost: int = int(_current_costs.get(_selected_card_key, 120))
	deploy_enter_btn.disabled = _current_sp < sel_cost

func hide_deploy_menu():
	deploy_overlay.visible = false

func _build_scoreboard():
	scoreboard_overlay = ColorRect.new()
	scoreboard_overlay.color = Color(0.02, 0.03, 0.05, 0.72)
	scoreboard_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scoreboard_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scoreboard_overlay.visible = false
	add_child(scoreboard_overlay)

	var panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(900, 420)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.10, 0.94)
	sb.border_color = Color(0.42, 0.48, 0.54)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	scoreboard_overlay.add_child(panel)

	var cols = HBoxContainer.new()
	cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_theme_constant_override("separation", 24)
	panel.add_child(cols)

	var ally_scroll := ScrollContainer.new()
	ally_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ally_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ally_scroll.custom_minimum_size = Vector2(0, 340)
	ally_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(ally_scroll)
	sb_ally_vbox = VBoxContainer.new()
	sb_ally_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sb_ally_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ally_scroll.add_child(sb_ally_vbox)

	var enemy_scroll := ScrollContainer.new()
	enemy_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	enemy_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	enemy_scroll.custom_minimum_size = Vector2(0, 340)
	enemy_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(enemy_scroll)
	sb_enemy_vbox = VBoxContainer.new()
	sb_enemy_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sb_enemy_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	enemy_scroll.add_child(sb_enemy_vbox)

func set_scoreboard_visible(vis: bool, rows: Array = []):
	scoreboard_overlay.visible = vis
	if not vis:
		return
	for ch in sb_ally_vbox.get_children():
		ch.queue_free()
	for ch in sb_enemy_vbox.get_children():
		ch.queue_free()

	var hdr_a = Label.new(); hdr_a.text = "MÜTTEFİK TAKIM  |  İmha / Asist / Cap / Ölüm / Puan"; hdr_a.add_theme_color_override("font_color", Color(0.35, 0.72, 1.0))
	var hdr_e = Label.new(); hdr_e.text = "DÜŞMAN TAKIM   |  İmha / Asist / Cap / Ölüm / Puan"; hdr_e.add_theme_color_override("font_color", Color(1.0, 0.35, 0.30))
	sb_ally_vbox.add_child(hdr_a)
	sb_enemy_vbox.add_child(hdr_e)

	for r in rows:
		var lbl = Label.new()
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.text = "%s (%s)   %d / %d / %d / %d / %d" % [r["name"], r["vehicle"], int(r["kills"]), int(r["assists"]), int(r["caps"]), int(r["deaths"]), int(r["score"])]
		lbl.add_theme_color_override("font_color", Color(0.98, 0.85, 0.35) if r.get("is_player", false) else Color(0.86, 0.90, 0.92))
		if r["team"] == "ally":
			sb_ally_vbox.add_child(lbl)
		else:
			sb_enemy_vbox.add_child(lbl)

func _build_end_screen():
	end_overlay = ColorRect.new()
	end_overlay.color = Color(0.02, 0.03, 0.04, 0.82)
	end_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	end_overlay.visible = false
	add_child(end_overlay)

	var panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.11, 0.97)
	sb.border_color = Color(0.60, 0.65, 0.70, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", sb)
	end_overlay.add_child(panel)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	end_title_lbl = Label.new()
	end_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_title_lbl.add_theme_font_size_override("font_size", 34)
	vbox.add_child(end_title_lbl)

	end_sub_lbl = Label.new()
	end_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_sub_lbl.add_theme_font_size_override("font_size", 15)
	end_sub_lbl.add_theme_color_override("font_color", Color(0.80, 0.84, 0.88))
	vbox.add_child(end_sub_lbl)

	end_stats_lbl = Label.new()
	end_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_stats_lbl.add_theme_font_size_override("font_size", 17)
	end_stats_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.96))
	vbox.add_child(end_stats_lbl)

	var btn_restart = Button.new()
	btn_restart.text = "TEKRAR OYNA"
	btn_restart.custom_minimum_size = Vector2(260, 44)
	btn_restart.pressed.connect(func(): restart_requested.emit())
	vbox.add_child(btn_restart)

	var btn_hangar = Button.new()
	btn_hangar.text = "HANGARA DÖN"
	btn_hangar.custom_minimum_size = Vector2(260, 44)
	btn_hangar.pressed.connect(func(): hangar_requested.emit())
	vbox.add_child(btn_hangar)

func show_end_screen(victory: bool, reason: String, elapsed_sec: float, ally_t: float, enemy_t: float, stats: Dictionary):
	deploy_overlay.visible = false
	scoreboard_overlay.visible = false
	death_banner_lbl.visible = false
	end_title_lbl.text = "ZAFER!" if victory else "YENİLGİ!"
	end_title_lbl.add_theme_color_override("font_color", Color(0.35, 0.85, 1.0) if victory else Color(0.98, 0.30, 0.25))
	var mins := int(elapsed_sec) / 60
	var secs := int(elapsed_sec) % 60
	end_sub_lbl.text = "%s\nSüre: %02d:%02d  |  Kalan Bilet: %d / %d" % [reason, mins, secs, int(ceil(ally_t)), int(ceil(enemy_t))]
	end_stats_lbl.text = "İsabet / Deliş: %d / %d\nİmha (Tank / Uçak): %d / %d\nAsist: %d  |  Ele Geçirme: %d\nToplam Puan: %d" % [
		int(stats.get("hits", 0)),
		int(stats.get("penetrations", 0)),
		int(stats.get("tank_kills", 0)),
		int(stats.get("plane_kills", 0)),
		int(stats.get("assists", 0)),
		int(stats.get("captures", 0)),
		int(stats.get("score", 0)),
	]
	end_overlay.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
