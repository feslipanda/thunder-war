extends CanvasLayer

const GAME_VERSION = "v0.2.0"

func _get_health_color(hp: float) -> Color:
	if hp >= 0.99:
		return Color(0.62, 0.68, 0.72)
	elif hp >= 0.55:
		return Color(0.95, 0.82, 0.16)
	elif hp >= 0.20:
		return Color(0.92, 0.22, 0.16)
	return Color(0.22, 0.04, 0.04)


var fps_label: Label
var repair_bar: ProgressBar
var repair_label: Label
var damage_indicator_timer := 0.0
var damage_indicator_angle := 0.0
var damage_indicator: Control

func _build_status_overlays():
	damage_indicator = Control.new()
	damage_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_indicator.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	damage_indicator.visible = false
	damage_indicator.draw.connect(func():
		var c = damage_indicator.size * 0.5
		var a = damage_indicator_angle - PI * 0.5
		var alpha = clamp(damage_indicator_timer / 1.2, 0.0, 1.0)
		damage_indicator.draw_arc(c, 120.0, a - 0.35, a + 0.35, 18, Color(1.0, 0.18, 0.12, alpha * 0.85), 8.0, true)
	)
	add_child(damage_indicator)

	repair_label = Label.new()
	repair_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	repair_label.set_anchors_preset(Control.PRESET_CENTER)
	repair_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	repair_label.offset_top = 80
	repair_label.offset_bottom = 104
	repair_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	repair_label.add_theme_font_size_override("font_size", 16)
	repair_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.32))
	repair_label.visible = false
	add_child(repair_label)

	repair_bar = ProgressBar.new()
	repair_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	repair_bar.set_anchors_preset(Control.PRESET_CENTER)
	repair_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	repair_bar.offset_left = -100
	repair_bar.offset_right = 100
	repair_bar.offset_top = 106
	repair_bar.offset_bottom = 122
	repair_bar.max_value = 1.0
	repair_bar.show_percentage = false
	repair_bar.visible = false
	add_child(repair_bar)

func show_damage_indicator(hit_pos: Vector3, player_pos: Vector3, player_yaw: float):
	var rel = hit_pos - player_pos
	var world_angle = atan2(-rel.x, -rel.z)
	damage_indicator_angle = wrapf(player_yaw - world_angle, -PI, PI)
	damage_indicator_timer = 1.2
	if is_instance_valid(damage_indicator):
		damage_indicator.visible = true
		damage_indicator.queue_redraw()


func _build_corner_micro_labels():
	fps_label = Label.new()
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	fps_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	fps_label.offset_left = 18
	fps_label.offset_right = 140
	fps_label.offset_top = -76
	fps_label.offset_bottom = -56
	fps_label.add_theme_font_size_override("font_size", 12)
	fps_label.add_theme_color_override("font_color", Color(0.68, 0.70, 0.68, 0.85))
	add_child(fps_label)

	var ver_label = Label.new()
	ver_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ver_label.text = GAME_VERSION
	ver_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ver_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ver_label.offset_left = -140
	ver_label.offset_right = -18
	ver_label.offset_top = -82
	ver_label.offset_bottom = -62
	ver_label.add_theme_font_size_override("font_size", 12)
	ver_label.add_theme_color_override("font_color", Color(0.68, 0.70, 0.68, 0.85))
	add_child(ver_label)

