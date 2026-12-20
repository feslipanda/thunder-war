class_name TankSFX
extends Node

const IDLE_STREAM = preload("res://assets/sfx/idle.mp3")
const DRIVE_STREAM = preload("res://assets/sfx/driving.mp3")
const AMMO_EXPLOSION_STREAM = preload("res://assets/sfx/explosion.mp3")

var idle_player: AudioStreamPlayer
var drive_player: AudioStreamPlayer

func _ready():
	var idle_stream = IDLE_STREAM
	if idle_stream != null:
		if "loop" in idle_stream:
			idle_stream.loop = true
		idle_player = AudioStreamPlayer.new()
		idle_player.stream = idle_stream
		idle_player.volume_db = -2.0
		add_child(idle_player)
		idle_player.play()

	var drive_stream = DRIVE_STREAM
	if drive_stream != null:
		if "loop" in drive_stream:
			drive_stream.loop = true
		drive_player = AudioStreamPlayer.new()
		drive_player.stream = drive_stream
		drive_player.volume_db = -2.0
		add_child(drive_player)

func update_engine(_delta: float, _rpm: float, speed_mps: float, max_speed: float, throttle: int, engine_ok: bool):
	if not engine_ok:
		if idle_player != null and idle_player.playing:
			idle_player.stop()
		if drive_player != null and drive_player.playing:
			drive_player.stop()
		return

	var moving = abs(speed_mps) > 0.35 or throttle != 0
	if moving:
		if idle_player != null and idle_player.playing:
			idle_player.stop()
		if drive_player != null:
			var spd_t = clamp(abs(speed_mps) / max(max_speed, 0.1), 0.0, 1.0)
			drive_player.pitch_scale = lerp(0.92, 1.15, spd_t)
			if not drive_player.playing:
				drive_player.play()
	else:
		if drive_player != null and drive_player.playing:
			drive_player.stop()
		if idle_player != null and not idle_player.playing:
			idle_player.play()

static func play_ammo_explosion(owner_node: Node, pos: Vector3):
	var exp_stream = AMMO_EXPLOSION_STREAM
	if exp_stream == null or not is_instance_valid(owner_node) or not owner_node.is_inside_tree():
		return
	var scene_root = owner_node.get_tree().current_scene
	if scene_root == null:
		return
	var p = AudioStreamPlayer3D.new()
	p.stream = exp_stream
	p.unit_size = 22.0
	p.max_distance = 260.0
	p.volume_db = 2.0
	p.position = pos
	scene_root.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
