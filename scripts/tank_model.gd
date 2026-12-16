extends RefCounted

const GameMaterials = preload("res://scripts/game_materials.gd")
const TankVFX = preload("res://scripts/tank_vfx.gd")
const PBR_SHADER = preload("res://shaders/material_pbr.gdshader")

var hull_pivot: Node3D
var col_turret: CollisionShape3D
var col_barrel: CollisionShape3D
var turret: Node3D
var cupola: MeshInstance3D
var gun: Node3D
var barrel_group: Node3D
var muzzle: Node3D
var coax_mg_muzzle: Node3D
var dust_left: CPUParticles3D
var dust_right: CPUParticles3D
var exhaust_left: CPUParticles3D
var exhaust_right: CPUParticles3D

var left_wheels: Array[Node3D] = []
var right_wheels: Array[Node3D] = []
var left_track_intact: MeshInstance3D
var left_track_broken: Node3D
var right_track_intact: MeshInstance3D
var right_track_broken: Node3D
var muzzle_brake_mesh: MeshInstance3D
var barrel_broken_group: Node3D

var outer_meshes: Array[MeshInstance3D] = []
var outer_orig_mats: Array[Material] = []
var xray_internals: Node3D
var crew_meshes: Array[MeshInstance3D] = []
var xray_ghost_mat: StandardMaterial3D
var crew_alive_mat: StandardMaterial3D
var crew_dead_mat: StandardMaterial3D
var _xray_crew_mats: Array[StandardMaterial3D] = []

func _get_health_color(hp: float) -> Color:
	if hp >= 0.99:
		return Color(0.62, 0.68, 0.72)
	elif hp >= 0.55:
		return Color(0.95, 0.82, 0.16)
	elif hp >= 0.20:
		return Color(0.92, 0.22, 0.16)
	return Color(0.22, 0.04, 0.04)

