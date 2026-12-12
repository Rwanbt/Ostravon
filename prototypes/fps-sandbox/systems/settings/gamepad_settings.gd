class_name GamepadSettings
extends RefCounted

## Controller conditioning: dead zones, response curve, look speed, per-zoom
## axis scales and the optional time-based look stages, kept apart from the key
## bindings. There is no aim assist: the former policy only damped partial
## deflections whatever the target (a hidden slowdown).
##
## The same profile also stores the gamepad glyph family, because the symbol
## style belongs to the controller the player uses and resets with its tuning.
##
## WHY a separate owner: the bindings live in the InputMap and are rebindable
## per action, while these values describe how an analogue stick is turned into
## a look rate. Mixing them would make a rebind rewrite tuning, and a tuning
## change rewrite the bindings.
##
## The structure follows the reference settings model recovered from the
## analysed games: sensitivity per zoom stage, per device, with independent
## horizontal/vertical axes, a response curve per channel and optional
## acceleration and sustained-deflection boost stages. Every time-based stage
## is neutral at its default, so an untouched profile keeps the direct feel.

const DEFAULTS := {
	&"deadzone_inner": 0.18,
	&"deadzone_outer": 0.92,
	&"curve": 1.4,
	&"look_speed_hip": 190.0,
	&"look_speed_ads": 110.0,
	&"invert_x": false,
	&"invert_y": false,
	&"look_scale_hip_x": 1.0,
	&"look_scale_hip_y": 1.0,
	&"look_scale_ads_x": 1.0,
	&"look_scale_ads_y": 1.0,
	&"movement_deadzone": 0.2,
	&"sprint_stick_enabled": false,
	&"sprint_stick_threshold": 0.75,
	&"look_acceleration_enabled": false,
	&"look_acceleration_floor": 0.35,
	&"look_acceleration_ramp": 0.25,
	&"look_boost_threshold": 0.6,
	&"look_boost_delay": 0.35,
	&"look_boost_ramp": 0.2,
	&"look_boost_multiplier": 1.0,
	&"glyph_family": 0,
}

## Visual family used by the gamepad prompts, persisted with the conditioning so
## a player keeps the symbols of their own controller. AUTO follows the pad
## detected by GamepadGlyphs; the two other values force a family. The stored
## value is an enum, never a free number: sanitised() rejects anything else and
## falls back to AUTO, which reset_gamepad() also restores.
const GLYPH_FAMILY_AUTO: int = 0
const GLYPH_FAMILY_XBOX: int = 1
const GLYPH_FAMILY_PLAYSTATION: int = 2
const GLYPH_FAMILIES: Array[int] = [
	GLYPH_FAMILY_AUTO, GLYPH_FAMILY_XBOX, GLYPH_FAMILY_PLAYSTATION,
]

const RANGES := {
	&"deadzone_inner": Vector2(0.0, 0.6),
	&"deadzone_outer": Vector2(0.4, 1.0),
	&"curve": Vector2(1.0, 3.0),
	&"look_speed_hip": Vector2(40.0, 600.0),
	&"look_speed_ads": Vector2(20.0, 400.0),
	&"look_scale_hip_x": Vector2(0.2, 3.0),
	&"look_scale_hip_y": Vector2(0.2, 3.0),
	&"look_scale_ads_x": Vector2(0.2, 3.0),
	&"look_scale_ads_y": Vector2(0.2, 3.0),
	&"movement_deadzone": Vector2(0.0, 0.8),
	&"sprint_stick_threshold": Vector2(0.35, 1.0),
	&"look_acceleration_floor": Vector2(0.0, 1.0),
	&"look_acceleration_ramp": Vector2(0.05, 0.6),
	&"look_boost_threshold": Vector2(0.1, 1.0),
	&"look_boost_delay": Vector2(0.0, 0.6),
	&"look_boost_ramp": Vector2(0.05, 0.6),
	&"look_boost_multiplier": Vector2(1.0, 2.0),
}

var _values: Dictionary = {}


func _init() -> void:
	_values = DEFAULTS.duplicate(true)


func get_value(key: StringName) -> Variant:
	return _values.get(key, DEFAULTS.get(key))


func set_value(key: StringName, value: Variant) -> void:
	if not DEFAULTS.has(key):
		push_warning("Unknown gamepad setting %s." % key)
		return
	_values[key] = sanitised(key, value)


