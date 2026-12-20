extends CanvasLayer

const BOMB_SIGHT_SCREEN_FRAC := 0.11
const BOMB_SIGHT_MIN_ALT := 35.0
const BOMB_SIGHT_FULL_ALT := 90.0
const BOMB_SIGHT_RAY_EVERY := 6   # physics steps between ray checks

var flight_panel: ColorRect
var flight_readout: Label
var aim_widget: FlightAimWidget
var bomb_sight: MeshInstance3D
var bomb_sight_mat: StandardMaterial3D

var _hud_stalled := false
var _last_speed_kmh := -1
var _last_alt_m := -99999
var _last_throttle_pct := -1
var _last_health_pct := -1
var _last_flap_idx := -1
var _last_gear_text := ""
var _last_bomb_count := -1

class FlightAimWidget extends Control:
	var circle_position := Vector2.ZERO
	var crosshair_position := Vector2.ZERO
	var markers: Array[Dictionary] = []

	func _halo_arc(c: Vector2, r: float, ink_w: float) -> void:
		draw_arc(c, r, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.9), ink_w + 2.4, true)
		draw_arc(c, r, 0.0, TAU, 40, Color(0.0, 0.0, 0.0, 1.0), ink_w, true)

	func _halo_line(a: Vector2, b: Vector2, ink_w: float) -> void:
		draw_line(a, b, Color(1.0, 1.0, 1.0, 0.9), ink_w + 2.4)
		draw_line(a, b, Color(0.0, 0.0, 0.0, 1.0), ink_w)

	func _draw():
		var font = ThemeDB.fallback_font
		for m in markers:
			var p: Vector2 = m["pos"]
			var col: Color = m["color"]
			var dist_m: int = m["dist"]
			if m.get("is_air", false):
				draw_rect(Rect2(p - Vector2(10, 10), Vector2(20, 20)), col, false, 1.8)
				if m.has("lead"):
					draw_arc(m["lead"], 8.0, 0.0, TAU, 20, Color(1.0, 0.85, 0.25, 0.85), 1.5, true)
			else:
				var pts = PackedVector2Array([p + Vector2(0, -8), p + Vector2(8, 0), p + Vector2(0, 8), p + Vector2(-8, 0), p + Vector2(0, -8)])
				draw_polyline(pts, col, 1.6)
			draw_string(font, p + Vector2(12, 4), "%dm" % dist_m, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)

		_halo_arc(circle_position, 13.0, 2.2)
		_halo_line(crosshair_position + Vector2(-10.0, 0.0), crosshair_position + Vector2(10.0, 0.0), 2.4)
		_halo_line(crosshair_position + Vector2(0.0, -10.0), crosshair_position + Vector2(0.0, 10.0), 2.4)

func setup(scene_root: Node, center: Vector2):
	layer = 20

	flight_panel = ColorRect.new()
	flight_panel.anchor_left = 0.0
	flight_panel.anchor_top = 0.0
	flight_panel.anchor_right = 0.0
	flight_panel.anchor_bottom = 0.0
	flight_panel.offset_left = 14.0
	flight_panel.offset_top = 14.0
	flight_panel.offset_right = 260.0
	flight_panel.offset_bottom = 210.0
	flight_panel.color = Color(0.035, 0.045, 0.055, 0.76)
	flight_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flight_panel)

	flight_readout = Label.new()
	flight_readout.anchor_left = 0.0
	flight_readout.anchor_top = 0.0
	flight_readout.anchor_right = 0.0
	flight_readout.anchor_bottom = 0.0
	flight_readout.offset_left = 24.0
	flight_readout.offset_top = 22.0
	flight_readout.offset_right = 250.0
	flight_readout.offset_bottom = 202.0
	flight_readout.add_theme_font_size_override("font_size", 17)
	flight_readout.add_theme_color_override("font_color", Color(0.84, 0.86, 0.87))
	flight_readout.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	flight_readout.add_theme_constant_override("outline_size", 3)
	add_child(flight_readout)

	aim_widget = FlightAimWidget.new()
	aim_widget.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	aim_widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim_widget.circle_position = center
	aim_widget.crosshair_position = center
	add_child(aim_widget)
	_build_bomb_sight(scene_root)

func _exit_tree():
	if is_instance_valid(bomb_sight):
		bomb_sight.queue_free()

func set_cursors(circle_pos: Vector2, crosshair_pos: Vector2):
	if aim_widget == null:
		return
	aim_widget.circle_position = circle_pos
	aim_widget.crosshair_position = crosshair_pos
	aim_widget.queue_redraw()