func build(parent: CharacterBody3D, mats: GameMaterials, is_enemy := false, tank_class := "medium", crew_count := 4):
	var armor_m = mats.mat_armor
	var armor_dark_m = mats.mat_armor_dark
	if is_enemy:
		armor_m = mats.mat_armor.duplicate()
		armor_dark_m = mats.mat_armor_dark.duplicate()
		if tank_class == "light":
			armor_m.albedo_color = Color(0.56, 0.50, 0.36)
			armor_dark_m.albedo_color = Color(0.42, 0.37, 0.26)
		elif tank_class == "heavy":
			armor_m.albedo_color = Color(0.32, 0.33, 0.34)
			armor_dark_m.albedo_color = Color(0.22, 0.23, 0.24)
		else:
			armor_m.albedo_color = Color(0.48, 0.41, 0.31)
			armor_dark_m.albedo_color = Color(0.36, 0.30, 0.22)
	else:
		armor_m = mats.make_shader_material(PBR_SHADER, Color(0.28, 0.32, 0.23), 0.44, 0.42)
		armor_dark_m = mats.make_shader_material(PBR_SHADER, Color(0.21, 0.24, 0.17), 0.48, 0.46)

	var sc = 1.3
	if tank_class == "light":
		sc = 0.98
	elif tank_class == "heavy":
		sc = 1.52

	var col = CollisionShape3D.new()
	var shape = BoxShape3D.new()
	shape.size = Vector3(4.15, 1.42, 6.3) * sc
	col.shape = shape
	col.position.y = 0.71 * sc
	parent.add_child(col)

	col_turret = CollisionShape3D.new()
	var t_shape = CylinderShape3D.new()
	var turret_radius = 1.22
	var turret_height = 0.92
	if tank_class == "light":
		turret_radius = 1.12
	elif tank_class == "heavy":
		turret_radius = 1.38
		turret_height = 0.98
	t_shape.radius = turret_radius * sc
	t_shape.height = turret_height * sc
	col_turret.shape = t_shape
	col_turret.position = Vector3(0, 1.92 * sc, -0.12 * sc)
	parent.add_child(col_turret)

	col_barrel = CollisionShape3D.new()
	var b_shape = BoxShape3D.new()
	b_shape.size = Vector3(0.45 * sc, 0.45 * sc, 4.2 * sc)
	col_barrel.shape = b_shape
	col_barrel.position = Vector3(0, 1.94 * sc, -3.6 * sc)
	parent.add_child(col_barrel)

	hull_pivot = Node3D.new()
	hull_pivot.scale = Vector3(sc, sc, sc)
	parent.add_child(hull_pivot)

	# Panther / Tiger II tarzı kompakt ve doğru açılı gövde (öne eğimli burun)
	var lower_hull = GameMaterials.make_box(Vector3(3.0, 0.72, 4.7), armor_dark_m)
	lower_hull.position = Vector3(0, 0.62, 0.45)
	hull_pivot.add_child(lower_hull)

	var upper_hull = GameMaterials.make_box(Vector3(3.85, 0.58, 4.6), armor_m)
	upper_hull.position = Vector3(0, 1.18, 0.55)
	hull_pivot.add_child(upper_hull)

	# Doğru yönlü V-burun ön zırh (burun önde alçak, üst kısım arkaya doğru yükselen eğim)
	var upper_glacis = GameMaterials.make_box(Vector3(3.84, 0.24, 1.55), armor_m)
	upper_glacis.position = Vector3(0, 1.04, -2.35)
	upper_glacis.rotation.x = deg_to_rad(-34)
	hull_pivot.add_child(upper_glacis)

	var lower_glacis = GameMaterials.make_box(Vector3(3.0, 0.24, 1.05), armor_dark_m)
	lower_glacis.position = Vector3(0, 0.48, -2.52)
	lower_glacis.rotation.x = deg_to_rad(42)
	hull_pivot.add_child(lower_glacis)

	# Arka motor güvertesi ızgaraları ve eğimli arka plaka
	for side in [-1, 1]:
		var grille = GameMaterials.make_box(Vector3(1.1, 0.06, 1.35), mats.mat_gunmetal)
		grille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		grille.position = Vector3(0.8 * side, 1.49, 1.85)
		hull_pivot.add_child(grille)

	var rear_plate = GameMaterials.make_box(Vector3(3.4, 0.72, 0.35), armor_dark_m)
	rear_plate.position = Vector3(0, 0.96, 2.88)
	rear_plate.rotation.x = deg_to_rad(22)
	hull_pivot.add_child(rear_plate)

	# Gövde önü makineli tüfek yuvası, sürücü vizörü ve ön far
	var bow_mg = GameMaterials.make_sphere(0.16, mats.mat_gunmetal, 10, 6)
	bow_mg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bow_mg.position = Vector3(0.68, 1.18, -2.42)
	hull_pivot.add_child(bow_mg)

	var driver_slit = GameMaterials.make_box(Vector3(0.45, 0.12, 0.18), mats.mat_gunmetal)
	driver_slit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	driver_slit.position = Vector3(-0.65, 1.28, -2.18)
	hull_pivot.add_child(driver_slit)

	var headlight = GameMaterials.make_cyl(0.10, 0.18, mats.mat_gunmetal, 8)
	headlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	headlight.rotation.x = deg_to_rad(90)
	headlight.position = Vector3(-1.45, 1.38, -2.15)
	hull_pivot.add_child(headlight)

	# Gömülü egzozlar (dışa taşmaz)
	for side in [-1, 1]:
		var exhaust = GameMaterials.make_cyl(0.10, 0.45, mats.mat_gunmetal, 10)
		exhaust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		exhaust.rotation.x = deg_to_rad(25)
		exhaust.position = Vector3(0.75 * side, 1.12, 2.95)
		hull_pivot.add_child(exhaust)

	exhaust_left = TankVFX.make_exhaust_emitter(mats)
	exhaust_left.position = Vector3(-0.75, 1.2, 3.1)
	hull_pivot.add_child(exhaust_left)

	exhaust_right = TankVFX.make_exhaust_emitter(mats)
	exhaust_right.position = Vector3(0.75, 1.2, 3.1)
	hull_pivot.add_child(exhaust_right)

	# Paletler, tam oturan yan etekler ve büyük yol tekerlekleri
	for side in [-1, 1]:
		var track_main = GameMaterials.make_box(Vector3(0.62, 0.85, 4.7), mats.mat_track)
		track_main.position = Vector3(1.58 * side, 0.425, 0.35)
		hull_pivot.add_child(track_main)

		# Ön kırılabilir palet parçası
		var t_front = GameMaterials.make_box(Vector3(0.62, 0.82, 1.25), mats.mat_track)
		t_front.position = Vector3(1.58 * side, 0.41, -2.55)
		hull_pivot.add_child(t_front)

		var t_broken = Node3D.new()
		t_broken.position = Vector3(1.58 * side, 0.18, -2.1)
		t_broken.visible = false
		var flap1 = GameMaterials.make_box(Vector3(0.62, 0.14, 1.15), mats.mat_track)
		flap1.position = Vector3(0, -0.05, -0.55)
		flap1.rotation.x = deg_to_rad(14)
		t_broken.add_child(flap1)
		var flap2 = GameMaterials.make_box(Vector3(0.62, 0.45, 0.18), mats.mat_track)
		flap2.position = Vector3(0, 0.55, -0.15)
		flap2.rotation.x = deg_to_rad(-28)
		t_broken.add_child(flap2)
		hull_pivot.add_child(t_broken)

		if side < 0:
			left_track_intact = t_front
			left_track_broken = t_broken
		else:
			right_track_intact = t_front
			right_track_broken = t_broken

		# Üst palet eteği (hafif tankta yok, orta ve ağırda var)
		if tank_class != "light":
			var skirt = GameMaterials.make_box(Vector3(0.12, 0.42, 5.75), armor_dark_m)
			skirt.position = Vector3(1.94 * side, 0.96, -0.05)
			hull_pivot.add_child(skirt)

		# 6 büyük yol tekerleği + ön/arka dişli
		var wheel_positions = []
		for w in range(6):
			wheel_positions.append(Vector3(1.62 * side, 0.42, -1.95 + w * 0.78))
		wheel_positions.append(Vector3(1.62 * side, 0.64, -2.75))
		wheel_positions.append(Vector3(1.62 * side, 0.64, 2.65))

		for idx in range(wheel_positions.size()):
			var w_pivot = Node3D.new()
			w_pivot.position = wheel_positions[idx]
			hull_pivot.add_child(w_pivot)

			var rad = 0.42 if idx < 6 else 0.36
			var wheel = GameMaterials.make_cyl(rad, 0.64, mats.mat_gunmetal, 14)
			wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wheel.rotation.z = deg_to_rad(90)
			w_pivot.add_child(wheel)

			var hub = GameMaterials.make_cyl(0.17, 0.68, armor_dark_m, 8)
			hub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hub.rotation.z = deg_to_rad(90)
			w_pivot.add_child(hub)

			if side < 0:
				left_wheels.append(w_pivot)
			else:
				right_wheels.append(w_pivot)

	dust_left = TankVFX.make_dust_emitter(mats)
	dust_left.position = Vector3(-1.6, 0.2, 3.0)
	hull_pivot.add_child(dust_left)

	dust_right = TankVFX.make_dust_emitter(mats)
	dust_right.position = Vector3(1.6, 0.2, 3.0)
	hull_pivot.add_child(dust_right)

	# Panther / Tiger II tarzı açılı ve kompakt taret
	turret = Node3D.new()
	turret.position = Vector3(0, 1.46, -0.15)
	hull_pivot.add_child(turret)

	var turret_ring = GameMaterials.make_cyl(1.18, 0.22, armor_dark_m, 18)
	turret_ring.position.y = 0.1
	turret.add_child(turret_ring)

	if tank_class == "light":
		var turret_dome = GameMaterials.make_cyl(1.12, 0.62, armor_m, 14)
		turret_dome.position = Vector3(0, 0.46, 0.0)
		turret.add_child(turret_dome)
		var turret_bustle = GameMaterials.make_box(Vector3(1.35, 0.50, 1.0), armor_dark_m)
		turret_bustle.position = Vector3(0, 0.46, 0.95)
		turret.add_child(turret_bustle)
	else:
		var t_w = 2.45 if tank_class == "heavy" else 2.1
		var t_h = 0.86 if tank_class == "heavy" else 0.72
		var turret_core = GameMaterials.make_box(Vector3(t_w, t_h, 2.35), armor_m)
		turret_core.position = Vector3(0, 0.5, 0.1)
		turret.add_child(turret_core)

		var turret_front = GameMaterials.make_box(Vector3(t_w - 0.18, t_h - 0.06, 0.85), armor_m)
		turret_front.position = Vector3(0, 0.48, -1.08)
		turret_front.rotation.x = deg_to_rad(-18)
		turret.add_child(turret_front)

		for side in [-1, 1]:
			var side_slope = GameMaterials.make_box(Vector3(0.24, t_h - 0.02, 2.35), armor_dark_m)
			side_slope.position = Vector3((t_w * 0.5 + 0.02) * side, 0.5, 0.1)
			side_slope.rotation.z = deg_to_rad(18 * side)
			turret.add_child(side_slope)
			if tank_class == "heavy":
				var spare_track = GameMaterials.make_box(Vector3(0.10, 0.48, 1.4), mats.mat_track)
				spare_track.position = Vector3((t_w * 0.5 + 0.14) * side, 0.52, 0.15)
				turret.add_child(spare_track)

		var turret_rear = GameMaterials.make_box(Vector3(t_w - 0.25, t_h - 0.1, 0.85), armor_dark_m)
		turret_rear.position = Vector3(0, 0.52, 1.42)
		turret_rear.rotation.x = deg_to_rad(16)
		turret.add_child(turret_rear)

	# Komutan kupolası ve çatı MG
	cupola = GameMaterials.make_cyl(0.38, 0.28, armor_dark_m, 14)
	cupola.position = Vector3(0.45, 0.96, 0.45)
	turret.add_child(cupola)

	var cupola_lid = GameMaterials.make_cyl(0.39, 0.08, armor_m, 14)
	cupola_lid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cupola_lid.position = Vector3(0.45, 1.11, 0.45)
	turret.add_child(cupola_lid)

	# Kupola üstü uçaksavar MG
	var roof_mg_post = GameMaterials.make_cyl(0.04, 0.25, mats.mat_gunmetal, 6)
	roof_mg_post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	roof_mg_post.position = Vector3(0.45, 1.24, 0.25)
	turret.add_child(roof_mg_post)

	var roof_mg_body = GameMaterials.make_box(Vector3(0.09, 0.10, 0.75), mats.mat_gunmetal)
	roof_mg_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	roof_mg_body.position = Vector3(0.45, 1.38, 0.08)
	turret.add_child(roof_mg_body)

	var optic = GameMaterials.make_box(Vector3(0.26, 0.20, 0.32), mats.mat_gunmetal)
	optic.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	optic.position = Vector3(-0.55, 0.92, -0.45)
	turret.add_child(optic)

	var coax_mg = GameMaterials.make_cyl(0.035, 0.85, mats.mat_gunmetal, 8)
	coax_mg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	coax_mg.rotation.x = deg_to_rad(90)
	coax_mg.position = Vector3(0.38, 0.48, -1.65)
	turret.add_child(coax_mg)

	coax_mg_muzzle = Node3D.new()
	coax_mg_muzzle.position = Vector3(0.38, 0.48, -2.1)
	turret.add_child(coax_mg_muzzle)

	var antenna = GameMaterials.make_cyl(0.02, 1.7, mats.mat_gunmetal, 6)
	antenna.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	antenna.position = Vector3(-0.72, 1.45, 1.25)
	turret.add_child(antenna)

	# Panther tarzı yuvarlak top kalkanı (Mantlet) ve namlu
	gun = Node3D.new()
	gun.position = Vector3(0, 0.48, -1.42)
	turret.add_child(gun)

	var mantlet = GameMaterials.make_cyl(0.32, 1.15, armor_dark_m, 14)
	mantlet.rotation.z = deg_to_rad(90)
	gun.add_child(mantlet)

	barrel_group = Node3D.new()
	gun.add_child(barrel_group)

	var b_rad = 0.08 if tank_class == "light" else (0.135 if tank_class == "heavy" else 0.11)
	var b_len = 3.2 if tank_class == "light" else (5.0 if tank_class == "heavy" else 4.1)

	var barrel = GameMaterials.make_cyl(b_rad, b_len, mats.mat_gunmetal, 14)
	barrel.rotation.x = deg_to_rad(90)
	barrel.position.z = -b_len * 0.5
	barrel_group.add_child(barrel)

	var collar = GameMaterials.make_cyl(b_rad + 0.04, 0.65, armor_dark_m, 14)
	collar.rotation.x = deg_to_rad(90)
	collar.position.z = -0.55
	barrel_group.add_child(collar)

	var mb_size = Vector3(0.42, 0.34, 0.52) if tank_class == "heavy" else Vector3(0.32, 0.26, 0.40)
	muzzle_brake_mesh = GameMaterials.make_box(mb_size, mats.mat_gunmetal)
	muzzle_brake_mesh.position.z = -(b_len + 0.05)
	barrel_group.add_child(muzzle_brake_mesh)

	# Hasarlı (ucu açılmış) namlu modeli
	barrel_broken_group = Node3D.new()
	barrel_broken_group.position.z = -(b_len - 0.25)
	barrel_broken_group.visible = false
	for p in range(4):
		var petal = GameMaterials.make_box(Vector3(0.12, 0.08, 0.55), mats.mat_gunmetal)
		var ang = float(p) * PI * 0.5
		petal.rotation.z = ang
		petal.position = Vector3(cos(ang) * 0.16, sin(ang) * 0.16, -0.15)
		petal.rotate_object_local(Vector3.RIGHT, deg_to_rad(32))
		barrel_broken_group.add_child(petal)
	barrel_group.add_child(barrel_broken_group)

	muzzle = Node3D.new()
	muzzle.position.z = -(b_len + 0.35)
	barrel_group.add_child(muzzle)

	_setup_xray(crew_count)

