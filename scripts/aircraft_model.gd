extends RefCounted

const GameMaterials = preload("res://scripts/game_materials.gd")
const F86_SCENE = preload("res://assets/aircraft/f86.glb")
const PBR_SHADER = preload("res://shaders/material_pbr.gdshader")

var flap_pivots: Array[Node3D] = []
var aileron_pivots: Array[Node3D] = []
var gear_pivots: Array[Node3D] = []
var wheel_hubs: Array[Node3D] = []
var elevator: Node3D
var rudder: Node3D

func build(parent: Node3D, mats: GameMaterials, is_enemy := false):
	flap_pivots.clear()
	aileron_pivots.clear()
	gear_pivots.clear()
	wheel_hubs.clear()

	var airframe = F86_SCENE.instantiate() as Node3D
	airframe.name = "F86SabreModel"
	airframe.position.y = 1.6
	parent.add_child(airframe)
	var static_gear = airframe.find_child("gear", true, false)
	if static_gear is Node3D:
		static_gear.visible = false
	var aircraft_shader = mats.make_shader_material(PBR_SHADER, Color(0.46, 0.51, 0.54), 0.38, 0.52)
	for mesh_node in airframe.find_children("*", "MeshInstance3D", true, false):
		if mesh_node is MeshInstance3D:
			mesh_node.material_override = aircraft_shader

	var panel_mat = mats.make_shader_material(PBR_SHADER, Color(0.42, 0.48, 0.52) if not is_enemy else Color(0.50, 0.28, 0.22), 0.42, 0.66)
	var dark_mat = mats.mat_gunmetal
	var marking_mat = GameMaterials.make_mat(Color(0.82, 0.20, 0.12) if not is_enemy else Color(0.92, 0.76, 0.18), 0.5, 0.25)

	for side in [-1.0, 1.0]:
		var flap = Node3D.new()
		flap.position = Vector3(side * 2.15, 1.43, 0.48)
		parent.add_child(flap)
		_add_box(flap, Vector3(2.15, 0.075, 0.38), Vector3(side * 0.22, 0.0, 0.18), panel_mat)
		flap_pivots.append(flap)

		var aileron = Node3D.new()
		aileron.position = Vector3(side * 4.12, 1.43, 0.50)
		parent.add_child(aileron)
		_add_box(aileron, Vector3(1.34, 0.07, 0.34), Vector3(side * 0.08, 0.0, 0.16), panel_mat)
		aileron_pivots.append(aileron)

		_add_box(parent, Vector3(0.08, 0.08, 0.26), Vector3(side * 4.82, 1.48, 0.20), marking_mat)

	var tailplane = Node3D.new()
	tailplane.position = Vector3(0.0, 1.72, 5.2)
	parent.add_child(tailplane)
	elevator = Node3D.new()
	elevator.position = Vector3(0.0, 1.70, 5.46)
	parent.add_child(elevator)
	_add_box(elevator, Vector3(2.8, 0.075, 0.30), Vector3.ZERO, panel_mat)
	rudder = Node3D.new()
	rudder.position = Vector3(0.0, 2.15, 5.68)
	parent.add_child(rudder)
	_add_box(rudder, Vector3(0.10, 0.88, 0.26), Vector3.ZERO, panel_mat)

	_build_gear(parent, mats, Vector3(0.0, 0.70, -3.12), true)
	_build_gear(parent, mats, Vector3(-1.35, 0.72, 0.68), false)
	_build_gear(parent, mats, Vector3(1.35, 0.72, 0.68), false)

func update_controls(roll: float, pitch: float, yaw: float, flap_amount: float, gear_amount: float, speed: float, delta: float):
	for flap in flap_pivots:
		flap.rotation.x = deg_to_rad(27.0) * flap_amount
	for i in range(aileron_pivots.size()):
		var side := -1.0 if i == 0 else 1.0
		aileron_pivots[i].rotation.x = side * roll * 0.24
	if elevator != null:
		elevator.rotation.x = -pitch * 0.28
	if rudder != null:
		rudder.rotation.y = yaw * 0.28
	for i in range(gear_pivots.size()):
		var retract_angle = (1.0 - gear_amount) * deg_to_rad(75.0)
		gear_pivots[i].rotation.z = retract_angle * (-1.0 if i == 1 else 1.0)
	for wheel in wheel_hubs:
		wheel.rotate_object_local(Vector3.RIGHT, speed * delta / 0.30)

func gear_contact_points() -> Array[Vector3]:
	return [
		Vector3(0.0, 0.34, -3.12),
		Vector3(-1.35, 0.36, 0.68),
		Vector3(1.35, 0.36, 0.68),
	]

func _build_gear(parent: Node3D, mats: GameMaterials, position: Vector3, nose_gear: bool):
	var pivot = Node3D.new()
	pivot.position = position
	parent.add_child(pivot)
	gear_pivots.append(pivot)
	var strut = GameMaterials.make_cyl(0.065, 0.58 if nose_gear else 0.62, mats.mat_gunmetal, 10)
	strut.position.y = -0.12
	pivot.add_child(strut)
	var fork = GameMaterials.make_box(Vector3(0.13, 0.16, 0.34), mats.mat_armor_dark)
	fork.position = Vector3(0.0, -0.32, 0.0)
	pivot.add_child(fork)
	var hub = Node3D.new()
	hub.position = Vector3(0.0, -0.36, 0.0)
	pivot.add_child(hub)
	wheel_hubs.append(hub)
	var tire = GameMaterials.make_cyl(0.34 if nose_gear else 0.36, 0.20, mats.mat_track, 18)
	tire.rotation.z = PI * 0.5
	hub.add_child(tire)
	var rim = GameMaterials.make_cyl(0.17 if nose_gear else 0.20, 0.22, mats.mat_gunmetal, 12)
	rim.rotation.z = PI * 0.5
	hub.add_child(rim)

func _add_box(parent: Node3D, size: Vector3, position: Vector3, mat: Material):
	var part = GameMaterials.make_box(size, mat)
	part.position = position
	parent.add_child(part)
