extends Node

const BattleHUD = preload("res://scripts/battle_hud.gd")
const TankScript = preload("res://scripts/tank.gd")
const PlaneScript = preload("res://scripts/plane.gd")
const VehicleData = preload("res://scripts/vehicle_data.gd")

const MAX_TICKETS := 10000.0
const MATCH_DURATION := 900.0
const ZONE_RADIUS := 30.0
const BASE_SP_COSTS := {
	"light": 100,
	"medium": 120,
	"heavy": 150,
	"plane_guns": 480,
	"plane_cas": 650,
}

var world: Node3D
var battle_hud: BattleHUD

var ally_tickets := MAX_TICKETS
var enemy_tickets := MAX_TICKETS
var match_time_left := MATCH_DURATION
var sp := 450
var match_ended := false
var _ending_slowmo := false

var last_dead_tank_class := ""
var stats := {
	"hits": 0,
	"penetrations": 0,
	"tank_kills": 0,
	"plane_kills": 0,
	"assists": 0,
	"captures": 0,
	"deaths": 0,
	"score": 0,
}

var capture_zones: Array[Dictionary] = []
var _deploy_pending := false
var _enemy_reinforce_timer := 0.0
var _ally_reinforce_timer := 0.0
var _plane_reinforce_timer := 0.0
var _tab_held := false
var _bot_counter := 0
var _scoreboard_entries: Dictionary = {}
var _spawn_alert_timer := 0.0
var spawn_camp_alert := false
var _initial_vehicle_mode := "tank"
var _initial_tank_class := "medium"
var _initial_plane_loadout := "cas"

func setup(p_world: Node3D):
	world = p_world
	_initial_vehicle_mode = str(get_tree().root.get_meta("selected_vehicle_mode", "tank"))
	_initial_tank_class = str(get_tree().root.get_meta("selected_tank_class", "medium"))
	_initial_plane_loadout = str(get_tree().root.get_meta("selected_plane_loadout", "cas"))
	battle_hud = BattleHUD.new()
	battle_hud.deploy_requested.connect(_on_deploy_requested)
	battle_hud.restart_requested.connect(_on_restart_requested)
	battle_hud.hangar_requested.connect(_on_hangar_requested)
	world.add_child(battle_hud)
	_init_player_scoreboard()
	_build_capture_zones()
	_sync_hud()

func _init_player_scoreboard():
	var mode: String = get_tree().root.get_meta("selected_vehicle_mode", "tank")
	var v_name := "F-86" if mode == "plane" else str(VehicleData.get_tank_spec(get_tree().root.get_meta("selected_tank_class", "medium")).get("short_name", "Panther"))
	_scoreboard_entries["player"] = {
		"name": "Oyuncu",
		"team": "ally",
		"vehicle": v_name,
		"kills": 0,
		"assists": 0,
		"caps": 0,
		"deaths": 0,
		"score": 0,
		"is_player": true,
	}

func register_bot(bot: Node, team: String, tank_class: String):
	_bot_counter += 1
	var prefix := "Dost" if team == "ally" else "Düşman"
	var label := "%s-%d" % [prefix, _bot_counter]
	bot.set_meta("display_name", label)
	var v_name := str(VehicleData.get_tank_spec(tank_class).get("short_name", "Panther"))
	_scoreboard_entries[str(bot.get_instance_id())] = {
		"name": label,
		"team": team,
		"vehicle": v_name,
		"kills": 0,
		"assists": 0,
		"caps": 0,
		"deaths": 0,
		"score": 0,
		"is_player": false,
	}

func register_enemy_plane(plane: Node):
	_bot_counter += 1
	var label := "D\u00fc\u015fman-%d" % _bot_counter
	plane.set_meta("display_name", label)
	_scoreboard_entries[str(plane.get_instance_id())] = {
		"name": label, "team": "enemy", "vehicle": "F-86",
		"kills": 0, "assists": 0, "caps": 0, "deaths": 0, "score": 0,
		"is_player": false,
	}

