extends "res://scripts/hud_layout_base.gd"


var zoom_vignette: ColorRect
var crosshair: CrosshairWidget
var tank_diagram: TankTopDownWidget
var drive_label: Label
var minimap: MinimapWidget
var hitcam_panel: PanelContainer
var hitcam_viewport: SubViewport
var hitcam_title: Label
var hitcam_mods_label: Label
var hitcam_crew_label: Label
var hitcam_timer := 0.0
var hitcam_cam: Camera3D
var hitcam_turret_pivot: Node3D
var hitcam_crew_meshes: Array[MeshInstance3D] = []
var hitcam_ammo_meshes: Array[MeshInstance3D] = []
var hitcam_shell_root: Node3D
var hitcam_shell_variants: Array[Node3D] = []
var hitcam_spall_meshes: Array[MeshInstance3D] = []
var hitcam_impact_mesh: MeshInstance3D
var hitcam_alive_mat: StandardMaterial3D
var hitcam_dead_mat: StandardMaterial3D
var hitcam_ammo_mat: StandardMaterial3D
var hitcam_ammo_hit_mat: StandardMaterial3D
var _hitcam_crew_mats: Array[StandardMaterial3D] = []
var hitcam_anim_t := 0.0
var hitcam_hit_pos := Vector3.ZERO
var hitcam_hit_dir := Vector3.FORWARD
var hitcam_pen := false
var hitcam_ric := false
var hitcam_ammo_hit := false
var shell_borders: Array[StyleBoxFlat] = []
var shell_count_labels: Array[Label] = []
var action_borders: Dictionary = {}
var action_badges: Dictionary = {}
var action_counts: Dictionary = {}
var main_ammo_bar: ProgressBar
var main_ammo_label: Label
var mg_ammo_bar: ProgressBar
var mg_ammo_label: Label
var crew_swap_label: Label

class ActionIconWidget extends Control:
	var kind := "repair" # repair, fpe, smoke, xray
	var active := false
	var alert := false
	func _draw():
		var c := size * 0.5
		var col := Color(1.0, 0.35, 0.25, 1.0) if alert else (Color(0.95, 0.85, 0.32, 1.0) if active else Color(0.86, 0.88, 0.86, 0.92))
		if kind == "repair":
			# Çekiç / anahtar simgesi
			draw_line(c + Vector2(-12, 12), c + Vector2(6, -6), col, 4.0, true)
			draw_rect(Rect2(c + Vector2(0, -14), Vector2(12, 8)), col, true)
			draw_arc(c + Vector2(-11, 11), 4.5, 0.0, TAU, 16, col, 2.2, true)
		elif kind == "fpe":
			# Yangın söndürücü tüpü
			draw_rect(Rect2(c + Vector2(-7, -6), Vector2(14, 22)), col, true)
			draw_rect(Rect2(c + Vector2(-4, -12), Vector2(8, 6)), col, true)
			draw_line(c + Vector2(-4, -13), c + Vector2(8, -16), col, 2.4, true)
			draw_line(c + Vector2(4, -9), c + Vector2(13, -10), col, 2.0, true)
		elif kind == "smoke":
			# Duman bombası ve bulutlar
			draw_circle(c + Vector2(-9, 2), 6.5, Color(col.r, col.g, col.b, 0.45))
			draw_circle(c + Vector2(9, 2), 6.5, Color(col.r, col.g, col.b, 0.45))
			draw_circle(c + Vector2(0, -4), 7.5, Color(col.r, col.g, col.b, 0.40))
			draw_rect(Rect2(c + Vector2(-5, -4), Vector2(10, 18)), col, true)
			draw_rect(Rect2(c + Vector2(-3, -9), Vector2(6, 5)), col, true)
		elif kind == "xray":
			# Tank X-Ray kesit simgesi
			draw_rect(Rect2(c + Vector2(-14, 1), Vector2(28, 10)), col, false, 2.0)
			draw_rect(Rect2(c + Vector2(-7, -8), Vector2(14, 9)), col, false, 2.0)
			draw_line(c + Vector2(7, -4), c + Vector2(16, -4), col, 2.4, true)
			var dot_col := Color(0.32, 0.92, 0.42, 1.0) if active else col
			draw_circle(c + Vector2(-4, 6), 2.5, dot_col)
			draw_circle(c + Vector2(5, 6), 2.5, dot_col)
			draw_circle(c + Vector2(0, -4), 2.2, dot_col)
var _last_reload_prog := -1.0
var _last_pen_status := -99
var _last_hull_a := -999.0
var _last_turret_a := -999.0
var _minimap_tick := 0
var _last_damage_state := 0

