extends RefCounted

const TANKS := {
	"light": {
		"forward_speed_mps": 56.0 / 3.6,
		"reverse_speed_mps": 24.0 / 3.6,
		"reload_time": 1.6,
		"crew_count": 4,
		"model_scale": 0.98,
	},
	"medium": {
		"forward_speed_mps": 40.0 / 3.6,
		"reverse_speed_mps": 18.0 / 3.6,
		"reload_time": 2.0,
		"crew_count": 4,
		"model_scale": 1.3,
	},
	"heavy": {
		"forward_speed_mps": 28.0 / 3.6,
		"reverse_speed_mps": 12.0 / 3.6,
		"reload_time": 2.8,
		"crew_count": 5,
		"model_scale": 1.52,
	},
}

const PLANE := {
	"max_speed_mps": 165.0,
	"gun_reload_time": 0.09,
}