func _build_capture_zones():
	var defs := [
		{"name": "A", "pos": Vector3(-580.0, 0.0, 0.0)},
		{"name": "B", "pos": Vector3(0.0, 0.0, 0.0)},
		{"name": "C", "pos": Vector3(580.0, 0.0, 0.0)},
	]
	for d in defs:
		var pos: Vector3 = d["pos"]
		pos.y = world.get_terrain_height(pos.x, pos.z) if world.has_method("get_terrain_height") else 0.0

		var ring = MeshInstance3D.new()
		var torus = TorusMesh.new()
		torus.inner_radius = ZONE_RADIUS - 0.35
		torus.outer_radius = ZONE_RADIUS
		torus.rings = 40
		torus.ring_segments = 8
		ring.mesh = torus
		ring.scale = Vector3(1.0, 0.14, 1.0)
		ring.position = pos + Vector3(0.0, 0.16, 0.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var rmat = StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.albedo_color = Color(0.88, 0.90, 0.94, 0.75)
		ring.material_override = rmat
		world.add_child(ring)

		var beacon = MeshInstance3D.new()
		var cyl = CylinderMesh.new()
		cyl.top_radius = 0.55
		cyl.bottom_radius = 0.55
		cyl.height = 36.0
		cyl.radial_segments = 12
		beacon.mesh = cyl
		beacon.position = pos + Vector3(0.0, 18.0, 0.0)
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var bmat = StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		bmat.albedo_color = Color(0.88, 0.90, 0.94, 0.22)
		beacon.material_override = bmat
		world.add_child(beacon)

		var lbl = Label3D.new()
		lbl.text = d["name"]
		lbl.font_size = 112
		lbl.outline_size = 18
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.position = pos + Vector3(0.0, 22.0, 0.0)
		world.add_child(lbl)

		capture_zones.append({
			"name": d["name"],
			"pos": pos,
			"radius": ZONE_RADIUS,
			"progress": 0.0,
			"owner": 0,
			"last_full_owner": 0,
			"contested": false,
			"player_contrib": 0.0,
			"ring_mat": rmat,
			"beacon_mat": bmat,
			"label": lbl,
			"pulse_t": 0.0,
		})

func _input(event: InputEvent):
	if match_ended:
		return
	if event is InputEventKey and event.physical_keycode == KEY_TAB:
		if event.pressed and not event.echo:
			_tab_held = true
			battle_hud.set_scoreboard_visible(true, _build_scoreboard_rows())
		elif not event.pressed:
			_tab_held = false
			battle_hud.set_scoreboard_visible(false)

func _build_scoreboard_rows() -> Array:
	var rows: Array = []
	for k in _scoreboard_entries:
		rows.append(_scoreboard_entries[k])
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["score"]) > int(b["score"])
	)
	return rows

func _process(delta: float):
	if match_ended or _ending_slowmo or get_tree().paused:
		return

	match_time_left = maxf(0.0, match_time_left - delta)
	_update_capture_zones(delta)
	_update_tickets(delta)
	_update_reinforcements(delta)
	_update_spawn_camp_alert(delta)
	_sync_hud()
	if _tab_held:
		battle_hud.set_scoreboard_visible(true, _build_scoreboard_rows())

func _update_spawn_camp_alert(delta: float):
	_spawn_alert_timer += delta
	if _spawn_alert_timer < 0.4:
		return
	_spawn_alert_timer = 0.0
	spawn_camp_alert = false
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or not (e is Node3D) or ("is_dead" in e and e.is_dead):
			continue
		for sp in world.ALLY_SPAWNS:
			if e.global_position.distance_to(sp) <= 75.0:
				spawn_camp_alert = true
				return