class CrosshairWidget extends Control:
	var reload_progress := 1.0 # 1.0 = hazır, 0.0..0.99 = doluyor
	var pen_status := -1       # -1: normal, 0: kırmızı, 1: yeşil, 2: sarı
	var gunner_sight := false
	var range_m := -1
	var shell_muzzle_speed := 935.0
	var shell_gravity := 9.81
	var shell_drag := 0.025
	var cam_fov_deg := 52.0

	# tank_shell.gd ile birebir aynı fizik entegrasyonuyla hedef mesafedeki düşüş açısını hesaplar.
	func _compute_drop_angle_rad(target_dist_m: float) -> float:
		var dt := 1.0 / float(Engine.physics_ticks_per_second)
		var pos := Vector2.ZERO
		var v := Vector2(maxf(shell_muzzle_speed, 50.0), 0.0)
		var muzzle_ref := maxf(shell_muzzle_speed, 1.0)
		var k_drag := shell_drag / muzzle_ref
		var max_steps := int(5.0 / dt)
		for _i in range(max_steps):
			v.y -= shell_gravity * dt
			var spd := v.length()
			v -= v * clampf(k_drag * spd * dt, 0.0, 0.5)
			pos += v * dt
			if pos.x >= target_dist_m:
				return atan2(-pos.y, maxf(pos.x, 1.0))
		return atan2(-pos.y, maxf(pos.x, 1.0))

	# Açıyı kameranın dikey FOV değerine göre piksele çevirir.
	func _angle_to_px(angle_rad: float) -> float:
		var half_tan := tan(deg_to_rad(clampf(cam_fov_deg, 5.0, 120.0)) * 0.5)
		return (size.y * 0.5) * (tan(angle_rad) / maxf(half_tan, 0.001))

	func _draw():
		var c = size * 0.5
		var r = 21.0

		var cross_col = Color(0.95, 0.98, 0.9, 0.9)
		if pen_status == 1:
			cross_col = Color(0.22, 0.95, 0.30, 0.98)
		elif pen_status == 2:
			cross_col = Color(1.0, 0.85, 0.18, 0.98)
		elif pen_status == 0:
			cross_col = Color(0.95, 0.20, 0.16, 0.98)

		if gunner_sight:
			var ink := Color(0.04, 0.04, 0.05, 0.92)
			var font := ThemeDB.fallback_font
			# Tam ekran dikey & yatay ince siyah nişancı çizgileri
			draw_line(Vector2(c.x, 0.0), Vector2(c.x, c.y - 12.0), ink, 1.4)
			draw_line(Vector2(c.x, c.y + 12.0), Vector2(c.x, size.y), ink, 1.4)
			draw_line(Vector2(0.0, c.y), Vector2(c.x - 12.0, c.y), ink, 1.4)
			draw_line(Vector2(c.x + 12.0, c.y), Vector2(size.x, c.y), ink, 1.4)

			# Gerçek mermi fiziğiyle hesaplanmış dikey mesafe düşüş çentikleri (200..1600 m)
			var drop_dists := [200, 400, 600, 800, 1000, 1200, 1600]
			for idx in range(drop_dists.size()):
				var d_m: int = drop_dists[idx]
				var dy := _angle_to_px(_compute_drop_angle_rad(float(d_m)))
				if dy < 14.0 or dy > size.y * 0.46:
					continue
				var tick_w := 16.0 if idx % 2 == 0 else 10.0
				draw_line(Vector2(c.x - tick_w, c.y + dy), Vector2(c.x + tick_w, c.y + dy), ink, 1.6)
				draw_string(font, Vector2(c.x + tick_w + 6.0, c.y + dy + 4.0), "%d" % (d_m / 100), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ink)

			# Ölçülen hedef mesafesi için dinamik "namluyu buraya kaldırırsan vurur" göstergesi
			if range_m > 0:
				var aim_drop_px := _angle_to_px(_compute_drop_angle_rad(float(range_m)))
				var aim_y := clampf(c.y + aim_drop_px, c.y + 4.0, size.y - 24.0)
				var hold_col := Color(1.0, 0.86, 0.18, 0.96)
				draw_line(Vector2(c.x - 28.0, aim_y), Vector2(c.x + 28.0, aim_y), Color(0.0, 0.0, 0.0, 0.85), 4.0)
				draw_line(Vector2(c.x - 26.0, aim_y), Vector2(c.x + 26.0, aim_y), hold_col, 2.2)
				draw_circle(Vector2(c.x, aim_y), 3.0, hold_col)
				draw_string(font, Vector2(c.x + 34.0, aim_y + 4.0), "▲ %dm" % range_m, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, hold_col)

			# Yatay önleme/sapma çentikleri (8, 16, 24, 32)
			var lead_marks := [8, 16, 24, 32]
			for idx in range(lead_marks.size()):
				var val: int = lead_marks[idx]
				var dx := float(idx + 1) * 44.0
				for side in [-1.0, 1.0]:
					draw_line(Vector2(c.x + side * dx, c.y - 7.0), Vector2(c.x + side * dx, c.y + 7.0), ink, 1.5)
					draw_string(font, Vector2(c.x + side * dx - 7.0, c.y + 20.0), str(val), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)

			# Sol taraf stadiametrik dikey mesafe ölçeği
			var sx: float = c.x - 240.0
			draw_line(Vector2(sx, c.y - 70.0), Vector2(sx, c.y + 70.0), ink, 1.4)
			for si in range(5):
				var sy: float = c.y - 60.0 + float(si) * 30.0
				draw_line(Vector2(sx - 8.0, sy), Vector2(sx + 8.0, sy), ink, 1.4)

			# Üstte anlık mesafe okuması
			if range_m > 0:
				var r_txt := "%d" % range_m
				draw_string(font, Vector2(c.x + 18.0, c.y - 18.0), r_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.95, 0.96, 0.90))

		# Merkez + nişangah (zırh delme göstergesi)
		draw_line(c + Vector2(-8, 0), c + Vector2(-2, 0), cross_col, 2.0)
		draw_line(c + Vector2(2, 0), c + Vector2(8, 0), cross_col, 2.0)
		draw_line(c + Vector2(0, -8), c + Vector2(0, -2), cross_col, 2.0)
		draw_line(c + Vector2(0, 2), c + Vector2(0, 8), cross_col, 2.0)

		if reload_progress >= 0.999:
			# Doluyken gri yuvarlak
			draw_arc(c, r, 0.0, TAU, 40, Color(0.68, 0.70, 0.68, 0.78), 2.2, true)
		else:
			# Ateş edince kırmızı, üzerinden yeşil dolum yayı
			draw_arc(c, r, 0.0, TAU, 40, Color(0.92, 0.20, 0.16, 0.88), 2.4, true)
			if reload_progress > 0.005:
				var start_a = -PI * 0.5
				var end_a = start_a + TAU * reload_progress
				draw_arc(c, r, start_a, end_a, 40, Color(0.28, 0.90, 0.34, 0.96), 2.6, true)

class ShellIconWidget extends Control:
	var shell_kind := 0 # 0: AP, 1: APHE, 2: HE

	func _draw_burst(c: Vector2, outer_r: float, inner_r: float, spikes: int, col_outer: Color, col_inner: Color):
		var pts_out = PackedVector2Array()
		var pts_in = PackedVector2Array()
		for i in range(spikes * 2):
			var a = (float(i) / (spikes * 2)) * TAU - PI * 0.5
			var r = outer_r if i % 2 == 0 else inner_r
			pts_out.append(c + Vector2(cos(a), sin(a)) * r)
			pts_in.append(c + Vector2(cos(a), sin(a)) * (r * 0.62))
		draw_colored_polygon(pts_out, col_outer)
		draw_colored_polygon(pts_in, col_inner)

	func _draw():
		var c = size * 0.5
		if shell_kind == 0:
			# AP: Üstte kinetik delme çizgileri + sivri çelik mermi
			for ang_deg in [-55, -28, 0, 28, 55]:
				var a = deg_to_rad(ang_deg - 90)
				var p1 = Vector2(c.x, c.y - 9) + Vector2(cos(a), sin(a)) * 6.0
				var p2 = Vector2(c.x, c.y - 9) + Vector2(cos(a), sin(a)) * 15.0
				draw_line(p1, p2, Color(0.78, 0.86, 0.94, 0.9), 1.6)
			# Gövde
			var tip = PackedVector2Array([
				Vector2(c.x, c.y - 14),
				Vector2(c.x + 5.5, c.y - 3),
				Vector2(c.x - 5.5, c.y - 3),
			])
			draw_colored_polygon(tip, Color(0.75, 0.80, 0.85))
			draw_rect(Rect2(c.x - 5.5, c.y - 3, 11, 20), Color(0.28, 0.32, 0.36))
			draw_rect(Rect2(c.x - 5.5, c.y + 8, 11, 3), Color(0.75, 0.80, 0.85))
			draw_rect(Rect2(c.x - 5.5, c.y - 3, 11, 20), Color(0.1, 0.12, 0.14), false, 1.2)
		elif shell_kind == 1:
			# APHE: Üstte turuncu-sarı patlama + sarı bantlı delici gövde
			_draw_burst(Vector2(c.x, c.y - 10), 14.0, 7.0, 7, Color(0.98, 0.48, 0.12), Color(1.0, 0.88, 0.3))
			var tip = PackedVector2Array([
				Vector2(c.x, c.y - 12),
				Vector2(c.x + 5.5, c.y - 2),
				Vector2(c.x - 5.5, c.y - 2),
			])
			draw_colored_polygon(tip, Color(0.35, 0.42, 0.32))
			draw_rect(Rect2(c.x - 5.5, c.y - 2, 11, 19), Color(0.24, 0.28, 0.22))
			draw_rect(Rect2(c.x - 5.5, c.y + 2, 11, 3), Color(0.95, 0.8, 0.2))
			draw_rect(Rect2(c.x - 5.5, c.y + 11, 11, 2.5), Color(0.85, 0.3, 0.15))
			draw_rect(Rect2(c.x - 5.5, c.y - 2, 11, 19), Color(0.08, 0.1, 0.08), false, 1.2)
		else:
			# HE: Arkada büyük patlama yıldızı + sarı burunlu yüksek patlayıcı mermi
			_draw_burst(Vector2(c.x, c.y + 1), 21.0, 10.5, 9, Color(0.95, 0.32, 0.1), Color(1.0, 0.78, 0.2))
			var tip = PackedVector2Array([
				Vector2(c.x, c.y - 12),
				Vector2(c.x + 6.0, c.y - 1),
				Vector2(c.x - 6.0, c.y - 1),
			])
			draw_colored_polygon(tip, Color(0.95, 0.82, 0.2))
			draw_rect(Rect2(c.x - 6.0, c.y - 1, 12, 18), Color(0.34, 0.40, 0.24))
			draw_rect(Rect2(c.x - 6.0, c.y + 10, 12, 2.5), Color(0.88, 0.22, 0.15))
			draw_rect(Rect2(c.x - 6.0, c.y - 1, 12, 18), Color(0.08, 0.1, 0.08), false, 1.2)