func update_readout(airspeed: float, altitude: float, throttle: float, health: float, flap_idx: int, flap_name: String, gear_deployed: bool, gear_anim: float, bomb_count: int, bomb_max: int, stalled: bool):
	var speed_kmh := int(airspeed * 3.6)
	var alt_m := int(altitude)
	var thr_pct := int(throttle * 100.0)
	var hp_pct := int(health)
	var flap_labels := {
		"TOPLU": "UI_FLAPS_CLEAN",
		"KALKIŞ": "UI_FLAPS_TAKEOFF",
		"MUHAREBE": "UI_FLAPS_MID",
		"İNİŞ": "UI_FLAPS_LANDING",
	}
	var localized_flap := tr(str(flap_labels[flap_name])) if flap_name in flap_labels else flap_name
	var gear_text := tr("UI_GEAR_DOWN") if gear_anim > 0.98 else (tr("UI_GEAR_LOWERING") if gear_deployed else (tr("UI_GEAR_RAISING") if gear_anim > 0.02 else tr("UI_GEAR_UP")))

	if speed_kmh != _last_speed_kmh or alt_m != _last_alt_m or thr_pct != _last_throttle_pct or hp_pct != _last_health_pct or flap_idx != _last_flap_idx or gear_text != _last_gear_text or bomb_count != _last_bomb_count or stalled != _hud_stalled:
		_last_speed_kmh = speed_kmh
		_last_alt_m = alt_m
		_last_throttle_pct = thr_pct
		_last_health_pct = hp_pct
		_last_flap_idx = flap_idx
		_last_gear_text = gear_text
		_last_bomb_count = bomb_count
		flight_readout.text = "HIZ   %3d km/sa\nİRTİFA %4d m\nGAZ   %3d%%\nGÖVDE %3d%%\nFLAP  %s\nTAKIM %s\nBOMBA %d/%d" % [
			speed_kmh,
			alt_m,
			thr_pct,
			hp_pct,
			localized_flap,
			gear_text,
			bomb_count,
			bomb_max,
		]
		flight_readout.text = flight_readout.text.replace("HIZ", tr("UI_FLIGHT_SPEED")).replace("İRTİFA", tr("UI_FLIGHT_ALT")).replace("GAZ", tr("UI_FLIGHT_THROTTLE")).replace("GÖVDE", tr("UI_FLIGHT_BODY")).replace("TAKIM", "GEAR" if not TranslationServer.get_locale().begins_with("tr") else "TAKIM")
		if not TranslationServer.get_locale().begins_with("tr"):
			flight_readout.text = flight_readout.text.replace("km/sa", "km/h")
		if stalled:
			flight_readout.text += "\n" + tr("UI_STALL")
		if stalled != _hud_stalled:
			_hud_stalled = stalled
			flight_readout.add_theme_color_override("font_color", Color(1.0, 0.42, 0.30) if stalled else Color(0.84, 0.86, 0.87))

func update_target_markers(plane_node: Node3D, cam: Camera3D, vp_size: Vector2, cannon_muzzle_speed: float):
	var list: Array[Dictionary] = []
	var origin: Vector3 = plane_node.global_position
	for group_name in ["enemy_aircraft", "target"]:
		var is_air: bool = (group_name == "enemy_aircraft")
		for n in plane_node.get_tree().get_nodes_in_group(group_name):
			if not (n is Node3D) or not is_instance_valid(n) or n == plane_node or ("is_dead" in n and n.is_dead):
				continue
			var wp: Vector3 = n.global_position + Vector3.UP * 1.4
			if cam.is_position_behind(wp):
				continue
			var sp = cam.unproject_position(wp)
			if sp.x < 10.0 or sp.x > vp_size.x - 10.0 or sp.y < 10.0 or sp.y > vp_size.y - 10.0:
				continue
			var d = origin.distance_to(wp)
			if d > 2200.0:
				continue
			var entry := {
				"pos": sp,
				"dist": int(round(d)),
				"is_air": is_air,
				"color": Color(1.0, 0.35, 0.25, 0.92) if is_air else Color(1.0, 0.58, 0.22, 0.85),
			}
			if is_air and d < 1000.0 and "velocity" in n:
				var lead_world = wp + n.velocity * (d / cannon_muzzle_speed)
				if not cam.is_position_behind(lead_world):
					entry["lead"] = cam.unproject_position(lead_world)
			list.append(entry)
	aim_widget.markers = list

