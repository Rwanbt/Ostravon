class_name GamepadTilt
extends RefCounted

## Controller tilt model: assigns InputMap actions to the left/right roll of a
## gamepad that exposes motion sensors (DualShock 4, DualSense, Switch Pro…).
##
## WHY a separate owner from GamepadChords and GamepadSettings: tilt is a sensor
## state polled from Input, not an InputEventJoypadMotion and not a stick
## conditioning value. The resolver owns the geometry, the neutral reference,
## the hysteresis and the configuration; the runtime owns sensors and injection.
##
## The roll is read from Input.get_joy_gravity, which the engine derives from the
## accelerometer and normalises to 9.80665 m/s². Unlike the gyroscope it does not
## drift, so a digital left/right assignment needs no calibration: the neutral
## reference is learned from the player's own grip for the first frames.
##
## Axes documented by Godot for a pad held in front of the player: +X is the
## pad's left side, +Y is its bottom, +Z points away from the player, and the
## accelerometer gravity points up in the pad frame (negative Y). Rolling the pad
## so its left edge goes down gives gravity a negative X part, so the raw
## `atan2(gravity.x, -gravity.y)` is the opposite of the gesture; the roll below
## negates X so a positive angle always means "left edge down". `invert` covers a
## player who prefers the opposite gesture, or a pad mounted the other way.

const DIRECTION_LEFT: StringName = &"left"
const DIRECTION_RIGHT: StringName = &"right"
const DIRECTIONS: Array[StringName] = [DIRECTION_LEFT, DIRECTION_RIGHT]

const KEY_LEFT_ACTION: StringName = &"left_action"
const KEY_RIGHT_ACTION: StringName = &"right_action"
const KEY_INVERT: StringName = &"invert"

## A deliberate lean is comfortable at about 20° on a pad held in front of the
## player; the gap to the release angle prevents chattering around the threshold.
const ENTER_DEGREES: float = 22.0
const RELEASE_DEGREES: float = 12.0

## About half a second at 60 Hz. Long enough to smooth a shaky grip, short enough
## that the assignment responds as soon as the player moves the pad.
const NEUTRAL_SAMPLES: int = 30

## A zero or near-zero gravity vector means the sensor is disabled or has not
## delivered its first sample yet; it must never be used as a neutral reading.
const GRAVITY_MIN_LENGTH: float = 0.5

## The neutral is learned from still samples only. A moving pad, or one held
## upside down or past a steep pitch, would otherwise bake a pose that is not the
## player's grip and bias both directions.
const CALIBRATION_GYRO_MAX: float = 0.35
const CALIBRATION_GRAVITY_STEP_MAX: float = 0.06
const CALIBRATION_UP_MIN: float = 0.45

## Time constant of the roll low-pass filter. The accelerometer is noisy on a
## Bluetooth DualSense; a few frames of smoothing stop the hysteresis chattering
## without making the deliberate lean feel late.
const ROLL_FILTER_SECONDS: float = 0.08


static func defaults() -> Dictionary:
	return {
		KEY_LEFT_ACTION: &"",
		KEY_RIGHT_ACTION: &"",
		KEY_INVERT: false,
	}


## Reads a stored tilt section from preferences. An unknown action, a wrong type
## or the same action on both sides is dropped instead of reaching the runtime, so
## a hand-edited file never leaves an action stuck or two directions fighting.
static func sanitise(stored: Variant) -> Dictionary:
	var config := defaults()
	if not stored is Dictionary:
		return config
	for key: StringName in [KEY_LEFT_ACTION, KEY_RIGHT_ACTION]:
		var raw: Variant = stored.get(String(key), &"")
		if not (raw is String or raw is StringName):
			continue
		var action := StringName(raw)
		if action.is_empty():
			continue
		if not InputMap.has_action(action):
			push_warning("Stored tilt action %s is not an InputMap action; it is ignored." % action)
			continue
		config[key] = action
	if stored.get(String(KEY_INVERT)) is bool:
		config[KEY_INVERT] = bool(stored[String(KEY_INVERT)])
	if not config[KEY_LEFT_ACTION].is_empty() \
			and config[KEY_LEFT_ACTION] == config[KEY_RIGHT_ACTION]:
		push_warning("Stored tilt assigns %s to both directions; the pair is cleared."
			% config[KEY_LEFT_ACTION])
		config[KEY_LEFT_ACTION] = &""
		config[KEY_RIGHT_ACTION] = &""
	return config


## Returns every reason the configuration cannot be applied; empty means valid.
static func errors(config: Dictionary) -> Array[String]:
	var found: Array[String] = []
	for direction: StringName in DIRECTIONS:
		var action: StringName = config.get(_direction_key(direction), &"")
		if action.is_empty():
			continue
		if not InputMap.has_action(action):
			found.append("Action %s is not an InputMap action." % action)
	if not String(config.get(KEY_LEFT_ACTION, &"")).is_empty() \
			and config.get(KEY_LEFT_ACTION) == config.get(KEY_RIGHT_ACTION):
		found.append("One action cannot answer both tilt directions.")
	if not (config.get(KEY_INVERT) is bool):
		found.append("Invert must be a boolean.")
	return found


## Builds the candidate configuration for one direction. `action` may be empty to
## clear the assignment. Returns {ok, errors, config}; the caller owns persistence.
static func assign(config: Variant, direction: StringName, action: StringName) -> Dictionary:
	var result := {
		"ok": false,
		"errors": [] as Array[String],
		"config": defaults(),
	}
	if not DIRECTIONS.has(direction):
		result.errors.append("Unknown tilt direction %s." % direction)
		return result
	var candidate := sanitise(config)
	candidate[_direction_key(direction)] = action
	var found := errors(candidate)
	result.errors = found
	result.ok = found.is_empty()
	result.config = candidate
	return result