class TankTopDownWidget extends Control:
	var hull_angle := 0.0
	var turret_angle := 0.0
	var crew_hp := [1.0, 1.0, 1.0, 1.0]
	var modules := {"turret_ring": 1.0, "barrel": 1.0, "left_track": 1.0, "right_track": 1.0, "engine": 1.0, "transmission": 1.0, "ammo_left": 1.0, "ammo_right": 1.0}
	var speed_kmh := 0
	var rpm := 820
	var gear_str := "N"

	func _get_health_color(hp: float) -> Color:
		if hp >= 0.99:
			return Color(0.62, 0.68, 0.72)
		elif hp >= 0.55:
			return Color(0.95, 0.82, 0.16)
		elif hp >= 0.20:
			return Color(0.92, 0.22, 0.16)
		return Color(0.22, 0.04, 0.04)

	func _draw():
		var c = size * 0.5
		# Çok büyük War Thunder dairesel radar HUD'u
		draw_circle(c, 150.0, Color(0.05, 0.07, 0.10, 0.78))
		draw_arc(c, 150.0, 0, TAU, 64, Color(0.38, 0.45, 0.52, 0.72), 2.0)
		draw_arc(c, 110.0, 0, TAU, 56, Color(0.48, 0.55, 0.62, 0.35), 1.4)

		# Tank gövdesi dünya yönüne göre döner
		draw_set_transform(c, -hull_angle, Vector2.ONE)
		# Paletler (4 kademeli hasar rengi)
		var lt_col = Color(0.16, 0.17, 0.18) if modules.get("left_track", 1.0) >= 0.99 else _get_health_color(modules.get("left_track", 1.0))
		var rt_col = Color(0.16, 0.17, 0.18) if modules.get("right_track", 1.0) >= 0.99 else _get_health_color(modules.get("right_track", 1.0))
		draw_rect(Rect2(-52, -74, 18, 148), lt_col)
		draw_rect(Rect2(34, -74, 18, 148), rt_col)
		# Gövde
		draw_rect(Rect2(-34, -70, 68, 140), Color(0.20, 0.24, 0.22, 0.94))
		draw_rect(Rect2(-34, -70, 68, 140), Color(0.60, 0.68, 0.60, 0.8), false, 1.8)
		# Ön şanzıman & Arka motor + radyatörler
		draw_rect(Rect2(-18, -63, 36, 18), _get_health_color(modules.get("transmission", 1.0)))
		draw_rect(Rect2(-20, 31, 40, 30), _get_health_color(modules.get("engine", 1.0)))
		draw_rect(Rect2(-29, 35, 7, 22), Color(0.55, 0.60, 0.64, 0.85))
		draw_rect(Rect2(22, 35, 7, 22), Color(0.55, 0.60, 0.64, 0.85))
		# Sol & Sağ Mühimmat rafları
		for side in [-1, 1]:
			var rx = -31.0 if side < 0 else 21.0
			var a_hp = modules.get("ammo_left" if side < 0 else "ammo_right", 1.0)
			var a_col = Color(0.75, 0.62, 0.24, 0.9) if a_hp >= 0.99 else _get_health_color(a_hp)
			draw_rect(Rect2(rx, -18, 10, 36), a_col)
			for rr in range(4):
				draw_circle(Vector2(rx + 5.0, -13 + rr * 9), 2.4, Color(0.98, 0.88, 0.45))

		# Taret halkası
		draw_arc(Vector2(0, -3), 27.0, 0, TAU, 32, _get_health_color(modules.get("turret_ring", 1.0)), 2.8)

		# Mürettebat figürleri (4 kademeli hasar rengi)
		var crew_pts = [Vector2(-10, -36), Vector2(-14, -3), Vector2(14, -3), Vector2(0, 20), Vector2(12, -35)]
		var alive_cnt := 0
		for ci in range(min(crew_hp.size(), crew_pts.size())):
			if crew_hp[ci] >= 0.20:
				alive_cnt += 1
			var col = _get_health_color(crew_hp[ci])
			draw_circle(crew_pts[ci] + Vector2(0, -3), 5.2, col)
			draw_rect(Rect2(crew_pts[ci].x - 6.5, crew_pts[ci].y + 2, 13, 6.5), col)

		# Taret ve namlu
		draw_set_transform(c, -turret_angle, Vector2.ONE)
		var b_hp = modules.get("barrel", 1.0)
		var barrel_col = Color(0.86, 0.92, 0.82, 0.96) if b_hp >= 0.99 else _get_health_color(b_hp)
		draw_line(Vector2.ZERO, Vector2(0, -106), barrel_col, 6.0)
		draw_circle(Vector2.ZERO, 23.0, Color(0.34, 0.42, 0.34, 0.84))
		draw_arc(Vector2.ZERO, 23.0, 0, TAU, 32, Color(0.78, 0.88, 0.74), 1.8)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		var font = ThemeDB.fallback_font
		draw_circle(Vector2(36, c.y + 12), 7.5, Color(0.9, 0.92, 0.9))
		draw_rect(Rect2(26, c.y + 19, 20, 9), Color(0.9, 0.92, 0.9))
		draw_string(font, Vector2(52, c.y + 24), "%d" % alive_cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(0.95, 0.95, 0.95))

		var info_col = Color(0.94, 0.96, 0.92)
		var sh_col = Color(0, 0, 0, 0.85)
		var lines = ["%s %s" % [tr("UI_DRIVE_GEAR"), gear_str], "RPM %d" % rpm, "%s %d km/h" % [tr("UI_DRIVE_SPEED"), speed_kmh]]
		for li in range(3):
			var ly = size.y - 46 + li * 20
			draw_string(font, Vector2(7, ly + 1), lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, sh_col)
			draw_string(font, Vector2(6, ly), lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, info_col)