func sync_barrel_collider(_parent_tank: CharacterBody3D):
	if is_instance_valid(col_barrel) and is_instance_valid(barrel_group):
		var target_pos = barrel_group.global_position - barrel_group.global_transform.basis.z.normalized() * (2.1 * hull_pivot.scale.z)
		col_barrel.global_position = target_pos
		col_barrel.global_rotation = barrel_group.global_rotation

func set_barrel_damaged(damaged: bool):
	muzzle_brake_mesh.visible = not damaged
	barrel_broken_group.visible = damaged

func set_track_damaged(side: int, damaged: bool):
	if side < 0:
		left_track_intact.visible = not damaged
		left_track_broken.visible = damaged
	else:
		right_track_intact.visible = not damaged
		right_track_broken.visible = damaged

func _setup_xray(crew_count := 4):
	xray_ghost_mat = StandardMaterial3D.new()
	xray_ghost_mat.albedo_color = Color(0.16, 0.20, 0.22, 0.14)
	xray_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	xray_ghost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	crew_alive_mat = GameMaterials.make_mat(Color(0.68, 0.74, 0.78), 0.45, 0.2, Color(0.28, 0.36, 0.32), 0.45)
	crew_dead_mat = GameMaterials.make_mat(Color(0.95, 0.22, 0.16), 0.3, 0.1, Color(0.95, 0.15, 0.1), 1.6)
	_xray_crew_mats = [
		GameMaterials.make_mat(Color(0.62, 0.68, 0.72), 0.4, 0.2, Color(0.62, 0.68, 0.72), 0.8),
		GameMaterials.make_mat(Color(0.95, 0.82, 0.16), 0.4, 0.2, Color(0.95, 0.82, 0.16), 1.4),
		GameMaterials.make_mat(Color(0.92, 0.22, 0.16), 0.4, 0.2, Color(0.92, 0.22, 0.16), 1.4),
		GameMaterials.make_mat(Color(0.22, 0.04, 0.04), 0.4, 0.2, Color(0.22, 0.04, 0.04), 1.4),
	]

	_collect_outer_meshes(hull_pivot)

	xray_internals = Node3D.new()
	xray_internals.visible = false
	hull_pivot.add_child(xray_internals)

	var mod_mat = GameMaterials.make_mat(Color(0.62, 0.68, 0.72), 0.4, 0.45, Color(0.22, 0.26, 0.30), 0.35)
	var ammo_mat = GameMaterials.make_mat(Color(0.85, 0.72, 0.35), 0.35, 0.65, Color(0.55, 0.42, 0.12), 0.4)

	var trans = GameMaterials.make_cyl(0.30, 1.4, mod_mat, 10)
	trans.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trans.rotation.z = deg_to_rad(90)
	trans.position = Vector3(0, 0.62, -2.25)
	xray_internals.add_child(trans)

	var eng = GameMaterials.make_box(Vector3(1.6, 0.72, 1.6), mod_mat)
	eng.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eng.position = Vector3(0, 0.85, 1.8)
	xray_internals.add_child(eng)

	var tring = MeshInstance3D.new()
	tring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var torus = TorusMesh.new()
	torus.inner_radius = 1.0
	torus.outer_radius = 1.15
	tring.mesh = torus
	tring.material_override = mod_mat
	tring.position = Vector3(0, 1.46, -0.15)
	xray_internals.add_child(tring)

	var breech = GameMaterials.make_box(Vector3(0.45, 0.45, 1.15), mod_mat)
	breech.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	breech.position = Vector3(0, 1.85, -0.75)
	xray_internals.add_child(breech)

	for side in [-1, 1]:
		for s in range(4):
			var sh = GameMaterials.make_cyl(0.08, 0.8, ammo_mat, 8)
			sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sh.rotation.x = deg_to_rad(90)
			sh.position = Vector3(1.1 * side, 0.78 + (s % 2) * 0.2, -0.5 + int(s / 2) * 0.25)
			xray_internals.add_child(sh)

	var local_crew_pos = [
		Vector3(-0.35, 0.82, -1.9),
		Vector3(-0.65, 1.78, -0.3),
		Vector3(0.65, 1.78, -0.22),
		Vector3(0.0, 1.98, 0.8),
		Vector3(0.55, 0.82, -1.85),
	]
	for ci in range(min(crew_count, local_crew_pos.size())):
		var pos = local_crew_pos[ci]
		var person = Node3D.new()
		person.position = pos

		var torso = GameMaterials.make_capsule(0.22, 0.62, crew_alive_mat, 10, 4)
		torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		person.add_child(torso)

		var head = GameMaterials.make_sphere(0.17, crew_alive_mat, 10, 6)
		head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.position = Vector3(0, 0.44, 0)
		person.add_child(head)

		for side in [-1, 1]:
			var thigh = GameMaterials.make_capsule(0.10, 0.42, crew_alive_mat, 6, 3)
			thigh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			thigh.rotation.x = deg_to_rad(80)
			thigh.position = Vector3(0.12 * side, -0.22, -0.22)
			person.add_child(thigh)

			var arm = GameMaterials.make_capsule(0.08, 0.38, crew_alive_mat, 6, 3)
			arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			arm.rotation.x = deg_to_rad(55)
			arm.position = Vector3(0.24 * side, 0.12, -0.18)
			person.add_child(arm)

		xray_internals.add_child(person)
		crew_meshes.append(torso)

