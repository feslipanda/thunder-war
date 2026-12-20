extends Node3D


const TANK_HANGAR_POS := Vector3(0.0, 0.0, 0.0)
const AIRFIELD_POS := Vector3(680.0, 50.0, -680.0)

var mats: GameMaterials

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