class MinimapWidget extends Control:
	var arena_half := 900.0
	var terrain_tex: Texture2D = null
	var road_paths: Array = []
	var rail_paths: Array = []
	var building_rects: Array[Rect2] = []
	var bunker_rects: Array[Rect2] = []
	var tank_pos := Vector3.ZERO
	var tank_yaw := 0.0
	var turret_world_yaw := 0.0
	var target_positions: Array[Vector3] = []
	var ally_positions: Array[Vector3] = []
	var ally_spawns: Array = []
	var enemy_spawns: Array = []
	var capture_zones: Array = []
	var spawn_camp_alert := false

	func _to_map(wx: float, wz: float) -> Vector2:
		var nx = (wx + arena_half) / (arena_half * 2.0)
		var nz = (wz + arena_half) / (arena_half * 2.0)
		return Vector2(nx * size.x, nz * size.y)

	func _draw():
		# 1. Gerçek arazi yükseklik ve yeşillik dokusu (ağaçlar yok)
		if terrain_tex != null:
			draw_texture_rect(terrain_tex, Rect2(Vector2.ZERO, size), false)
		else:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.22, 0.13, 0.92))

		# Draw the same paths used by the world geometry.
		for path: PackedVector2Array in road_paths:
			var points := PackedVector2Array()
			for p in path:
				points.append(_to_map(p.x, p.y))
			if points.size() >= 2:
				draw_polyline(points, Color(0.25, 0.24, 0.20), maxf(1.5, 15.0 / (arena_half * 2.0) * size.x), true)
				draw_polyline(points, Color(0.57, 0.51, 0.36), maxf(1.0, 11.0 / (arena_half * 2.0) * size.x), true)
		for path: PackedVector2Array in rail_paths:
			var points := PackedVector2Array()
			for p in path:
				points.append(_to_map(p.x, p.y))
			if points.size() >= 2:
				draw_polyline(points, Color(0.22, 0.23, 0.22), maxf(1.5, 7.0 / (arena_half * 2.0) * size.x), true)
				draw_polyline(points, Color(0.47, 0.46, 0.41), 1.0, true)

		# 3. Binalar (gölgeli ve çatı detaylı)
		for r in building_rects:
			var tl = _to_map(r.position.x, r.position.y)
			var br = _to_map(r.end.x, r.end.y)
			var rect = Rect2(tl, br - tl)
			draw_rect(Rect2(rect.position + Vector2(1.5, 1.5), rect.size), Color(0.05, 0.06, 0.05, 0.6))
			draw_rect(rect, Color(0.42, 0.43, 0.44, 0.95))
			draw_rect(rect, Color(0.24, 0.25, 0.26, 0.9), false, 1.0)

		# 4. Sığınaklar
		for r in bunker_rects:
			var tl = _to_map(r.position.x, r.position.y)
			var br = _to_map(r.end.x, r.end.y)
			draw_rect(Rect2(tl, br - tl), Color(0.36, 0.36, 0.33, 0.9))

		# 4b. Ele geçirme bölgeleri (A / B / C)
		var z_font = ThemeDB.fallback_font
		for z in capture_zones:
			var z_pos: Vector3 = z["pos"]
			var zp = _to_map(z_pos.x, z_pos.z)
			var zr = float(z["radius"]) / (arena_half * 2.0) * size.x
			var owner: int = int(z["owner"])
			var z_col := Color(0.30, 0.70, 1.0, 0.85) if owner > 0 else (Color(1.0, 0.30, 0.25, 0.85) if owner < 0 else Color(0.90, 0.92, 0.95, 0.78))
			draw_circle(zp, zr, Color(z_col.r, z_col.g, z_col.b, 0.16))
			draw_arc(zp, zr, 0, TAU, 24, z_col, 1.6)
			draw_string(z_font, zp + Vector2(-4, 5), str(z["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, z_col)

		# 4c. Spawn üsleri ve spawn kamp uyarısı
		var blink := (Time.get_ticks_msec() / 250) % 2 == 0
		for sp in ally_spawns:
			var sp_p := _to_map(sp.x, sp.z)
			draw_rect(Rect2(sp_p - Vector2(4, 4), Vector2(8, 8)), Color(0.25, 0.65, 1.0, 0.9))
			if spawn_camp_alert and blink:
				var alert_r := 75.0 / (arena_half * 2.0) * size.x
				draw_arc(sp_p, alert_r, 0, TAU, 20, Color(1.0, 0.18, 0.15, 0.92), 2.0)
		for sp in enemy_spawns:
			var sp_p := _to_map(sp.x, sp.z)
			draw_rect(Rect2(sp_p - Vector2(4, 4), Vector2(8, 8)), Color(0.95, 0.25, 0.20, 0.9))

		# 5. Hedefler ve dost botlar
		for ap in ally_positions:
			draw_circle(_to_map(ap.x, ap.z), 3.2, Color(0.35, 0.78, 1.0))
		for tp in target_positions:
			var mp = _to_map(tp.x, tp.z)
			draw_circle(mp, 3.5, Color(0.95, 0.22, 0.15))
			draw_arc(mp, 4.8, 0, TAU, 12, Color(1.0, 0.65, 0.25, 0.75), 1.0)

		# 6. Tank konumu, görüş konisi ve gövde yönü
		var me = _to_map(tank_pos.x, tank_pos.z)
		var aim_dir = Vector2(-sin(turret_world_yaw), -cos(turret_world_yaw))
		draw_line(me, me + aim_dir * 26.0, Color(0.95, 0.95, 0.55, 0.85), 1.6)

		var fwd = Vector2(-sin(tank_yaw), -cos(tank_yaw))
		var right = Vector2(fwd.y, -fwd.x)
		var tri = PackedVector2Array([
			me + fwd * 8.5,
			me - fwd * 5.5 + right * 5.0,
			me - fwd * 5.5 - right * 5.0,
		])
		draw_colored_polygon(tri, Color(0.42, 0.95, 0.42))

		draw_rect(Rect2(Vector2.ZERO, size), Color(0.42, 0.48, 0.40, 0.85), false, 2.0)

func _ready():
	zoom_vignette = ColorRect.new()
	zoom_vignette.color = Color(0, 0, 0, 0.0)
	zoom_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	zoom_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(zoom_vignette)

	crosshair = CrosshairWidget.new()
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(crosshair)

	_build_bottom_left_panel()
	_build_bottom_center_ammo()
	_build_bottom_right_minimap()
	_build_corner_micro_labels()
	_build_status_overlays()
	_build_top_right_hitcam()

func _build_top_right_hitcam():
	hitcam_panel = PanelContainer.new()
	hitcam_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hitcam_panel.visible = false
	hitcam_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	hitcam_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hitcam_panel.offset_left = -388
	hitcam_panel.offset_right = -18
	hitcam_panel.offset_top = 18
	hitcam_panel.offset_bottom = 264

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.04, 0.94)
	sb.border_color = Color(0.40, 0.46, 0.42, 0.8)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(4)
	hitcam_panel.add_theme_stylebox_override("panel", sb)
	add_child(hitcam_panel)

	var overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.custom_minimum_size = Vector2(360, 236)
	hitcam_panel.add_child(overlay)

	var svc = SubViewportContainer.new()
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	svc.stretch = true
	overlay.add_child(svc)

	hitcam_viewport = SubViewport.new()
	hitcam_viewport.own_world_3d = true
	hitcam_viewport.transparent_bg = true
	hitcam_viewport.size = Vector2i(360, 236)
	hitcam_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	svc.add_child(hitcam_viewport)

	var root = Node3D.new()
	hitcam_viewport.add_child(root)

	var light = DirectionalLight3D.new()
	light.rotation = Vector3(deg_to_rad(-42), deg_to_rad(35), 0)
	light.light_energy = 1.6
	root.add_child(light)

	hitcam_cam = Camera3D.new()
	hitcam_cam.fov = 48.0
	root.add_child(hitcam_cam)

	var ghost_mat = StandardMaterial3D.new()
	ghost_mat.albedo_color = Color(0.28, 0.34, 0.28, 0.34)
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var hull_m = MeshInstance3D.new()
	var hbox = BoxMesh.new()
	hbox.size = Vector3(4.8, 1.35, 7.2)
	hull_m.mesh = hbox
	hull_m.material_override = ghost_mat
	hull_m.position.y = 0.95
	root.add_child(hull_m)

	hitcam_turret_pivot = Node3D.new()
	hitcam_turret_pivot.position = Vector3(0, 2.3, -0.15)
	root.add_child(hitcam_turret_pivot)

	var tur_m = MeshInstance3D.new()
	var tbox = BoxMesh.new()
	tbox.size = Vector3(2.7, 0.95, 3.1)
	tur_m.mesh = tbox
	tur_m.material_override = ghost_mat
	hitcam_turret_pivot.add_child(tur_m)

	var bar_m = MeshInstance3D.new()
	var bcyl = CylinderMesh.new()
	bcyl.top_radius = 0.14
	bcyl.bottom_radius = 0.14
	bcyl.height = 4.6
	bar_m.mesh = bcyl
	bar_m.rotation.x = deg_to_rad(90)
	bar_m.position = Vector3(0, 0.05, -3.45)
	bar_m.material_override = ghost_mat
	hitcam_turret_pivot.add_child(bar_m)

	hitcam_alive_mat = StandardMaterial3D.new()
	hitcam_alive_mat.albedo_color = Color(0.68, 0.74, 0.78)
	hitcam_alive_mat.emission_enabled = true
	hitcam_alive_mat.emission = Color(0.25, 0.35, 0.30)
	hitcam_alive_mat.emission_energy_multiplier = 0.7

	hitcam_dead_mat = StandardMaterial3D.new()
	hitcam_dead_mat.albedo_color = Color(0.95, 0.2, 0.15)
	hitcam_dead_mat.emission_enabled = true
	hitcam_dead_mat.emission = Color(0.95, 0.15, 0.1)
	hitcam_dead_mat.emission_energy_multiplier = 1.9

	hitcam_ammo_mat = StandardMaterial3D.new()
	hitcam_ammo_mat.albedo_color = Color(0.82, 0.70, 0.30)
	hitcam_ammo_mat.emission_enabled = true
	hitcam_ammo_mat.emission = Color(0.45, 0.35, 0.1)
	hitcam_ammo_mat.emission_energy_multiplier = 0.5
	hitcam_ammo_hit_mat = hitcam_dead_mat
	_hitcam_crew_mats = [
		GameMaterials.make_mat(Color(0.62, 0.68, 0.72), 0.35, 0.1, Color(0.62, 0.68, 0.72), 0.7),
		GameMaterials.make_mat(Color(0.95, 0.82, 0.16), 0.35, 0.1, Color(0.95, 0.82, 0.16), 1.5),
		GameMaterials.make_mat(Color(0.92, 0.22, 0.16), 0.35, 0.1, Color(0.92, 0.22, 0.16), 1.5),
		GameMaterials.make_mat(Color(0.22, 0.04, 0.04), 0.35, 0.1, Color(0.22, 0.04, 0.04), 1.5),
	]

	var crew_pos = [
		Vector3(-0.45, 1.05, -2.45),
		Vector3(-0.82, 2.30, -0.4),
		Vector3(0.82, 2.30, -0.3),
		Vector3(0.0, 2.58, 1.05),
		Vector3(0.75, 1.05, -2.35),
	]
	for i in range(crew_pos.size()):
		var p: Vector3 = crew_pos[i]
		var cm = MeshInstance3D.new()
		var cap = CapsuleMesh.new()
		cap.radius = 0.28
		cap.height = 0.85
		cm.mesh = cap
		if i >= 1 and i <= 3:
			cm.position = p - hitcam_turret_pivot.position
			hitcam_turret_pivot.add_child(cm)
		else:
			cm.position = p
			root.add_child(cm)
		cm.material_override = hitcam_alive_mat
		hitcam_crew_meshes.append(cm)

	for side in [-1, 1]:
		var am = MeshInstance3D.new()
		var abox = BoxMesh.new()
		abox.size = Vector3(0.48, 0.52, 1.3)
		am.mesh = abox
		am.position = Vector3(1.45 * side, 1.02, -0.4)
		am.material_override = hitcam_ammo_mat
		root.add_child(am)
		hitcam_ammo_meshes.append(am)

	var ray_mat = StandardMaterial3D.new()
	ray_mat.albedo_color = Color(1.0, 0.82, 0.25)
	ray_mat.emission_enabled = true
	ray_mat.emission = Color(1.0, 0.65, 0.1)
	ray_mat.emission_energy_multiplier = 3.0

	hitcam_shell_root = Node3D.new()
	root.add_child(hitcam_shell_root)

	# 3 mermi tipi için özel 3D modeller (AP, APHE, HE)
	var shell_defs = [
		[Color(0.24, 0.27, 0.30), Color(0.75, 0.45, 0.2), Color(0.75, 0.80, 0.85), Color(0.75, 0.92, 1.0), 0.015, 0.45],
		[Color(0.24, 0.28, 0.21), Color(0.95, 0.8, 0.2), Color(0.32, 0.36, 0.28), Color(1.0, 0.85, 0.35), 0.015, 0.38],
		[Color(0.32, 0.37, 0.22), Color(0.88, 0.22, 0.15), Color(0.95, 0.82, 0.22), Color(1.0, 0.45, 0.15), 0.055, 0.28],
	]
	for sd in shell_defs:
		var s_node = Node3D.new()
		s_node.rotation.x = deg_to_rad(-90)
		s_node.visible = false
		hitcam_shell_root.add_child(s_node)

		var sb_m = MeshInstance3D.new()
		var sbc = CylinderMesh.new()
		sbc.top_radius = 0.13; sbc.bottom_radius = 0.13; sbc.height = 0.72
		sb_m.mesh = sbc
		var sb_mat = StandardMaterial3D.new()
		sb_mat.albedo_color = sd[0]; sb_mat.metallic = 0.7; sb_mat.roughness = 0.35
		sb_m.material_override = sb_mat
		s_node.add_child(sb_m)

		var bd_m = MeshInstance3D.new()
		var bdc = CylinderMesh.new()
		bdc.top_radius = 0.14; bdc.bottom_radius = 0.14; bdc.height = 0.10
		bd_m.mesh = bdc
		var bd_mat = StandardMaterial3D.new()
		bd_mat.albedo_color = sd[1]; bd_mat.metallic = 0.5
		bd_m.material_override = bd_mat
		bd_m.position.y = -0.20
		s_node.add_child(bd_m)

		var ns_m = MeshInstance3D.new()
		var nsc = CylinderMesh.new()
		nsc.top_radius = sd[4]; nsc.bottom_radius = 0.13; nsc.height = sd[5]
		ns_m.mesh = nsc
		var ns_mat = StandardMaterial3D.new()
		ns_mat.albedo_color = sd[2]; ns_mat.metallic = 0.65; ns_mat.roughness = 0.3
		ns_m.material_override = ns_mat
		ns_m.position.y = 0.36 + sd[5] * 0.5
		s_node.add_child(ns_m)

		var tr_m = MeshInstance3D.new()
		var trc = CylinderMesh.new()
		trc.top_radius = 0.08; trc.bottom_radius = 0.08; trc.height = 0.55
		tr_m.mesh = trc
		var tr_mat = StandardMaterial3D.new()
		tr_mat.albedo_color = sd[3]; tr_mat.emission_enabled = true; tr_mat.emission = sd[3]; tr_mat.emission_energy_multiplier = 3.0
		tr_m.material_override = tr_mat
		tr_m.position.y = -0.60
		s_node.add_child(tr_m)

		hitcam_shell_variants.append(s_node)

	hitcam_impact_mesh = MeshInstance3D.new()
	var isph = SphereMesh.new()
	isph.radius = 0.34
	isph.height = 0.68
	hitcam_impact_mesh.mesh = isph
	hitcam_impact_mesh.material_override = ray_mat
	root.add_child(hitcam_impact_mesh)

	for si in range(6):
		var sm = MeshInstance3D.new()
		var sc = CylinderMesh.new()
		sc.top_radius = 0.02
		sc.bottom_radius = 0.05
		sc.height = 3.2
		sm.mesh = sc
		sm.material_override = ray_mat
		sm.visible = false
		root.add_child(sm)
		hitcam_spall_meshes.append(sm)

	hitcam_title = Label.new()
	hitcam_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hitcam_title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hitcam_title.offset_top = 6
	hitcam_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hitcam_title.add_theme_font_size_override("font_size", 20)
	hitcam_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	hitcam_title.add_theme_constant_override("shadow_offset_x", 2)
	hitcam_title.add_theme_constant_override("shadow_offset_y", 2)
	overlay.add_child(hitcam_title)

	hitcam_mods_label = Label.new()
	hitcam_mods_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hitcam_mods_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hitcam_mods_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hitcam_mods_label.offset_left = 8
	hitcam_mods_label.offset_top = -28
	hitcam_mods_label.offset_bottom = -6
	hitcam_mods_label.add_theme_font_size_override("font_size", 13)
	hitcam_mods_label.add_theme_color_override("font_color", Color(0.95, 0.28, 0.22))
	overlay.add_child(hitcam_mods_label)

	hitcam_crew_label = Label.new()
	hitcam_crew_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hitcam_crew_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hitcam_crew_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hitcam_crew_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hitcam_crew_label.offset_right = -8
	hitcam_crew_label.offset_top = -30
	hitcam_crew_label.offset_bottom = -6
	hitcam_crew_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hitcam_crew_label.add_theme_font_size_override("font_size", 18)
	hitcam_crew_label.add_theme_color_override("font_color", Color(0.95, 0.28, 0.22))
	overlay.add_child(hitcam_crew_label)

func show_hitcam(penetrated: bool, ricocheted: bool, ammo_hit: bool, killed: bool, shell_id: String, local_hit: Vector3, local_dir: Vector3, crew_hp: Array, _knocked_names: Array, damaged_mods: Array, hit_ammo_sides: Array = [], turret_yaw := 0.0):
	hitcam_panel.visible = true
	hitcam_timer = 6.0
	hitcam_anim_t = 0.0
	hitcam_hit_pos = local_hit
	hitcam_hit_dir = local_dir.normalized()
	hitcam_pen = penetrated
	hitcam_ric = ricocheted
	hitcam_ammo_hit = ammo_hit
	hitcam_turret_pivot.rotation.y = turret_yaw

	var s_idx = 0 if shell_id == "AP" else (1 if shell_id == "APHE" else 2)
	for vi in range(hitcam_shell_variants.size()):
		hitcam_shell_variants[vi].visible = (vi == s_idx)

	var alive_count := 0
	var total_crew := crew_hp.size()
	for i in range(hitcam_crew_meshes.size()):
		if i < total_crew:
			hitcam_crew_meshes[i].visible = true
			if crew_hp[i] >= 0.20:
				alive_count += 1
			var hp: float = crew_hp[i]
			var tier := 0 if hp >= 0.99 else (1 if hp >= 0.55 else (2 if hp >= 0.20 else 3))
			hitcam_crew_meshes[i].material_override = _hitcam_crew_mats[tier]
		else:
			hitcam_crew_meshes[i].visible = false
	for ai in range(hitcam_ammo_meshes.size()):
		var side_hit: bool = hit_ammo_sides[ai] if ai < hit_ammo_sides.size() else ammo_hit
		hitcam_ammo_meshes[ai].material_override = hitcam_ammo_hit_mat if side_hit else hitcam_ammo_mat

	hitcam_impact_mesh.position = local_hit
	hitcam_impact_mesh.visible = false
	for sm in hitcam_spall_meshes:
		sm.visible = false

	var side_vec = (-hitcam_hit_dir + Vector3(0.55 if local_hit.x >= 0 else -0.55, 0.35, 0.0)).normalized()
	hitcam_cam.position = local_hit + side_vec * 5.2
	hitcam_cam.look_at(local_hit, Vector3.UP)

	if ricocheted:
		hitcam_title.text = "SEKTİ!"
		hitcam_title.add_theme_color_override("font_color", Color(1.0, 0.78, 0.25))
	elif ammo_hit:
		hitcam_title.text = "MÜHİMMAT PATLAMASI!"
		hitcam_title.add_theme_color_override("font_color", Color(0.98, 0.22, 0.16))
	elif killed:
		hitcam_title.text = "MÜRETTEBAT YOK EDİLDİ"
		hitcam_title.add_theme_color_override("font_color", Color(0.98, 0.20, 0.15))
	elif penetrated:
		hitcam_title.text = "ZIRH DELİNDİ"
		hitcam_title.add_theme_color_override("font_color", Color(0.45, 0.95, 0.45))
	else:
		hitcam_title.text = "DELİNEMEDİ!"
		hitcam_title.add_theme_color_override("font_color", Color(0.95, 0.35, 0.28))

	hitcam_mods_label.text = " • ".join(damaged_mods) if not damaged_mods.is_empty() else ""
	hitcam_crew_label.text = "%d / %d" % [alive_count, total_crew]

func _safe_up(dir: Vector3) -> Vector3:
	return Vector3.RIGHT if absf(dir.normalized().y) > 0.98 else Vector3.UP

func _update_hitcam_anim(delta: float):
	hitcam_anim_t += delta
	# Çok yavaş çekim mermi uçuşu (0.0 -> 2.6 sn)
	var fly_t = clamp(hitcam_anim_t / 2.6, 0.0, 1.0)
	var start_pt = hitcam_hit_pos - hitcam_hit_dir * 6.0

	if fly_t < 1.0:
		var cur_p = start_pt.lerp(hitcam_hit_pos, fly_t)
		hitcam_shell_root.visible = true
		hitcam_shell_root.position = cur_p
		hitcam_shell_root.look_at_from_position(cur_p, hitcam_hit_pos + hitcam_hit_dir, _safe_up(hitcam_hit_dir))
	else:
		hitcam_impact_mesh.visible = true
		var post_t = clamp((hitcam_anim_t - 2.6) / 1.5, 0.0, 1.0)
		hitcam_impact_mesh.scale = Vector3.ONE * lerp(0.45, 1.8 if hitcam_ammo_hit else 1.2, post_t)

		if hitcam_ric:
			var bounce_dir = (hitcam_hit_dir + Vector3(0, 0.7, 0)).normalized()
			var bp = hitcam_hit_pos + bounce_dir * (post_t * 5.0)
			hitcam_shell_root.position = bp
			hitcam_shell_root.look_at_from_position(bp, bp + bounce_dir, _safe_up(bounce_dir))
		elif hitcam_pen:
			hitcam_shell_root.visible = false
			var spall_len = lerp(0.08, 1.0, post_t)
			for i in range(hitcam_spall_meshes.size()):
				var sm = hitcam_spall_meshes[i]
				sm.visible = true
				var ang = (float(i) / hitcam_spall_meshes.size()) * TAU
				var spread_vec = Vector3(cos(ang) * 0.42, sin(ang) * 0.35, 0.0)
				var s_dir = (hitcam_hit_dir + spread_vec).normalized()
				var mid = hitcam_hit_pos + s_dir * (1.6 * spall_len)
				sm.scale = Vector3(1.0, spall_len, 1.0)
				sm.position = mid
				sm.look_at_from_position(mid, hitcam_hit_pos + s_dir * 3.4, _safe_up(s_dir))
				sm.rotate_object_local(Vector3.RIGHT, deg_to_rad(90))
		else:
			hitcam_shell_root.visible = false

func _build_bottom_left_panel():
	tank_diagram = TankTopDownWidget.new()
	tank_diagram.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tank_diagram.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	tank_diagram.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tank_diagram.offset_left = 14
	tank_diagram.offset_right = 344
	tank_diagram.offset_top = -414
	tank_diagram.offset_bottom = -84
	add_child(tank_diagram)

func _make_key_badge(key_text: String) -> PanelContainer:
	var badge = PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.custom_minimum_size = Vector2(56, 17)
	var bsb = StyleBoxFlat.new()
	bsb.bg_color = Color(0.08, 0.10, 0.11, 0.78)
	bsb.set_corner_radius_all(2)
	badge.add_theme_stylebox_override("panel", bsb)
	var lbl = Label.new()
	lbl.text = key_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.95, 0.92))
	badge.add_child(lbl)
	return badge

