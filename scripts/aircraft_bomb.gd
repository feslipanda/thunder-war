class_name AircraftBomb
extends Node3D


const BOMB_SPEC := {
	"id": "250KG",
	"muzzle_speed": 0.0,
	"gravity": 9.81,
	"drag": 0.00008,
	"penetration": 0.0,
	"explosive_kg": 45.0,
	"blast_radius": 26.0,
	"blast_scale": 2.2,
}

var shooter: CollisionObject3D
var mats: GameMaterials
var world: Node = null
const ARMING_DELAY := 1.2

var velocity := Vector3.ZERO
var life := 12.0
var age := 0.0
var detonated := false

func setup(p_shooter: CollisionObject3D, p_mats: GameMaterials, initial_velocity: Vector3, p_world: Node = null):
	shooter = p_shooter
	mats = p_mats
	world = p_world
	velocity = initial_velocity
	var body_mat = GameMaterials.make_mat(Color(0.26, 0.31, 0.25), 0.42, 0.72)
	var body = GameMaterials.make_cyl(0.28, 1.45, body_mat, 14)
	body.rotation.x = PI * 0.5
	add_child(body)
	var nose = GameMaterials.make_sphere(0.28, body_mat, 14, 8)
	nose.position.z = -0.70
	nose.scale = Vector3(1.0, 1.0, 0.65)
	add_child(nose)
	for side in [-1.0, 1.0]:
		var fin = GameMaterials.make_box(Vector3(0.12, 0.48, 0.50), mats.mat_gunmetal)
		fin.position = Vector3(side * 0.25, 0.0, 0.58)
		add_child(fin)
		var cross_fin = GameMaterials.make_box(Vector3(0.48, 0.12, 0.50), mats.mat_gunmetal)
		cross_fin.position = Vector3(0.0, side * 0.25, 0.58)
		add_child(cross_fin)

func _physics_process(delta: float):
	age += delta
	life -= delta
	if life <= 0.0:
		queue_free()
		return

	velocity.y -= BOMB_SPEC.gravity * delta
	velocity -= velocity * (BOMB_SPEC.drag * velocity.length() * delta)
	var next_pos = global_position + velocity * delta
	var query = PhysicsRayQueryParameters3D.create(global_position, next_pos)
	query.collide_with_areas = false
	if is_instance_valid(shooter):
		query.exclude = [shooter.get_rid()]
	var hit = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position = hit.position
		if age < ARMING_DELAY:
			TankVFX.spawn_ricochet(self, mats, hit.position, hit.normal)
			queue_free()
			return
		_detonate(hit.position)
	else:
		global_position = next_pos

func _get_battle_manager() -> Node:
	if world != null and "battle_manager" in world and world.battle_manager != null:
		return world.battle_manager
	var scene_root := get_tree().current_scene
	if scene_root != null:
		var world_node := scene_root.get_node_or_null("World")
		if world_node != null and "battle_manager" in world_node and world_node.battle_manager != null:
			return world_node.battle_manager
		if "battle_manager" in scene_root and scene_root.battle_manager != null:
			return scene_root.battle_manager
	return null

func _detonate(hit_pos: Vector3):
	if detonated:
		return
	detonated = true
	var battle_manager := _get_battle_manager()
	TankVFX.spawn_explosion(self, mats, hit_pos, BOMB_SPEC.blast_scale)
	for d in get_tree().get_nodes_in_group("destructible"):
		if is_instance_valid(d) and d is Node3D and d.has_method("knock_over"):
			if d.global_position.distance_to(hit_pos) <= BOMB_SPEC.blast_radius:
				d.knock_over(d.global_position - hit_pos)
	for target in get_tree().get_nodes_in_group("damageable"):
		if target == shooter or not is_instance_valid(target):
			continue
		if is_instance_valid(shooter) and VehicleData.same_side(target, shooter):
			continue
		if not target.has_method("receive_he_splash"):
			continue
		if target.global_position.distance_to(hit_pos) < BOMB_SPEC.blast_radius:
			target.receive_he_splash(hit_pos, BOMB_SPEC, shooter)
			if battle_manager != null:
				battle_manager.record_hit(shooter, target, false)
	queue_free()
