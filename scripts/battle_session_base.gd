extends Node


var _scoreboard_entries: Dictionary = {}

var _initial_vehicle_mode := "tank"
var _initial_tank_class := "medium"
var _initial_plane_loadout := "cas"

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

func _init_player_scoreboard():
	var mode: String = get_tree().root.get_meta("selected_vehicle_mode", "tank")
	var v_name := "F-86" if mode == "plane" else str(VehicleData.get_tank_spec(get_tree().root.get_meta("selected_tank_class", "medium")).get("short_name", "Panther"))
	_scoreboard_entries["player"] = {
		"name": tr("UI_PLAYER"),
		"team": "ally",
		"vehicle": v_name,
		"kills": 0,
		"assists": 0,
		"caps": 0,
		"deaths": 0,
		"score": 0,
		"is_player": true,
	}


func _build_scoreboard_rows() -> Array:
	var rows: Array = []
	for k in _scoreboard_entries:
		rows.append(_scoreboard_entries[k])
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["score"]) > int(b["score"])
	)
	return rows

func _track_scoreboard_lifetime(bot: Node) -> void:
	var key := str(bot.get_instance_id())
	var on_exit := _remove_scoreboard_entry.bind(key)
	if not bot.tree_exiting.is_connected(on_exit):
		bot.tree_exiting.connect(on_exit, CONNECT_ONE_SHOT)

func _remove_scoreboard_entry(key: String) -> void:
	_scoreboard_entries.erase(key)