## Clamps a stored value into its range, so a hand-edited or outdated file can
## never produce a stick that never reaches full speed.
static func sanitised(key: StringName, value: Variant) -> Variant:
	var fallback: Variant = DEFAULTS[key]
	if fallback is bool:
		return value if value is bool else fallback
	if not SettingsValues.is_finite_number(value):
		return fallback
	var number := float(value)
	if key == &"glyph_family":
		var family := int(number)
		if float(family) != number or not GLYPH_FAMILIES.has(family):
			return fallback
		return family
	if RANGES.has(key):
		var span: Vector2 = RANGES[key]
		return clampf(number, span.x, span.y)
	return number


func to_data() -> Dictionary:
	var stored := {}
	for key: StringName in _values:
		stored[String(key)] = _values[key]
	# An inverted pair is the same order on every axis: store it as one flag set.
	stored["deadzone_outer"] = maxf(float(get_value(&"deadzone_outer")),
		float(get_value(&"deadzone_inner")) + 0.05)
	return stored


func load_data(data: Variant) -> void:
	if not data is Dictionary:
		return
	for key: StringName in DEFAULTS:
		if data.has(String(key)):
			_values[key] = sanitised(key, data[String(key)])


## Maps a raw stick deflection in [-1, 1] to a look rate factor in [-1, 1]:
## the inner dead zone is removed, the outer one widens the ramp to full speed,
## and the curve bends the middle of the travel.
func response(axis: float) -> float:
	var inner := float(get_value(&"deadzone_inner"))
	var outer := float(get_value(&"deadzone_outer"))
	var magnitude := absf(axis)
	if magnitude <= inner:
		return 0.0
	var scale := maxf(outer, inner + 0.01) - inner
	var normalised := clampf((magnitude - inner) / scale, 0.0, 1.0)
	return signf(axis) * pow(normalised, float(get_value(&"curve")))


## Look rate in radians per second for the current zoom stage.
func look_rate(stage: StringName) -> float:
	var key: StringName = StringName("look_speed_%s" % stage)
	return deg_to_rad(float(get_value(key if DEFAULTS.has(key) else &"look_speed_hip")))


## Per-stage horizontal or vertical scale, so each zoom axis has its own
## sensitivity without duplicating the stage speed.
func axis_scale(stage: StringName, horizontal: bool) -> float:
	var axis := "x" if horizontal else "y"
	var key: StringName = StringName("look_scale_%s_%s" % [stage, axis])
	var fallback: StringName = StringName("look_scale_hip_%s" % axis)
	return float(get_value(key if DEFAULTS.has(key) else fallback))


## Radial dead zone of the movement stick, forwarded to Input.get_vector. The
## default matches the project action dead zone, so the feel does not change.
func movement_deadzone() -> float:
	return float(get_value(&"movement_deadzone"))


## Opt-in sprint from the forward travel of the movement stick: the player
## reaches it by pushing the stick instead of holding the sprint button. The
## threshold is a share of the stick's own forward travel, so it is the value
## the player reads on the slider and a keyboard forward input never reaches it.
## It is disabled by default, so an untouched profile keeps the sprint on its
## button.
func sprint_from_stick(forward: float) -> bool:
	return stick_sprint_enabled() and forward >= float(get_value(&"sprint_stick_threshold"))


func stick_sprint_enabled() -> bool:
	return bool(get_value(&"sprint_stick_enabled"))


## Gain applied on top of the response curve for the two optional time stages:
## acceleration ramps from its floor to 1 while the stick stays deflected, and
## the boost adds up to its multiplier after a sustained deflection. Both are
## neutral at their defaults, so an untouched profile keeps the direct feel.
func time_gain(deflected_for: float, boosted_for: float) -> float:
	var gain := 1.0
	if bool(get_value(&"look_acceleration_enabled")):
		var accel_ramp := float(get_value(&"look_acceleration_ramp"))
		var floor_gain := float(get_value(&"look_acceleration_floor"))
		gain *= lerpf(floor_gain, 1.0, clampf(deflected_for / accel_ramp, 0.0, 1.0))
	var boost := float(get_value(&"look_boost_multiplier"))
	if boost > 1.0:
		var boost_delay := float(get_value(&"look_boost_delay"))
		var boost_ramp := float(get_value(&"look_boost_ramp"))
		gain *= lerpf(1.0, boost, clampf((boosted_for - boost_delay) / boost_ramp, 0.0, 1.0))
	return gain


## Only these stages exist in play; add one with the zoom that uses it.
const AIM_STAGES: Array[StringName] = [&"hip", &"ads"]
