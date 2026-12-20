extends RefCounted

# Each entry has equal weight. Only Arctic Pier uses the snow palette.
const PROFILES := [
	{
		"id": "harbor", "name": "Harbor City", "seed": 42, "frequency": 0.0028,
		"roads": [-100.0, 0.0, 100.0],
		"relief": 0.65, "landform": 5.0, "water": "west", "snow": 0.0,
		"weather": "clear", "time_of_day": "day",
		"base": Color(0.29, 0.32, 0.19), "dry": Color(0.41, 0.38, 0.25),
		"rock": Color(0.38, 0.35, 0.29), "leaf": Color(0.16, 0.25, 0.10),
		"leaf_light": Color(0.31, 0.39, 0.17), "trees": 1.0
	},
	{
		"id": "arctic", "name": "Arctic Pier", "seed": 183, "frequency": 0.0021,
		"roads": [-125.0, 0.0, 115.0],
		"relief": 0.8, "landform": 12.0, "water": "north", "snow": 0.94,
		"weather": "clear", "time_of_day": "day",
		"base": Color(0.73, 0.79, 0.82), "dry": Color(0.88, 0.91, 0.92),
		"rock": Color(0.29, 0.32, 0.34), "leaf": Color(0.16, 0.24, 0.19),
		"leaf_light": Color(0.32, 0.40, 0.32), "trees": 0.55
	},
	{
		"id": "woodland", "name": "Woodland Basin", "seed": 317, "frequency": 0.0025,
		"roads": [-110.0, 0.0, 135.0],
		"relief": 0.7, "landform": 10.0, "water": "river", "snow": 0.0,
		"weather": "clear", "time_of_day": "day",
		"base": Color(0.19, 0.28, 0.12), "dry": Color(0.32, 0.37, 0.18),
		"rock": Color(0.35, 0.33, 0.26), "leaf": Color(0.12, 0.23, 0.08),
		"leaf_light": Color(0.27, 0.37, 0.13), "trees": 1.35
	},
	{
		"id": "plateau", "name": "Ochre Plateau", "seed": 529, "frequency": 0.0019,
		"roads": [-130.0, 0.0, 90.0],
		"relief": 0.7, "landform": 15.0, "water": "none", "snow": 0.0,
		"weather": "clear", "time_of_day": "day",
		"base": Color(0.48, 0.34, 0.20), "dry": Color(0.63, 0.47, 0.29),
		"rock": Color(0.42, 0.29, 0.21), "leaf": Color(0.32, 0.31, 0.15),
		"leaf_light": Color(0.46, 0.42, 0.22), "trees": 0.18
	},
	{
		"id": "river", "name": "River Lowlands", "seed": 761, "frequency": 0.0027,
		"roads": [-85.0, 0.0, 125.0],
		"relief": 0.45, "landform": 3.0, "water": "river", "snow": 0.0,
		"weather": "clear", "time_of_day": "day",
		"base": Color(0.29, 0.36, 0.16), "dry": Color(0.42, 0.40, 0.23),
		"rock": Color(0.37, 0.36, 0.28), "leaf": Color(0.19, 0.29, 0.11),
		"leaf_light": Color(0.34, 0.42, 0.18), "trees": 0.8
	},
	{
		"id": "highland", "name": "Highland Meadow", "seed": 947, "frequency": 0.0018,
		"roads": [-145.0, 0.0, 105.0],
		"relief": 0.75, "landform": 18.0, "water": "none", "snow": 0.0,
		"weather": "clear", "time_of_day": "day",
		"base": Color(0.27, 0.35, 0.19), "dry": Color(0.41, 0.43, 0.25),
		"rock": Color(0.38, 0.37, 0.32), "leaf": Color(0.18, 0.27, 0.12),
		"leaf_light": Color(0.33, 0.40, 0.20), "trees": 0.7
	},
]

static func pick(weather_override := "", time_override := "") -> Dictionary:
	var profile: Dictionary = PROFILES[randi_range(0, PROFILES.size() - 1)].duplicate(true)
	if weather_override != "":
		profile["weather"] = weather_override
	if time_override != "":
		profile["time_of_day"] = time_override
	return profile