func update_bomb_sight(plane_node: CharacterBody3D, cam: Camera3D, pivot: Vector3, release_pos: Vector3, bomb_vel_init: Vector3, _gravity: float, bomb_count: int, is_dead: bool):
	if bomb_count <= 0 or is_dead:
		bomb_sight.visible = false
		return

	var space := plane_node.get_world_3d().direct_space_state
	var down_query := PhysicsRayQueryParameters3D.create(pivot, pivot + Vector3.DOWN * (BOMB_SIGHT_FULL_ALT + 10.0))
	down_query.exclude = [plane_node.get_rid()]
	down_query.collide_with_areas = false
	var down_hit := space.intersect_ray(down_query)
	var alpha := 1.0
	if not down_hit.is_empty():
		var height: float = pivot.y - down_hit.position.y
		alpha = clampf((height - BOMB_SIGHT_MIN_ALT) / (BOMB_SIGHT_FULL_ALT - BOMB_SIGHT_MIN_ALT), 0.0, 1.0)
	if alpha <= 0.0:
		bomb_sight.visible = false
		return

	var point := release_pos
	var ray_origin := point
	var bomb_velocity := bomb_vel_init
	var found := false
	var hit_normal := Vector3.UP
	# Same step size and integration order as AircraftBomb._physics_process, so the
	# predicted point matches where the real bomb lands (a bigger step drifts the result).
	var step_delta := 1.0 / float(Engine.physics_ticks_per_second)
	var max_steps := int(12.0 / step_delta)
	var bomb_gravity: float = AircraftBomb.BOMB_SPEC.gravity
	var bomb_drag: float = AircraftBomb.BOMB_SPEC.drag
	var hit_time := 0.0

	for step in range(max_steps):
		bomb_velocity.y -= bomb_gravity * step_delta
		bomb_velocity -= bomb_velocity * (bomb_drag * bomb_velocity.length() * step_delta)
		point += bomb_velocity * step_delta

		if step % BOMB_SIGHT_RAY_EVERY == BOMB_SIGHT_RAY_EVERY - 1 or step == max_steps - 1:
			var query := PhysicsRayQueryParameters3D.create(ray_origin, point)
			query.exclude = [plane_node.get_rid()]
			query.collide_with_areas = false
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				point = hit.position
				hit_normal = hit.normal
				hit_time = float(step + 1) * step_delta
				found = true
				break
			ray_origin = point

	# A bomb that hits something before it is armed ricochets instead of exploding.
	if found and hit_time < AircraftBomb.ARMING_DELAY:
		found = false

	if not found:
		bomb_sight.visible = false
		return

	var n := hit_normal.normalized() if hit_normal.y > 0.5 else Vector3.UP
	var dist := cam.global_position.distance_to(point)
	var diameter := clampf(dist * BOMB_SIGHT_SCREEN_FRAC, 14.0, 110.0)
	var x_axis := (Vector3.RIGHT - n * Vector3.RIGHT.dot(n)).normalized()
	var z_axis := x_axis.cross(n)
	bomb_sight.global_transform = Transform3D(
		Basis(x_axis * diameter, n, z_axis * diameter),
		point + n * (0.15 + dist * 0.0015)
	)
	bomb_sight_mat.albedo_color = Color(1.0, 1.0, 1.0, alpha)
	bomb_sight.visible = true

func hide_on_death():
	if is_instance_valid(bomb_sight):
		bomb_sight.visible = false
	if aim_widget != null:
		aim_widget.markers.clear()
		aim_widget.queue_redraw()

func _build_bomb_sight(scene_root: Node) -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.0, 1.0)
	bomb_sight = MeshInstance3D.new()
	bomb_sight.mesh = quad
	bomb_sight_mat = StandardMaterial3D.new()
	bomb_sight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bomb_sight_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bomb_sight_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bomb_sight_mat.disable_fog = true
	bomb_sight_mat.render_priority = 1
	bomb_sight_mat.albedo_texture = _make_bomb_sight_texture()
	bomb_sight.material_override = bomb_sight_mat
	bomb_sight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bomb_sight.visible = false
	scene_root.add_child(bomb_sight)

func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _make_bomb_sight_texture() -> ImageTexture:
	var size := 192
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5
	var ring_r := size * 0.44
	var line_w := size * 0.024
	var outline := size * 0.016
	var arm := ring_r * 0.92
	var xd := ring_r * 0.58
	var light := Color(0.86, 0.87, 0.89)
	for y in size:
		for x in size:
			var p := Vector2(x + 0.5, y + 0.5) - c
			var d := absf(p.length() - ring_r)
			d = minf(d, _seg_dist(p, Vector2(-arm, 0.0), Vector2(arm, 0.0)))
			d = minf(d, _seg_dist(p, Vector2(0.0, -arm), Vector2(0.0, arm)))
			d = minf(d, _seg_dist(p, Vector2(-xd, -xd), Vector2(xd, xd)))
			d = minf(d, _seg_dist(p, Vector2(-xd, xd), Vector2(xd, -xd)))
			var fill := 1.0 - smoothstep(line_w - 1.0, line_w + 1.0, d)
			var edge := 1.0 - smoothstep(line_w + outline - 1.0, line_w + outline + 1.0, d)
			var col := Color(0.0, 0.0, 0.0).lerp(light, fill)
			col.a = maxf(edge * 0.8, fill)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