func _update_capture_zones(delta: float):
	var player = get_tree().get_first_node_in_group("player")
	var allies = get_tree().get_nodes_in_group("ally")
	var enemies = get_tree().get_nodes_in_group("enemy")

	var player_in_zone_name := ""
	var player_in_zone_prog := 0.0
	var player_in_zone_contested := false

	for z in capture_zones:
		var z_pos: Vector3 = z["pos"]
		var r: float = float(z["radius"])
		var ally_count := 0
		var player_inside := false

		if is_instance_valid(player) and player is Node3D and not player.is_in_group("aircraft") and not ("is_dead" in player and player.is_dead):
			if Vector2(player.global_position.x - z_pos.x, player.global_position.z - z_pos.z).length() <= r:
				ally_count += 1
				player_inside = true

		for a in allies:
			if is_instance_valid(a) and a is Node3D and not a.is_in_group("aircraft") and not ("is_dead" in a and a.is_dead):
				if Vector2(a.global_position.x - z_pos.x, a.global_position.z - z_pos.z).length() <= r:
					ally_count += 1

		var enemy_count := 0
		for e in enemies:
			if is_instance_valid(e) and e is Node3D and not e.is_in_group("aircraft") and not ("is_dead" in e and e.is_dead):
				if Vector2(e.global_position.x - z_pos.x, e.global_position.z - z_pos.z).length() <= r:
					enemy_count += 1

		var contested: bool = (ally_count > 0 and enemy_count > 0)
		z["contested"] = contested
		var prog: float = float(z["progress"])
		var active_cap := false

		if not contested:
			if ally_count > 0 and prog < 1.0:
				var mult := 1.0 + minf(float(ally_count - 1), 2.0) * 0.175
				var rate := (1.0 / 12.0) if prog < 0.0 else (1.0 / 18.0)
				prog = minf(1.0, prog + rate * mult * delta)
				active_cap = true
				if player_inside:
					z["player_contrib"] = minf(1.0, float(z["player_contrib"]) + delta / 14.0)
			elif enemy_count > 0 and prog > -1.0:
				var mult := 1.0 + minf(float(enemy_count - 1), 2.0) * 0.175
				var rate := (1.0 / 12.0) if prog > 0.0 else (1.0 / 18.0)
				prog = maxf(-1.0, prog - rate * mult * delta)
				active_cap = true
			if enemy_count > 0 or not player_inside:
				z["player_contrib"] = maxf(0.0, float(z["player_contrib"]) - delta / 14.0)
		z["progress"] = prog

		var prev_owner: int = int(z["owner"])
		var new_owner := prev_owner
		if prog >= 0.99:
			new_owner = 1
		elif prog <= -0.99:
			new_owner = -1
		elif prev_owner == 1 and prog <= 0.0:
			new_owner = 0
		elif prev_owner == -1 and prog >= 0.0:
			new_owner = 0
		z["owner"] = new_owner

		if new_owner != prev_owner and new_owner != 0:
			var prev_full: int = int(z["last_full_owner"])
			z["last_full_owner"] = new_owner
			if new_owner > 0:
				if prev_full < 0:
					enemy_tickets = maxf(0.0, enemy_tickets - 150.0)
				var contrib: float = float(z["player_contrib"])
				if player_inside or contrib > 0.15:
					var reward := int(round(lerpf(100.0, 250.0, clampf(contrib, 0.25, 1.0))))
					sp += reward
					stats["captures"] += 1
					stats["score"] += reward
					_scoreboard_entries["player"]["caps"] += 1
					_scoreboard_entries["player"]["score"] += reward
				battle_hud.add_kill_feed_entry("Müttefik", true, "Bölge %s" % z["name"], false, "Ele Geçirdi")
			else:
				if prev_full > 0:
					ally_tickets = maxf(0.0, ally_tickets - 150.0)
				battle_hud.add_kill_feed_entry("Düşman", false, "Bölge %s" % z["name"], true, "Ele Geçirdi")
			z["player_contrib"] = 0.0

		if player_inside:
			player_in_zone_name = str(z["name"])
			player_in_zone_prog = prog
			player_in_zone_contested = contested

		z["pulse_t"] = float(z["pulse_t"]) + delta
		var col := Color(0.88, 0.90, 0.94)
		if new_owner > 0:
			col = Color(0.28, 0.68, 1.0)
		elif new_owner < 0:
			col = Color(1.0, 0.28, 0.24)
		var ring_alpha := 0.78
		if contested or active_cap:
			ring_alpha = 0.45 + 0.45 * sin(float(z["pulse_t"]) * 6.5)

		(z["ring_mat"] as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, ring_alpha)
		(z["beacon_mat"] as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 0.22)
		(z["label"] as Label3D).modulate = col

	battle_hud.update_player_cap_indicator(player_in_zone_name, player_in_zone_prog, player_in_zone_contested)