func _collect_outer_meshes(node: Node):
	for ch in node.get_children():
		if ch is MeshInstance3D:
			outer_meshes.append(ch)
			outer_orig_mats.append(ch.material_override)
		_collect_outer_meshes(ch)

func set_xray(enabled: bool, crew_alive: Array):
	xray_internals.visible = enabled
	for i in range(outer_meshes.size()):
		if is_instance_valid(outer_meshes[i]):
			outer_meshes[i].material_override = xray_ghost_mat if enabled else outer_orig_mats[i]
	if enabled:
		update_xray_crew(crew_alive)

func update_xray_crew(crew_hp: Array):
	for i in range(min(crew_meshes.size(), crew_hp.size())):
		var hp: float = crew_hp[i]
		var tier := 0 if hp >= 0.99 else (1 if hp >= 0.55 else (2 if hp >= 0.20 else 3))
		var mat := _xray_crew_mats[tier]
		var person = crew_meshes[i].get_parent()
		for ch in person.get_children():
			if ch is MeshInstance3D:
				ch.material_override = mat

func spin_wheels(left_speed: float, right_speed: float, delta: float):
	var left_rot = -(left_speed / 0.42) * delta
	var right_rot = -(right_speed / 0.42) * delta
	for w in left_wheels:
		w.rotation.x += left_rot
	for w in right_wheels:
		w.rotation.x += right_rot

