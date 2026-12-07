class_name GamepadSettings
extends RefCounted

## Controller conditioning: dead zones, response curve and look speed, kept
## apart from the key bindings. There is no aim assist: the former policy only
## damped partial deflections whatever the target (a hidden slowdown).
##
## WHY a separate owner: the bindings live in the InputMap and are rebindable
## per action, while these values describe how an analogue stick is turned into
## a look rate. Mixing them would make a rebind rewrite tuning, and a tuning
## change rewrite the bindings.
##
## The structure follows the reference settings model recovered from the
## analysed games: sensitivity per zoom stage, per device, with a response curve
## per channel (see docs/GAMEPAD_INPUT.md for the sources and their limits).

## Look sensitivity in degrees per second at full stick deflection, split by
## zoom stage so a scoped shot does not inherit the hip-fire speed.
const LOOK_SPEEDS: Dictionary[StringName, float] = {
	&"hip": 190.0,
	&"ads": 110.0,
	&"scope": 60.0,
}

const DEFAULTS := {
	&"deadzone_inner": 0.18,
	&"deadzone_outer": 0.92,
	&"curve": 1.4,
	&"look_speed_hip": 190.0,
	&"look_speed_ads": 110.0,
	&"look_speed_scope": 60.0,
	&"invert_x": false,
	&"invert_y": false,
	&"vibration": 0.6,
}

const RANGES := {
	&"deadzone_inner": Vector2(0.0, 0.6),
	&"deadzone_outer": Vector2(0.4, 1.0),
	&"curve": Vector2(1.0, 3.0),
	&"look_speed_hip": Vector2(40.0, 600.0),
	&"look_speed_ads": Vector2(20.0, 400.0),
	&"look_speed_scope": Vector2(10.0, 300.0),
	&"vibration": Vector2(0.0, 1.0),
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


const AIM_STAGES: Array[StringName] = [&"hip", &"ads", &"scope"]