func _make_action_slot_style() -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.09, 0.80)
	sb.border_color = Color(0.34, 0.38, 0.36, 0.72)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(3)
	return sb

func _make_slot_count_label() -> Label:
	var lbl = Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	lbl.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	lbl.grow_vertical = Control.GROW_DIRECTION_BEGIN
	lbl.offset_left = -46
	lbl.offset_right = -4
	lbl.offset_top = -18
	lbl.offset_bottom = -2
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 0.94, 0.95))
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	lbl.add_theme_constant_override("outline_size", 3)
	return lbl

func _make_top_ammo_bar(label_text: String) -> Dictionary:
	var panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = Vector2(148, 20)
	var psb = StyleBoxFlat.new()
	psb.bg_color = Color(0.06, 0.08, 0.09, 0.76)
	psb.set_corner_radius_all(2)
	psb.content_margin_left = 6
	psb.content_margin_right = 6
	panel.add_theme_stylebox_override("panel", psb)
	var row = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	panel.add_child(row)
	var lbl = Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(46, 0)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", Color(0.90, 0.92, 0.90, 0.95))
	row.add_child(lbl)
	var bar = ProgressBar.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = Vector2(80, 7)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.max_value = 1.0
	bar.value = 1.0
	bar.show_percentage = false
	var bg = StyleBoxFlat.new()
	bg.bg_color = Color(0.20, 0.22, 0.22, 0.85)
	var fill = StyleBoxFlat.new()
	fill.bg_color = Color(0.92, 0.94, 0.92, 0.95)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)
	return {"panel": panel, "bar": bar, "label": lbl}