func get_ai_objective(team: String, from_pos: Vector3) -> Vector3:
	var target_sign := 1 if team == "ally" else -1
	var best_pos := Vector3.ZERO
	var best_dist := 999999.0
	for z in capture_zones:
		if int(z["owner"]) != target_sign:
			var z_pos: Vector3 = z["pos"]
			var d: float = from_pos.distance_to(z_pos)
			if d < best_dist:
				best_dist = d
				best_pos = z_pos
	if best_dist < 900000.0:
		return best_pos
	if not capture_zones.is_empty():
		return capture_zones[randi() % capture_zones.size()]["pos"]
	return Vector3.ZERO

func _update_tickets(delta: float):
	var ally_caps := 0
	var enemy_caps := 0
	for z in capture_zones:
		var o: int = int(z["owner"])
		if o > 0:
			ally_caps += 1
		elif o < 0:
			enemy_caps += 1

	var diff := absi(ally_caps - enemy_caps)
	var bleed := 0.0
	if diff == 1:
		bleed = 25.0
	elif diff == 2:
		bleed = 55.0
	elif diff >= 3:
		bleed = 95.0

	if ally_caps > enemy_caps:
		enemy_tickets = maxf(0.0, enemy_tickets - bleed * delta)
	elif enemy_caps > ally_caps:
		ally_tickets = maxf(0.0, ally_tickets - bleed * delta)

	if enemy_tickets <= 0.0:
		_trigger_end_match(true, "Düşman biletleri tükendi.")
	elif ally_tickets <= 0.0:
		_trigger_end_match(false, "Müttefik biletleri tükendi.")
	elif match_time_left <= 0.0:
		_trigger_end_match(ally_tickets >= enemy_tickets, "Maç süresi doldu.")

func _update_reinforcements(delta: float):
	if enemy_tickets > 500.0:
		var enemy_tanks := 0
		for e in get_tree().get_nodes_in_group("enemy"):
			if is_instance_valid(e) and not e.is_in_group("aircraft"):
				enemy_tanks += 1
		if enemy_tanks < 9:
			_enemy_reinforce_timer += delta
			if _enemy_reinforce_timer >= 11.0:
				_enemy_reinforce_timer = 0.0
				world.spawn_bot_tank("enemy")
		else:
			_enemy_reinforce_timer = 0.0

		var enemy_planes := get_tree().get_nodes_in_group("enemy_aircraft").size()
		if enemy_planes < 2:
			_plane_reinforce_timer += delta
			if _plane_reinforce_timer >= 14.0:
				_plane_reinforce_timer = 0.0
				world.spawn_enemy_planes(1)
		else:
			_plane_reinforce_timer = 0.0

	if ally_tickets > 500.0:
		var ally_tanks := get_tree().get_nodes_in_group("ally").size()
		if ally_tanks < 4:
			_ally_reinforce_timer += delta
			if _ally_reinforce_timer >= 12.0:
				_ally_reinforce_timer = 0.0
				world.spawn_bot_tank("ally")
		else:
			_ally_reinforce_timer = 0.0

func _sync_hud():
	if battle_hud != null:
		battle_hud.update_battle_status(ally_tickets, enemy_tickets, MAX_TICKETS, match_time_left, capture_zones, sp, int(BASE_SP_COSTS["plane_guns"]))

func _get_unit_label(node: Node) -> String:
	if not is_instance_valid(node):
		return "Çarpışma"
	if node.is_in_group("player"):
		if node.is_in_group("aircraft"):
			return "Oyuncu (F-86)"
		var tc: String = str(node.get("tank_class")) if "tank_class" in node else "medium"
		return "Oyuncu (%s)" % str(VehicleData.get_tank_spec(tc).get("short_name", "Panther"))
	if node.is_in_group("enemy_aircraft"):
		return "Düşman F-86"
	var base_name: String = str(node.get_meta("display_name")) if node.has_meta("display_name") else "Bot"
	if "tank_class" in node:
		return "%s (%s)" % [base_name, str(VehicleData.get_tank_spec(str(node.tank_class)).get("short_name", "Panther"))]
	return base_name