func turn_into_wreck(parent_tank: Node3D, mats: GameMaterials):
	var charred_mat = GameMaterials.make_mat(Color(0.08, 0.08, 0.08), 0.95, 0.15)
	for m in outer_meshes:
		if is_instance_valid(m):
			m.material_override = charred_mat
	dust_left.emitting = false
	dust_right.emitting = false
	exhaust_left.emitting = false
	exhaust_right.emitting = false

	var fire = CPUParticles3D.new()
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire.amount = 10
	fire.lifetime = 0.75
	fire.direction = Vector3.UP
	fire.spread = 28.0
	fire.gravity = Vector3(0, 3.0, 0)
	fire.initial_velocity_min = 1.5
	fire.initial_velocity_max = 4.0
	fire.scale_amount_min = 1.2
	fire.scale_amount_max = 2.4
	fire.color_ramp = GameMaterials.make_grad(
		[Color(1.0, 0.85, 0.3, 0.9), Color(1.0, 0.35, 0.05, 0.7), Color(0.2, 0.1, 0.05, 0.0)],
		[0.0, 0.45, 1.0]
	)
	fire.mesh = mats.make_particle_quad(1.4, true)
	fire.position = Vector3(0, 1.5, 0)
	parent_tank.add_child(fire)

	var smoke = CPUParticles3D.new()
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.amount = 12
	smoke.lifetime = 2.6
	smoke.direction = Vector3.UP
	smoke.spread = 25.0
	smoke.gravity = Vector3(0, 2.2, 0)
	smoke.initial_velocity_min = 2.0
	smoke.initial_velocity_max = 4.5
	smoke.scale_amount_min = 1.8
	smoke.scale_amount_max = 4.2
	smoke.scale_amount_curve = GameMaterials.make_curve([Vector2(0.0, 0.4), Vector2(1.0, 1.5)])
	smoke.color_ramp = GameMaterials.make_grad(
		[Color(0.12, 0.12, 0.12, 0.0), Color(0.1, 0.1, 0.1, 0.65), Color(0.18, 0.18, 0.18, 0.0)],
		[0.0, 0.25, 1.0]
	)
	smoke.mesh = mats.make_particle_quad(2.0, true)
	smoke.position = Vector3(0, 1.9, 0)
	parent_tank.add_child(smoke)

