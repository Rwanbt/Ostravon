class_name BotDifficulty
extends RefCounted

const LABELS := ["Débutant", "Normal", "Avancé", "Expert", "Élite"]

var reaction: Vector2
var aim_error: Vector2
var turn_rate: float
var tracking: float
var memory: float
var aggression: float
var level: int
var vision_angle := 110.0
var vision_distance := 42.0
var hearing_scale := 1.0
var burst_size := 4.0
var burst_pause := 0.3
var decision_hold := 0.8
var strafe_speed := 0.75
var recoil_control := 0.4
var elevation_preference := 0.4
var mobility_preference := 0.5
var evasion_chance := 0.4
var chain_chance := 0.2
var evasion_cooldown := 3.0
var anticipation := 0.35
var adaptation := 0.4
var coordination := 0.5


static func from_level(index: int) -> BotDifficulty:
	var profile := BotDifficulty.new()
	profile.level = clampi(index, 0, 4)
	var i := profile.level
	profile.reaction = [Vector2(0.65, 0.95), Vector2(0.35, 0.55),
		Vector2(0.23, 0.38), Vector2(0.16, 0.26), Vector2(0.11, 0.19)][i]
	profile.aim_error = [Vector2(5, 9), Vector2(2.5, 5), Vector2(1.3, 3),
		Vector2(0.7, 1.8), Vector2(0.3, 1)][i]
	profile.turn_rate = [110.0, 165.0, 220.0, 300.0, 400.0][i]
	profile.tracking = [0.0, 0.04, 0.09, 0.14, 0.18][i]
	profile.memory = [2.0, 4.0, 6.0, 8.0, 10.0][i]
	profile.aggression = [0.28, 0.45, 0.6, 0.72, 0.85][i]
	profile.vision_angle = [85.0, 100.0, 110.0, 120.0, 130.0][i]
	profile.vision_distance = [25.0, 32.0, 38.0, 42.0, 48.0][i]
	profile.hearing_scale = [0.65, 0.85, 1.0, 1.1, 1.2][i]
	profile.burst_size = [2.0, 3.0, 4.0, 5.0, 6.0][i]
	profile.burst_pause = [0.65, 0.42, 0.30, 0.22, 0.15][i]
	profile.decision_hold = [1.4, 1.1, 0.85, 0.65, 0.5][i]
	profile.strafe_speed = [0.25, 0.55, 0.70, 0.85, 1.0][i]
	profile.recoil_control = [0.0, 0.2, 0.45, 0.65, 0.8][i]
	profile.elevation_preference = [0.0, 0.1, 0.35, 0.65, 0.8][i]
	profile.mobility_preference = [0.0, 0.0, 0.4, 0.65, 0.85][i]
	profile.evasion_chance = [0.0, 0.0, 0.3, 0.55, 0.8][i]
	profile.chain_chance = [0.0, 0.0, 0.1, 0.35, 0.6][i]
	profile.evasion_cooldown = [4.0, 4.0, 3.5, 3.0, 2.5][i]
	profile.anticipation = [0.0, 0.0, 0.35, 0.55, 0.75][i]
	profile.adaptation = [0.0, 0.0, 0.35, 0.65, 1.0][i]
	profile.coordination = [0.0, 0.0, 0.5, 0.75, 1.0][i]
	return profile