func _is_node_ally(node: Node) -> bool:
	if not is_instance_valid(node):
		return false
	return node.is_in_group("player") or node.is_in_group("ally")

func record_hit(attacker: Node, target: Node, penetrated: bool):
	if match_ended or _ending_slowmo:
		return
	if is_instance_valid(attacker) and attacker.is_in_group("player") and is_instance_valid(target) and not _is_node_ally(target):
		stats["hits"] += 1
		var gain := 30 if penetrated else 10
		sp += gain
		stats["score"] += gain
		_scoreboard_entries["player"]["score"] += gain
		if penetrated:
			stats["penetrations"] += 1

func record_bounce(defender: Node):
	if match_ended or _ending_slowmo:
		return
	if is_instance_valid(defender) and defender.is_in_group("player"):
		sp += 10
		stats["score"] += 10
		_scoreboard_entries["player"]["score"] += 10

func record_kill(attacker: Node, victim: Node, weapon_name: String, ammo_rack := false, damagers: Array = []):
	if match_ended or _ending_slowmo:
		return
	var victim_is_ally := _is_node_ally(victim)
	var victim_is_plane := is_instance_valid(victim) and victim.is_in_group("aircraft")
	var ticket_loss := 150.0 if victim_is_plane else 100.0

	if victim_is_ally:
		ally_tickets = maxf(0.0, ally_tickets - ticket_loss)
		if is_instance_valid(victim) and victim.is_in_group("player"):
			stats["deaths"] += 1
			_scoreboard_entries["player"]["deaths"] += 1
			if not victim_is_plane and "tank_class" in victim:
				last_dead_tank_class = str(victim.tank_class)
	else:
		enemy_tickets = maxf(0.0, enemy_tickets - ticket_loss)

	if is_instance_valid(attacker):
		if attacker.is_in_group("player") and not victim_is_ally:
			if victim_is_plane:
				stats["plane_kills"] += 1
				sp += 200
				stats["score"] += 200
				_scoreboard_entries["player"]["score"] += 200
			else:
				stats["tank_kills"] += 1
				sp += 150
				stats["score"] += 150
				_scoreboard_entries["player"]["score"] += 150
			_scoreboard_entries["player"]["kills"] += 1
		elif _scoreboard_entries.has(str(attacker.get_instance_id())):
			var sb_a: Dictionary = _scoreboard_entries[str(attacker.get_instance_id())]
			sb_a["kills"] += 1
			sb_a["score"] += 150

	if is_instance_valid(victim) and _scoreboard_entries.has(str(victim.get_instance_id())):
		_scoreboard_entries[str(victim.get_instance_id())]["deaths"] += 1
		if not victim.is_in_group("player"):
			_scoreboard_entries.erase(str(victim.get_instance_id()))

	for d_node in damagers:
		if is_instance_valid(d_node) and d_node != attacker and d_node.is_in_group("player") and not victim_is_ally:
			stats["assists"] += 1
			sp += 80
			stats["score"] += 80
			_scoreboard_entries["player"]["assists"] += 1
			_scoreboard_entries["player"]["score"] += 80

	var atk_name := _get_unit_label(attacker)
	var atk_ally := _is_node_ally(attacker)
	var vic_name := _get_unit_label(victim)
	battle_hud.add_kill_feed_entry(atk_name, atk_ally, vic_name, victim_is_ally, weapon_name, ammo_rack)

	if is_instance_valid(victim) and victim.is_in_group("player"):
		battle_hud.show_death_banner("%s [%s]" % [atk_name, weapon_name])

	if enemy_tickets <= 0.0:
		_trigger_end_match(true, "Düşman kuvvetleri imha edildi.")
	elif ally_tickets <= 0.0:
		_trigger_end_match(false, "Müttefik kuvvetleri tükendi.")

func on_player_destroyed():
	if match_ended or _ending_slowmo or _deploy_pending:
		return
	_deploy_pending = true
	get_tree().create_timer(3.5, false).timeout.connect(func():
		_deploy_pending = false
		if not match_ended and not _ending_slowmo and is_inside_tree():
			var costs := _get_current_sp_costs()
			var min_tank := mini(int(costs["light"]), mini(int(costs["medium"]), int(costs["heavy"])))
			if sp < min_tank:
				sp = min_tank
			open_deploy_menu()
	)