static func with_invert(config: Variant, invert: bool) -> Dictionary:
	var candidate := sanitise(config)
	candidate[KEY_INVERT] = invert
	return candidate


static func has_assignment(config: Dictionary) -> bool:
	return not String(config.get(KEY_LEFT_ACTION, &"")).is_empty() \
		or not String(config.get(KEY_RIGHT_ACTION, &"")).is_empty()


static func action_for(config: Dictionary, direction: StringName) -> StringName:
	if direction.is_empty():
		return &""
	return StringName(config.get(_direction_key(direction), &""))


## Degrees of roll in the pad's frame, positive when its left edge goes down.
static func roll_degrees(gravity: Vector3) -> float:
	if gravity.length() < GRAVITY_MIN_LENGTH:
		return 0.0
	return rad_to_deg(atan2(-gravity.x, -gravity.y))


static func wrap_degrees(angle: float) -> float:
	var wrapped := fmod(angle + 180.0, 360.0)
	if wrapped < 0.0:
		wrapped += 360.0
	return wrapped - 180.0


static func _direction_key(direction: StringName) -> StringName:
	return KEY_LEFT_ACTION if direction == DIRECTION_LEFT else KEY_RIGHT_ACTION


## Per-pad session state: the learned neutral reference, the armed latch and the
## hysteresis. Kept apart from the runtime so it is testable without any pad.
class State:
	extends RefCounted

	var _samples: Array[Vector3] = []
	var _neutral_degrees: float = 0.0
	var _calibrated: bool = false
	var _armed: bool = false
	var _direction: StringName = &""
	var _last_sample := Vector3.ZERO
	var _filtered_roll := 0.0
	var _filter_ready := false

	func reset() -> void:
		_samples.clear()
		_neutral_degrees = 0.0
		_calibrated = false
		_armed = false
		_direction = &""
		_last_sample = Vector3.ZERO
		_filter_ready = false

	func is_calibrated() -> bool:
		return _calibrated

	func neutral_degrees() -> float:
		return _neutral_degrees

	func direction() -> StringName:
		return _direction

	func is_armed() -> bool:
		return _armed

	## Feeds one gravity reading while the neutral reference is being learned.
	## Only a still, roughly upright pad contributes: a moving pad or a pad left
	## face down would bake a pose that is not the player's grip. Returns true
	## once the reference exists.
	func add_sample(gravity: Vector3, gyro: Vector3 = Vector3.ZERO) -> bool:
		if _calibrated:
			return true
		if gravity.length() < GRAVITY_MIN_LENGTH:
			_samples.clear()
			_last_sample = Vector3.ZERO
			return false
		var normalized := gravity.normalized()
		if normalized.y > -CALIBRATION_UP_MIN:
			# The pad is upside down or pitched past a usable grip.
			_samples.clear()
			_last_sample = Vector3.ZERO
			return false
		if gyro.length() > CALIBRATION_GYRO_MAX:
			_samples.clear()
			_last_sample = normalized
			return false
		if _last_sample != Vector3.ZERO \
				and (normalized - _last_sample).length() > CALIBRATION_GRAVITY_STEP_MAX:
			_samples.clear()
			_last_sample = normalized
			return false
		_last_sample = normalized
		_samples.append(normalized)
		if _samples.size() < NEUTRAL_SAMPLES:
			return false
		var sum := Vector3.ZERO
		for sample: Vector3 in _samples:
			sum += sample
		_samples.clear()
		if sum.length() < GRAVITY_MIN_LENGTH:
			# Contradictory readings (the pad moved a lot): learn again.
			return false
		_neutral_degrees = GamepadTilt.roll_degrees(sum)
		_calibrated = true
		return true

	## After a pause, a focus loss or a capture the player may still hold the pad
	## tilted. The latch stays unarmed until the pad is back in the neutral zone,
	## so returning to the game never engages an action by itself.
	func suspend() -> void:
		_direction = &""
		_armed = false
		_filter_ready = false

	## Returns the direction that must be held for this frame ("" = none).
	## A positive delta enables the roll low-pass filter; tests pass none so a
	## scripted frame stays exact.
	func update(roll_degrees: float, delta: float = 0.0) -> StringName:
		if not _calibrated:
			return &""
		var roll := roll_degrees
		if delta > 0.0:
			if not _filter_ready:
				_filtered_roll = roll_degrees
				_filter_ready = true
			else:
				var alpha := 1.0 - exp(-delta / ROLL_FILTER_SECONDS)
				_filtered_roll += GamepadTilt.wrap_degrees(roll_degrees - _filtered_roll) * alpha
			roll = _filtered_roll
		var angle := GamepadTilt.wrap_degrees(roll - _neutral_degrees)
		if not _armed:
			if absf(angle) > RELEASE_DEGREES:
				_direction = &""
				return &""
			_armed = true
		var next := &""
		if angle >= ENTER_DEGREES:
			next = GamepadTilt.DIRECTION_LEFT
		elif angle <= -ENTER_DEGREES:
			next = GamepadTilt.DIRECTION_RIGHT
		elif _direction == GamepadTilt.DIRECTION_LEFT and angle > RELEASE_DEGREES:
			next = GamepadTilt.DIRECTION_LEFT
		elif _direction == GamepadTilt.DIRECTION_RIGHT and angle < -RELEASE_DEGREES:
			next = GamepadTilt.DIRECTION_RIGHT
		_direction = next
		return next