func _build_bottom_center_ammo():
	var tank_class := str(get_tree().root.get_meta("selected_tank_class", "medium"))
	var shells: Array = VehicleData.SHELL_SETS.get(tank_class, VehicleData.SHELL_SETS["medium"])

	var root_v = VBoxContainer.new()
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	root_v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	root_v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root_v.offset_top = -126
	root_v.offset_bottom = -20
	root_v.alignment = BoxContainer.ALIGNMENT_END
	root_v.add_theme_constant_override("separation", 5)
	add_child(root_v)

	# Mürettebat koltuk değişimi bildirimi (aktifken görünür)
	crew_swap_label = Label.new()
	crew_swap_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crew_swap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crew_swap_label.add_theme_font_size_override("font_size", 12)
	crew_swap_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.30))
	crew_swap_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	crew_swap_label.add_theme_constant_override("outline_size", 3)
	crew_swap_label.visible = false
	root_v.add_child(crew_swap_label)

	# Üstteki ikili mühimmat barları (Ana top + MG)
	var ammo_row = HBoxContainer.new()
	ammo_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ammo_row.add_theme_constant_override("separation", 6)
	root_v.add_child(ammo_row)
	var top_info = _make_top_ammo_bar("TOP 60")
	main_ammo_bar = top_info["bar"]
	main_ammo_label = top_info["label"]
	ammo_row.add_child(top_info["panel"])
	var mg_info = _make_top_ammo_bar("MG 1000")
	mg_ammo_bar = mg_info["bar"]
	mg_ammo_label = mg_info["label"]
	ammo_row.add_child(mg_info["panel"])

	# Alt aksiyon çubuğu (sadece projede bulunan özellikler: 1/2/3 Mermi, R Tamir, 6 FPE, G Duman, O X-Ray)
	var hbox = HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 4)
	root_v.add_child(hbox)

	for i in range(shells.size()):
		var col = VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override("separation", 2)
		col.add_child(_make_key_badge(str(i + 1)))

		var slot = PanelContainer.new()
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.custom_minimum_size = Vector2(56, 56)
		var sb = _make_action_slot_style()
		slot.add_theme_stylebox_override("panel", sb)

		var inner = Control.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.custom_minimum_size = Vector2(52, 52)
		slot.add_child(inner)

		var icon = ShellIconWidget.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var shell_id := str(shells[i].get("id", "AP"))
		icon.shell_kind = 1 if shell_id == "APHE" else (2 if shell_id == "HE" else 0)
		inner.add_child(icon)

		var count_lbl = _make_slot_count_label()
		count_lbl.text = shell_id
		inner.add_child(count_lbl)
		shell_count_labels.append(count_lbl)

		col.add_child(slot)
		hbox.add_child(col)
		shell_borders.append(sb)

	var actions := [
		{"id": "repair", "key": "R", "init": ""},
		{"id": "fpe", "key": "6", "init": "2"},
		{"id": "smoke", "key": "G", "init": "2"},
		{"id": "xray", "key": "O", "init": ""},
	]
	for act in actions:
		var a_id: String = act["id"]
		var col = VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override("separation", 2)
		col.add_child(_make_key_badge(act["key"]))

		var slot = PanelContainer.new()
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.custom_minimum_size = Vector2(56, 56)
		var sb = _make_action_slot_style()
		slot.add_theme_stylebox_override("panel", sb)

		var inner = Control.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.custom_minimum_size = Vector2(52, 52)
		slot.add_child(inner)

		var icon = ActionIconWidget.new()
		icon.kind = a_id
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.add_child(icon)

		var count_lbl = _make_slot_count_label()
		count_lbl.text = act["init"]
		inner.add_child(count_lbl)

		col.add_child(slot)
		hbox.add_child(col)
		action_borders[a_id] = sb
		action_badges[a_id] = icon
		action_counts[a_id] = count_lbl