func _get_current_sp_costs() -> Dictionary:
	var costs := BASE_SP_COSTS.duplicate()
	if last_dead_tank_class != "" and costs.has(last_dead_tank_class):
		costs[last_dead_tank_class] = int(costs[last_dead_tank_class]) * 2
	return costs

func open_deploy_menu():
	if match_ended or _ending_slowmo:
		return
	var ally_pos_list: Array[Vector3] = []
	for a in get_tree().get_nodes_in_group("ally"):
		if is_instance_valid(a) and a is Node3D:
			ally_pos_list.append(a.global_position)
	battle_hud.show_deploy_menu(sp, _get_current_sp_costs(), ally_tickets, enemy_tickets, world, capture_zones, ally_pos_list)

func _on_deploy_requested(mode: String, tank_class: String, spawn_choice: int, loadout: String):
	if match_ended or _ending_slowmo:
		return
	var costs := _get_current_sp_costs()
	var cost_key := ("plane_cas" if loadout == "cas" else "plane_guns") if mode == "plane" else tank_class
	var cost: int = int(costs.get(cost_key, 120))
	if sp < cost:
		return
	sp -= cost
	battle_hud.hide_deploy_menu()

	var scene_root := get_tree().current_scene
	if scene_root == null:
		return

	var old_player = get_tree().get_first_node_in_group("player")
	if is_instance_valid(old_player):
		if "plane_hud" in old_player and is_instance_valid(old_player.plane_hud):
			old_player.plane_hud.hide_on_death()
			old_player.plane_hud.queue_free()
		old_player.remove_from_group("player")
		old_player.remove_from_group("damageable")
		old_player.remove_from_group("aircraft")
		old_player.queue_free()

	get_tree().root.set_meta("selected_vehicle_mode", mode)
	get_tree().root.set_meta("selected_plane_loadout", loadout)
	if mode == "tank":
		get_tree().root.set_meta("selected_tank_class", tank_class)
		_scoreboard_entries["player"]["vehicle"] = str(VehicleData.get_tank_spec(tank_class).get("short_name", "Panther"))
		var hud_node = scene_root.get_node_or_null("HUD")
		if hud_node != null:
			hud_node.visible = true
		var new_tank = CharacterBody3D.new()
		new_tank.set_script(TankScript)
		var spawn_pt: Vector3 = world.find_safe_tank_spawn(1, spawn_choice)
		new_tank.position = spawn_pt
		scene_root.add_child(new_tank)
	else:
		_scoreboard_entries["player"]["vehicle"] = "F-86 CAS" if loadout == "cas" else "F-86"
		var new_plane = CharacterBody3D.new()
		new_plane.set_script(PlaneScript)
		if spawn_choice == 1:
			new_plane.position = world.AIR_SPAWN_POSITION
			new_plane.set_meta("air_spawn_speed", 140.0)
		else:
			new_plane.position = world.AIRFIELD_SPAWN_POSITION
		new_plane.rotation.y = PI
		scene_root.add_child(new_plane)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _trigger_end_match(victory: bool, reason: String):
	if match_ended or _ending_slowmo:
		return
	_ending_slowmo = true
	Engine.time_scale = 0.35
	get_tree().create_timer(2.0, true, false, true).timeout.connect(func():
		Engine.time_scale = 1.0
		_ending_slowmo = false
		match_ended = true
		get_tree().paused = true
		battle_hud.show_end_screen(victory, reason, MATCH_DURATION - match_time_left, ally_tickets, enemy_tickets, stats)
	)

func restore_initial_vehicle_meta():
	get_tree().root.set_meta("selected_vehicle_mode", _initial_vehicle_mode)
	get_tree().root.set_meta("selected_tank_class", _initial_tank_class)
	get_tree().root.set_meta("selected_plane_loadout", _initial_plane_loadout)

func _on_restart_requested():
	restore_initial_vehicle_meta()
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().reload_current_scene()

func _on_hangar_requested():
	Engine.time_scale = 1.0
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/hangar.tscn")
