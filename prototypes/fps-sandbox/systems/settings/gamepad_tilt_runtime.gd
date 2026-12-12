class_name GamepadTiltRuntime
extends RefCounted

## Runtime bridge between GamepadTilt and the joypad motion sensors.
##
## WHY: an InputMap action has one global state, while a tilt assignment is a
## sensor condition polled every frame. This adapter owns the sensor handshake
## (enable only while an assignment exists and a sensor pad is connected, disable
## on suspend), the per-pad session state, and the synthetic action transitions.
##
## A synthesized press uses a private device id. Verified on Godot 4.7.2: the
## InputMap keeps the pressed state per source device, so releasing a tilt press
## never releases the same action held by a real pad button or a key, and a real
## release never releases an action that the tilt still holds.

const SYNTHETIC_DEVICE: int = 64
const PRESS_STRENGTH: float = 1.0
## A Bluetooth sensor can miss a sample or two without meaning the pad is gone;
## releasing on the first empty frame would make a held tilt flicker.
const DROPOUT_GRACE_SECONDS: float = 0.15

var _source: GamepadTiltSource
var _config: Dictionary = GamepadTilt.defaults()
var _roll_state := GamepadTilt.State.new(GamepadTilt.AXIS_ROLL)
var _pitch_state := GamepadTilt.State.new(GamepadTilt.AXIS_PITCH)
## Pads whose motion sensors this runtime enabled; nothing else may disable them.
var _enabled_pads: Dictionary = {}
var _target_pad: int = -1
## One held action per physical axis: a diagonal lean can hold two actions.
var _held_actions: Dictionary[StringName, StringName] = {}
var _suspended := false
var _capture_active := false
var _invalid_seconds := 0.0


func _init(source: GamepadTiltSource = null) -> void:
	_source = source if source != null else GamepadTiltSource.new()


# --- Configuration -----------------------------------------------------------

## Replaces the assignment and releases everything the previous one held: a
## reachable action must not stay pressed because its tilt was removed.
##
## The learned neutral reference survives an edit made from the settings page: the
## player is already holding the pad, and re-learning it while the pad is tilted
## would make that temporary pose the new neutral. The latch stays unarmed until
## the pad passes through the neutral zone again.
func configure(config: Variant) -> void:
	_release_held()
	_config = GamepadTilt.sanitise(config)
	if not has_assignment():
		reset()
		return
	_roll_state.suspend()
	_pitch_state.suspend()


func config() -> Dictionary:
	return _config.duplicate(true)


func has_assignment() -> bool:
	return GamepadTilt.has_assignment(_config)


# --- Suspension --------------------------------------------------------------

## Pause, focus loss and app shutdown must not leave a lean held. Resuming relearns
## the neutral reference, and the state stays unarmed until the pad is neutral, so
## a pad still tilted during the pause cannot re-engage the action on its own.
func set_suspended(suspended: bool) -> void:
	if suspended == _suspended:
		return
	_suspended = suspended
	_release_held()
	_invalid_seconds = 0.0
	# The learned neutral reference survives a pause: on resume the latch only
	# re-arms once the pad is back inside the neutral zone, so a pad still held
	# tilted during the pause cannot re-engage an action by itself.
	_roll_state.suspend()
	_pitch_state.suspend()
	if suspended:
		_disable_all()


## The chord editor and the settings capture own the pad while a capture runs;
## tilt transitions stay silent and no held action survives into the capture.
func set_capture_active(active: bool) -> void:
	if active == _capture_active:
		return
	_capture_active = active
	_invalid_seconds = 0.0
	if active:
		_release_held()
		_roll_state.suspend()
		_pitch_state.suspend()


func reset() -> void:
	_release_held()
	_disable_all()
	_roll_state.reset()
	_pitch_state.reset()
	_target_pad = -1
	_invalid_seconds = 0.0


## Forgets the neutral reference without touching the sensors. The next samples
## relearn the player's grip; used when a pad reconnects or is re-enabled.
func recenter() -> void:
	_release_held()
	_roll_state.reset()
	_pitch_state.reset()
	_invalid_seconds = 0.0


func device_disconnected(device: int) -> void:
	if device != _target_pad and not _enabled_pads.has(device):
		return
	_release_held()
	if _enabled_pads.has(device):
		_source.set_enabled(device, false)
		_enabled_pads.erase(device)
	_roll_state.reset()
	_pitch_state.reset()
	_target_pad = -1
	_invalid_seconds = 0.0


# --- Polling -----------------------------------------------------------------