func _build_bottom_right_minimap():
	minimap = MinimapWidget.new()
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	minimap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	minimap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	minimap.offset_left = -313
	minimap.offset_right = -18
	minimap.offset_top = -387
	minimap.offset_bottom = -92
	add_child(minimap)

func update_hud(
	reload_timer: float,
	reload_total: float,
	pen_status: int,
	speed_mps: float,
	rpm: int,
	gear_str: String,
	tank_pos: Vector3,
	tank_yaw: float,
	turret_world_yaw: float,
	crew_hp: Array,
	modules: Dictionary,
	shell_idx: int,
	zoom_t: float,
	world_node: Node,
	gunner_sight := false,
	aim_dist_m := -1,
	shell_spec: Dictionary = {},
	cam_fov_deg := 52.0
):
	zoom_vignette.color.a = lerp(0.0, 0.42 if gunner_sight else 0.30, zoom_t)

	if damage_indicator_timer > 0.0:
		damage_indicator_timer = max(0.0, damage_indicator_timer - get_physics_process_delta_time())
		damage_indicator.queue_redraw()
		if damage_indicator_timer <= 0.0:
			damage_indicator.visible = false

	var player_node = get_tree().get_first_node_in_group("player")
	if is_instance_valid(player_node) and "is_repairing" in player_node and player_node.is_repairing:
		var prog = 1.0 - clamp(player_node.repair_timer / max(player_node.repair_duration, 0.01), 0.0, 1.0)
		repair_label.text = "TAMİR EDİLİYOR... (%.1f sn)" % max(player_node.repair_timer, 0.0)
		repair_label.visible = true
		repair_bar.value = prog
		repair_bar.visible = true
	else:
		repair_label.visible = false
		repair_bar.visible = false

	# Crosshair dolum halkası + zırh delme rengi + optik retikül
	var new_prog = 1.0 if reload_timer <= 0.0 else clamp(1.0 - (reload_timer / max(reload_total, 0.001)), 0.0, 1.0)
	var new_spd := float(shell_spec.get("muzzle_speed", crosshair.shell_muzzle_speed))
	var new_grav := float(shell_spec.get("gravity", crosshair.shell_gravity))
	var new_drag := float(shell_spec.get("drag", crosshair.shell_drag))
	if abs(new_prog - _last_reload_prog) > 0.004 or pen_status != _last_pen_status or crosshair.gunner_sight != gunner_sight or crosshair.range_m != aim_dist_m or absf(crosshair.cam_fov_deg - cam_fov_deg) > 0.25 or absf(crosshair.shell_muzzle_speed - new_spd) > 1.0:
		_last_reload_prog = new_prog
		_last_pen_status = pen_status
		crosshair.reload_progress = new_prog
		crosshair.pen_status = pen_status
		crosshair.gunner_sight = gunner_sight
		crosshair.range_m = aim_dist_m
		crosshair.shell_muzzle_speed = new_spd
		crosshair.shell_gravity = new_grav
		crosshair.shell_drag = new_drag
		crosshair.cam_fov_deg = cam_fov_deg
		crosshair.queue_redraw()

	# Sol alt: büyük dairesel tank diyagramı + modüller + hız/RPM/vites
	var kmh = abs(int(round(speed_mps * 3.6)))
	tank_diagram.crew_hp = crew_hp
	tank_diagram.modules = modules
	var damage_state := hash([crew_hp, modules])
	if damage_state != _last_damage_state or abs(tank_yaw - _last_hull_a) > 0.005 or abs(turret_world_yaw - _last_turret_a) > 0.005 or kmh != tank_diagram.speed_kmh or rpm != tank_diagram.rpm or gear_str != tank_diagram.gear_str:
		_last_damage_state = damage_state
		_last_hull_a = tank_yaw
		_last_turret_a = turret_world_yaw
		tank_diagram.hull_angle = tank_yaw
		tank_diagram.turret_angle = turret_world_yaw
		tank_diagram.speed_kmh = kmh
		tank_diagram.rpm = rpm
		tank_diagram.gear_str = gear_str
		tank_diagram.queue_redraw()

	# Alt orta: War Thunder tarzı aksiyon çubuğu ve ikili mühimmat barları
	for i in range(shell_borders.size()):
		var sb = shell_borders[i]
		if i == shell_idx:
			sb.border_color = Color(0.96, 0.84, 0.30)
			sb.set_border_width_all(2)
			sb.bg_color = Color(0.16, 0.20, 0.14, 0.92)
		else:
			sb.border_color = Color(0.32, 0.36, 0.34, 0.72)
			sb.set_border_width_all(1)
			sb.bg_color = Color(0.06, 0.08, 0.08, 0.78)

	if is_instance_valid(player_node):
		if "weapon" in player_node and player_node.weapon != null and main_ammo_bar != null:
			var a_left: int = int(player_node.weapon.ammo_left)
			var a_max: int = max(int(player_node.weapon.ammo_max), 1)
			main_ammo_bar.value = float(a_left) / float(a_max)
			main_ammo_label.text = "TOP %d" % a_left
			var mg_left: int = int(player_node.weapon.mg_ammo_left)
			mg_ammo_bar.value = float(mg_left) / 1000.0
			mg_ammo_label.text = "MG %d" % mg_left
		if crew_swap_label != null:
			var swap_t: float = float(player_node.get("crew_replace_timer")) if "crew_replace_timer" in player_node else 0.0
			var swap_tgt: int = int(player_node.get("crew_replace_target")) if "crew_replace_target" in player_node else -1
			if swap_tgt != -1 and swap_t > 0.0:
				var seat_name := "Silahçı" if swap_tgt == 1 else "Sürücü"
				crew_swap_label.text = "%s koltuk değişimi: %.1f sn" % [seat_name, swap_t]
				crew_swap_label.visible = true
			else:
				crew_swap_label.visible = false
		if action_borders.has("repair"):
			var r_on := bool(player_node.get("is_repairing")) if "is_repairing" in player_node else false
			var r_sb: StyleBoxFlat = action_borders["repair"]
			var r_ic: ActionIconWidget = action_badges["repair"]
			var r_lbl: Label = action_counts["repair"]
			r_sb.border_color = Color(0.96, 0.84, 0.30) if r_on else Color(0.32, 0.36, 0.34, 0.72)
			r_sb.set_border_width_all(2 if r_on else 1)
			r_lbl.text = "%.1fs" % maxf(float(player_node.get("repair_timer")), 0.0) if r_on else ""
			if r_ic.active != r_on:
				r_ic.active = r_on
				r_ic.queue_redraw()
		if action_borders.has("fpe"):
			var on_fire := bool(player_node.get("is_on_fire")) if "is_on_fire" in player_node else false
			var f_chg: int = int(player_node.get("fire_extinguisher_charges")) if "fire_extinguisher_charges" in player_node else 0
			var f_tim: float = float(player_node.get("fire_extinguish_timer")) if "fire_extinguish_timer" in player_node else 0.0
			var f_sb: StyleBoxFlat = action_borders["fpe"]
			var f_ic: ActionIconWidget = action_badges["fpe"]
			var f_lbl: Label = action_counts["fpe"]
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
			f_sb.border_color = Color(1.0, 0.25, 0.18, 0.55 + 0.45 * pulse) if on_fire else Color(0.32, 0.36, 0.34, 0.72)
			f_sb.set_border_width_all(2 if on_fire else 1)
			f_sb.bg_color = Color(0.28, 0.06, 0.06, 0.88) if on_fire else Color(0.06, 0.08, 0.08, 0.78 if f_chg > 0 else 0.45)
			f_lbl.text = "%.1fs" % f_tim if f_tim > 0.0 else str(f_chg)
			if f_ic.alert != on_fire:
				f_ic.alert = on_fire
				f_ic.queue_redraw()
		if action_borders.has("smoke"):
			var s_chg: int = int(player_node.get("smoke_charges")) if "smoke_charges" in player_node else 0
			var s_cd: float = float(player_node.get("smoke_cooldown")) if "smoke_cooldown" in player_node else 0.0
			var s_sb: StyleBoxFlat = action_borders["smoke"]
			var s_lbl: Label = action_counts["smoke"]
			s_sb.border_color = Color(0.32, 0.36, 0.34, 0.72)
			s_sb.set_border_width_all(1)
			s_sb.bg_color = Color(0.06, 0.08, 0.08, 0.45 if (s_chg <= 0 or s_cd > 0.0) else 0.78)
			s_lbl.text = "%.0fs" % ceilf(s_cd) if s_cd > 0.0 else str(s_chg)
		if action_borders.has("xray"):
			var x_on := bool(player_node.get("xray_enabled")) if "xray_enabled" in player_node else false
			var x_sb: StyleBoxFlat = action_borders["xray"]
			var x_ic: ActionIconWidget = action_badges["xray"]
			x_sb.border_color = Color(0.35, 0.90, 0.45) if x_on else Color(0.32, 0.36, 0.34, 0.72)
			x_sb.set_border_width_all(2 if x_on else 1)
			if x_ic.active != x_on:
				x_ic.active = x_on
				x_ic.queue_redraw()

	# Sağ alt: detaylı minimap (20 Hz güncelleme - kasmayı önler)
	if minimap.terrain_tex == null and world_node != null:
		if "ARENA_HALF_SIZE" in world_node:
			minimap.arena_half = float(world_node.ARENA_HALF_SIZE)
		if "ALLY_SPAWNS" in world_node:
			minimap.ally_spawns = world_node.ALLY_SPAWNS
		if "ENEMY_SPAWNS" in world_node:
			minimap.enemy_spawns = world_node.ENEMY_SPAWNS
		if "minimap_terrain_tex" in world_node:
			minimap.terrain_tex = world_node.minimap_terrain_tex
			if "map_road_paths" in world_node:
				minimap.road_paths = world_node.map_road_paths
				minimap.rail_paths = world_node.map_rail_paths
		if "building_rects" in world_node:
			minimap.building_rects = world_node.building_rects
		if "bunker_rects" in world_node:
			minimap.bunker_rects = world_node.bunker_rects

	_minimap_tick += 1
	if _minimap_tick % 3 == 0:
		if world_node != null and "battle_manager" in world_node and world_node.battle_manager != null:
			minimap.capture_zones = world_node.battle_manager.capture_zones
			minimap.spawn_camp_alert = world_node.battle_manager.spawn_camp_alert
		minimap.tank_pos = tank_pos
		minimap.tank_yaw = tank_yaw
		minimap.turret_world_yaw = turret_world_yaw

		var allies_pos: Array[Vector3] = []
		for a in get_tree().get_nodes_in_group("ally"):
			if is_instance_valid(a) and not a.is_queued_for_deletion():
				allies_pos.append(a.global_position)
		minimap.ally_positions = allies_pos

		var targets: Array[Vector3] = []
		for t in get_tree().get_nodes_in_group("target"):
			if is_instance_valid(t) and not t.is_queued_for_deletion():
				targets.append(t.global_position)
		for t in get_tree().get_nodes_in_group("enemy_aircraft"):
			if is_instance_valid(t) and not t.is_queued_for_deletion():
				targets.append(t.global_position)
		minimap.target_positions = targets
		minimap.queue_redraw()

	# En sol alt: gerçek FPS
	fps_label.text = "FPS: %d" % Engine.get_frames_per_second()

	if hitcam_timer > 0.0:
		var dt = get_physics_process_delta_time()
		hitcam_timer -= dt
		_update_hitcam_anim(dt)
		if hitcam_timer <= 0.0:
			hitcam_panel.visible = false
