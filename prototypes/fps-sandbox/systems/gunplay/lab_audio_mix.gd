class_name LabAudioMix
extends RefCounted
## Development mix only. Master and Effects remain player preferences.
const PATH := "user://lab_audio_mix.cfg"
const DEFAULTS := {&"Footsteps": -4.0, &"Gunshots": 6.0, &"BodyHits": 0.0,
	&"TargetHits": 0.0, &"WorldImpacts": 0.0, &"Reloads": 0.0,
	&"Handling": 0.0, &"Melee": 0.0}
# Per-event presentation levels; the bus sliders are separate trim offsets.
const BASE_DB := {&"Footsteps": -16.0, &"Gunshots": -4.0, &"BodyHits": -19.0,
	&"TargetHits": -16.0, &"WorldImpacts": -19.0, &"Reloads": -17.0,
	&"Handling": -21.0, &"Melee": -18.0}
# Global event headroom keeps the old relative mix intact at the preferred
# +6 dB shot trim, while leaving room for the additional +6 dB adjustment.
const EVENT_HEADROOM_DB := -7.0
const MIN_DB := -48.0
const MAX_DB := 6.0
const GUNSHOT_MAX_DB := 12.0

static func max_gain_db(bus: StringName) -> float:
	return GUNSHOT_MAX_DB if bus == &"Gunshots" else MAX_DB

static func set_gain(bus: StringName, db: float) -> void:
	if not DEFAULTS.has(bus) or not is_finite(db):
		return
	var index := AudioServer.get_bus_index(bus)
	if index >= 0:
		AudioServer.set_bus_volume_db(index, clampf(db, MIN_DB, max_gain_db(bus)))

static func gain(bus: StringName) -> float:
	var index := AudioServer.get_bus_index(bus)
	return AudioServer.get_bus_volume_db(index) if index >= 0 else 0.0

static func snapshot() -> Dictionary:
	var result := {}
	for bus: StringName in DEFAULTS:
		result[bus] = gain(bus)
	return result

static func apply(values: Dictionary) -> void:
	for bus: StringName in DEFAULTS:
		var value: Variant = values.get(bus, DEFAULTS[bus])
		if value is float or value is int:
			set_gain(bus, float(value))
		else:
			set_gain(bus, DEFAULTS[bus])

static func save_mix() -> Error:
	var config := ConfigFile.new()
	for bus: StringName in DEFAULTS:
		config.set_value("mix", bus, gain(bus))
	return config.save(PATH)

static func load_mix() -> Error:
	var config := ConfigFile.new()
	var error := config.load(PATH)
	if error != OK:
		return error
	var values := {}
	for bus: StringName in DEFAULTS:
		values[bus] = config.get_value("mix", bus, DEFAULTS[bus])
	apply(values)
	return OK


static func import_json(raw: String) -> bool:
	var values: Variant = JSON.parse_string(raw)
	if not values is Dictionary or values.size() != DEFAULTS.size():
		return false
	for bus: StringName in DEFAULTS:
		var value: Variant = values.get(String(bus))
		if not (value is float or value is int) or not is_finite(float(value)) or float(value) < MIN_DB or float(value) > max_gain_db(bus):
			return false
	apply(values)
	return true


static func event_gain_db(bus: StringName, bank: StringName = &"", gain: float = 1.0) -> float:
	return float(BASE_DB[bus]) + EVENT_HEADROOM_DB + linear_to_db(maxf(gain, 0.0001)) + (RecordedAudio.footstep_gain_db(bank) if bus == &"Footsteps" else 0.0)
