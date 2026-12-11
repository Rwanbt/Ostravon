class_name ArenaTrainingConfig
extends Resource

const SAVE_PATH := "user://arena_training.json"
const FORMAT_VERSION := 1
enum Arsenal { RANDOM, PISTOL, SMG, SNIPER, MIRROR }
enum Exercise { FREE, AIM, DUEL, SURVIVAL }
const EXERCISE_LABELS := ["Combat libre", "Aim — cibles mobiles", "Duel chronométré", "Survie — 1 vs 3"]
const EXERCISE_DESCRIPTIONS := [
	"Combat continu ou manches, sans limite de temps.",
	"Les adversaires se déplacent et esquivent mais ne tirent pas. Travaille le suivi, les changements de cible et la précision.",
	"Un adversaire actif. Travaille les angles, la précision et la gestion du duel.",
	"Trois adversaires actifs. Travaille la couverture, les rotations et la survie sous pression.",
]

@export var exercise := Exercise.FREE
@export_range(30, 300, 15) var duration_seconds := 60
@export_range(0, 3) var bot_count := 1
@export_range(0, 4) var difficulty := 1
@export var rounds := false
@export var projectiles := false
@export var arsenal := Arsenal.RANDOM
@export_range(0.0, 5.0, 0.1) var respawn_delay := 1.5
@export_range(0.0, 5.0, 0.1) var protection_time := 2.5
@export var safe_random_spawn := true
@export var full_health := true
@export var restore_ammo := true
@export var squad_coordination := true
@export var advanced_mobility := true
@export var audio_perception := true


func to_data() -> Dictionary:
	return {"version": FORMAT_VERSION, "exercise": exercise, "duration_seconds": duration_seconds,
		"bot_count": bot_count, "difficulty": difficulty,
		"rounds": rounds, "projectiles": projectiles, "arsenal": arsenal, "respawn_delay": respawn_delay,
		"protection_time": protection_time, "safe_random_spawn": safe_random_spawn,
		"full_health": full_health, "restore_ammo": restore_ammo,
		"squad_coordination": squad_coordination, "advanced_mobility": advanced_mobility,
		"audio_perception": audio_perception}


static func from_data(data: Dictionary) -> ArenaTrainingConfig:
	var config := ArenaTrainingConfig.new()
	config.exercise = int(_number(data, "exercise", 0, 0, Exercise.size() - 1)) as Exercise
	config.duration_seconds = int(_number(data, "duration_seconds", 60, 30, 300))
	config.bot_count = int(_number(data, "bot_count", 1, 0, 3))
	config.difficulty = int(_number(data, "difficulty", 1, 0, 4))
	config.arsenal = int(_number(data, "arsenal", 0, 0, 4)) as Arsenal
	config.respawn_delay = _number(data, "respawn_delay", 1.5, 0.0, 5.0)
	config.protection_time = _number(data, "protection_time", 2.5, 0.0, 5.0)
	for key: String in ["rounds", "projectiles", "safe_random_spawn", "full_health", "restore_ammo",
			"squad_coordination", "advanced_mobility", "audio_perception"]:
		var value: Variant = data.get(key)
		if value is bool:
			config.set(key, value)
	config.normalize()
	return config


func normalize() -> void:
	match exercise:
		Exercise.AIM:
			bot_count = maxi(1, bot_count)
			rounds = false
		Exercise.DUEL:
			bot_count = 1
			rounds = false
		Exercise.SURVIVAL:
			bot_count = 3
			rounds = false


func timed() -> bool:
	return exercise != Exercise.FREE


static func _number(data: Dictionary, key: String, fallback: float, lower: float, upper: float) -> float:
	var value: Variant = data.get(key)
	if not SettingsValues.is_finite_number(value):
		return fallback
	return clampf(float(value), lower, upper)


static func load_saved() -> ArenaTrainingConfig:
	return from_data(JsonFile.read_versioned(SAVE_PATH, FORMAT_VERSION, "Arena training"))


func save() -> Error:
	return JsonFile.write_atomic(SAVE_PATH, to_data())