const PROFILE_PATH := "user://arena_ai_profiles.json"
const TUNING := [
	["reaction_min", "Réaction minimale (s)", 0.05, 2.0, 0.01],
	["reaction_max", "Réaction maximale (s)", 0.05, 2.0, 0.01],
	["error_min", "Erreur de visée min. (°)", 0.0, 20.0, 0.1],
	["error_max", "Erreur de visée max. (°)", 0.0, 20.0, 0.1],
	["turn_rate", "Rotation maximale (°/s)", 45.0, 720.0, 5.0],
	["tracking", "Horizon de suivi visuel (s)", 0.0, 0.5, 0.01],
	["memory", "Mémoire (s)", 0.5, 20.0, 0.5],
	["aggression", "Agressivité", 0.0, 1.0, 0.05],
	["vision_angle", "Champ de vision (°)", 30.0, 180.0, 5.0],
	["vision_distance", "Distance de vision (m)", 5.0, 70.0, 1.0],
	["hearing_scale", "Sensibilité auditive (×)", 0.0, 2.0, 0.05],
	["burst_size", "Tirs par rafale", 1.0, 12.0, 1.0],
	["burst_pause", "Pause entre rafales (s)", 0.05, 2.0, 0.05],
	["decision_hold", "Engagement tactique min. (s)", 0.2, 3.0, 0.05],
	["strafe_speed", "Intensité du déplacement latéral", 0.0, 1.0, 0.05],
	["recoil_control", "Compensation du recul (×)", 0.0, 1.0, 0.05],
	["elevation_preference", "Préférence pour les hauteurs", 0.0, 1.0, 0.05],
	["mobility_preference", "Préférence pour les raccourcis", 0.0, 1.0, 0.05],
	["evasion_chance", "Probabilité d’esquive après impact", 0.0, 1.0, 0.05],
	["chain_chance", "Probabilité d’enchaîner glissade / saut / roulade", 0.0, 1.0, 0.05],
	["evasion_cooldown", "Délai entre esquives réactives (s)", 0.5, 10.0, 0.1],
	["anticipation", "Horizon d’anticipation tactique (s)", 0.0, 1.0, 0.05],
	["adaptation", "Adaptation au style observé", 0.0, 1.0, 0.05],
	["coordination", "Coordination des engagements", 0.0, 1.0, 0.05],
]


func value(key: String) -> float:
	match key:
		"reaction_min": return reaction.x
		"reaction_max": return reaction.y
		"error_min": return aim_error.x
		"error_max": return aim_error.y
	return float(get(key))


func set_value(key: String, input: float) -> void:
	if not is_finite(input):
		return
	for spec: Array in TUNING:
		if spec[0] != key:
			continue
		var amount := clampf(input, float(spec[2]), float(spec[3]))
		match key:
			"reaction_min": reaction.x = minf(amount, reaction.y)
			"reaction_max": reaction.y = maxf(amount, reaction.x)
			"error_min": aim_error.x = minf(amount, aim_error.y)
			"error_max": aim_error.y = maxf(amount, aim_error.x)
			_: set(key, amount)
		return


func to_data() -> Dictionary:
	var data := {}
	for spec: Array in TUNING:
		data[spec[0]] = value(spec[0])
	return data


static func load_profile(index: int) -> BotDifficulty:
	var profile := from_level(index)
	var data := JsonFile.read_versioned(PROFILE_PATH, 1, "Arena AI")
	var profiles: Variant = data.get("profiles", {})
	if profiles is Dictionary:
		var saved: Variant = profiles.get(str(profile.level), {})
		if saved is Dictionary:
			for pair: Array in [["reaction_min", "reaction_max"], ["error_min", "error_max"]]:
				if SettingsValues.is_finite_number(saved.get(pair[0])) and SettingsValues.is_finite_number(saved.get(pair[1])):
					profile.set_value(pair[0], float(saved[pair[0]]))
					profile.set_value(pair[1], float(saved[pair[1]]))
					profile.set_value(pair[0], float(saved[pair[0]]))
			for spec: Array in TUNING:
				var key: String = spec[0]
				if SettingsValues.is_finite_number(saved.get(key)):
					profile.set_value(key, float(saved[key]))
	return profile


func save_profile() -> Error:
	var data := JsonFile.read_versioned(PROFILE_PATH, 1, "Arena AI")
	var profiles: Variant = data.get("profiles", {})
	if not profiles is Dictionary:
		profiles = {}
	profiles[str(level)] = to_data()
	return JsonFile.write_atomic(PROFILE_PATH, {"version": 1, "profiles": profiles})