func launch_turret_toss(parent_tank: Node3D):
	if not is_instance_valid(turret):
		return
	var scene_root = parent_tank.get_tree().current_scene
	if scene_root == null:
		return
	if is_instance_valid(col_turret):
		col_turret.disabled = true
	if is_instance_valid(col_barrel):
		col_barrel.disabled = true
	var xf = turret.global_transform
	var turret_scale := hull_pivot.scale if is_instance_valid(hull_pivot) else Vector3.ONE

	var rb = RigidBody3D.new()
	rb.mass = 8.0
	rb.transform = xf.orthonormalized()
	var col = CollisionShape3D.new()
	var cyl = CylinderShape3D.new()
	cyl.radius = 1.3 * turret_scale.x
	cyl.height = 1.0 * turret_scale.y
	col.shape = cyl
	col.position.y = 0.4 * turret_scale.y
	rb.add_child(col)

	hull_pivot.remove_child(turret)
	turret.transform = Transform3D(Basis.from_scale(turret_scale), Vector3.ZERO)
	rb.add_child(turret)
	scene_root.add_child(rb)

	rb.linear_velocity = Vector3(randf_range(-7.0, 7.0), randf_range(28.0, 38.0), randf_range(-7.0, 7.0))
	rb.angular_velocity = Vector3(randf_range(-5.5, 5.5), randf_range(-4.0, 4.0), randf_range(-5.5, 5.5))
	scene_root.get_tree().create_timer(16.0).timeout.connect(func():
		if is_instance_valid(rb):
			rb.queue_free()
	)
