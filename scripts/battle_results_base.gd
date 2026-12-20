extends CanvasLayer

signal restart_requested
signal hangar_requested

var scoreboard_overlay: ColorRect
var sb_ally_vbox: VBoxContainer
var sb_enemy_vbox: VBoxContainer

var end_overlay: ColorRect
var end_title_lbl: Label
var end_sub_lbl: Label
var end_stats_lbl: Label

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

	var hdr_a = Label.new(); hdr_a.text = tr("UI_ALLY_TEAM_HEADER") % tr("UI_SCORE_COLUMNS"); hdr_a.add_theme_color_override("font_color", Color(0.35, 0.72, 1.0))
	var hdr_e = Label.new(); hdr_e.text = tr("UI_ENEMY_TEAM_HEADER") % tr("UI_SCORE_COLUMNS"); hdr_e.add_theme_color_override("font_color", Color(1.0, 0.35, 0.30))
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
	btn_restart.text = tr("UI_RESTART")
	btn_restart.custom_minimum_size = Vector2(260, 44)
	btn_restart.pressed.connect(func(): restart_requested.emit())
	vbox.add_child(btn_restart)

	var btn_hangar = Button.new()
	btn_hangar.text = tr("UI_HANGAR")
	btn_hangar.custom_minimum_size = Vector2(260, 44)
	btn_hangar.pressed.connect(func(): hangar_requested.emit())
	vbox.add_child(btn_hangar)