## Reads the sensor pad once per frame and returns the action transitions it
## injected: [{action, direction, pressed}]. The caller ignores the result in
## normal play; the tests assert on it.
func poll(delta: float = 0.0) -> Array[Dictionary]:
	var transitions: Array[Dictionary] = []
	if _suspended or _capture_active or not has_assignment():
		return transitions
	var pad := _find_sensor_pad()
	if pad != _target_pad:
		# A different pad (or none) is the sensor source now; the old neutral and
		# any held transition belong to a pad that is no longer driving the tilt.
		_release_held()
		_disable_others(pad)
		_roll_state.reset()
		_pitch_state.reset()
		_target_pad = pad
	if pad < 0:
		return transitions
	_enable(pad)
	var gravity := _source.gravity(pad)
	if gravity.length() < GamepadTilt.GRAVITY_MIN_LENGTH:
		# The sensor has not delivered a first sample yet; never read it as level.
		# A short Bluetooth dropout keeps the held action, a long one releases it.
		_invalid_seconds += delta if delta > 0.0 else 1.0 / 60.0
		if _invalid_seconds >= DROPOUT_GRACE_SECONDS:
			_release_held()
		return transitions
	_invalid_seconds = 0.0
	var gyro := _source.gyroscope(pad)
	if not _roll_state.is_calibrated() or not _pitch_state.is_calibrated():
		# Both axes learn from the same still samples; the gates are physical.
		_roll_state.add_sample(gravity, gyro)
		_pitch_state.add_sample(gravity, gyro)
		return transitions
	var roll := GamepadTilt.roll_degrees(gravity)
	if bool(_config.get(GamepadTilt.KEY_INVERT, false)):
		roll = -roll
	var pitch := GamepadTilt.pitch_degrees(gravity)
	_sync_axis(GamepadTilt.AXIS_ROLL, _roll_state.update(roll, delta), transitions)
	_sync_axis(GamepadTilt.AXIS_PITCH, _pitch_state.update(pitch, delta), transitions)
	return transitions


## Applies one axis' direction to its assigned action, releasing the previous one
## first so two actions never overlap when the player switches sides.
func _sync_axis(axis: StringName, direction: StringName,
		transitions: Array[Dictionary]) -> void:
	var action := GamepadTilt.action_for(_config, direction)
	var held: StringName = _held_actions.get(axis, &"")
	if action == held:
		return
	if not held.is_empty():
		_inject(held, false)
		transitions.append({
			"action": held,
			"direction": &"",
			"pressed": false,
		})
	if action.is_empty():
		_held_actions.erase(axis)
		return
	_held_actions[axis] = action
	_inject(action, true)
	transitions.append({
		"action": action,
		"direction": direction,
		"pressed": true,
	})


func target_pad() -> int:
	return _target_pad


func is_sensor_enabled(device: int) -> bool:
	return _enabled_pads.has(device)


func status() -> Dictionary:
	return {
		"pad": _target_pad,
		"enabled": _target_pad >= 0 and _enabled_pads.has(_target_pad),
		"calibrated": _roll_state.is_calibrated() and _pitch_state.is_calibrated(),
		"armed": _roll_state.is_armed() and _pitch_state.is_armed(),
		"held": _held_actions.duplicate(),
		"roll": _roll_state.direction(),
		"pitch": _pitch_state.direction(),
		"suspended": _suspended,
		"capture": _capture_active,
	}


# --- Sensors -----------------------------------------------------------------

func _find_sensor_pad() -> int:
	var pads := _source.pads()
	pads.sort()
	for device: int in pads:
		if _source.has_sensors(device):
			return device
	return -1


func _enable(pad: int) -> void:
	if _enabled_pads.has(pad):
		return
	_source.set_enabled(pad, true)
	_enabled_pads[pad] = true


func _disable_others(pad: int) -> void:
	for device: int in _enabled_pads.keys():
		if device == pad:
			continue
		_source.set_enabled(device, false)
		_enabled_pads.erase(device)


func _disable_all() -> void:
	for device: int in _enabled_pads.keys():
		_source.set_enabled(device, false)
	_enabled_pads.clear()


# --- Injection ---------------------------------------------------------------

func _release_held() -> void:
	for axis: StringName in [GamepadTilt.AXIS_ROLL, GamepadTilt.AXIS_PITCH]:
		var action: StringName = _held_actions.get(axis, &"")
		if action.is_empty():
			continue
		_inject(action, false)
		_held_actions.erase(axis)


func _inject(action: StringName, pressed: bool) -> void:
	if not InputMap.has_action(action):
		return
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.strength = PRESS_STRENGTH
	event.device = SYNTHETIC_DEVICE
	Input.parse_input_event(event)
	# Polling and _input must see the transition in the same frame.
	Input.flush_buffered_events()
