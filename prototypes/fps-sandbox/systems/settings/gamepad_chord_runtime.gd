class_name GamepadChordRuntime
extends RefCounted

## Runtime bridge between the pure GamepadChords resolver and the InputMap.
##
## WHY: GamepadChords owns one state per physical pad, while an InputMap action
## has a single global state. This adapter keeps each pad's progress, coalesces
## the pads that hold the same completed chord so a second pad never injects a
## duplicate action transition, and releases everything it synthesized when the
## player loses focus, a pad disconnects or the configuration is rewritten.
##
## `feed()` handles press/release tracking for every gesture kind; `advance(delta)`
## drives the time-based long and double presses. The caller owns the clock, so
## the same code path runs identically in game and in headless tests.
##
## A synthesized action press uses a private device id. Godot keeps InputMap
## action state per device, so releasing a chord never releases a key or pad
## source the player still physically holds (verified with device 63 and
## keyboard Space).

## Device id private to the synthetic presses, away from keyboard and pads.
const SYNTHETIC_DEVICE: int = 63
const PRESS_STRENGTH: float = 1.0
const UI_ACTION_PREFIX: String = "ui_"
const REASON_TRIGGER_OVERLAP: StringName = &"trigger_overlap"

var _engine := GamepadChords.new()
var _capture_active := false
## action -> {pad: true}, present while that pad holds the completed chord.
var _holders: Dictionary = {}
## Primitive keys used by the current configuration.
var _configured_primitives: Dictionary = {}
## pad -> primitive key -> primitive observed as pressed and not yet released.
## A modal can consume the matching release before _unhandled_input sees it, so
## this set is reconciled against the raw device state every frame.
var _raw_held: Dictionary = {}


# --- Configuration -----------------------------------------------------------

## Replaces every chord and forgets all progress: a rewrite during play must not
## leave a synthetic press whose trigger no longer exists.
func configure(combos: Dictionary) -> Array[String]:
	var errors := _engine.configure(combos)
	_rebuild_primitive_index()
	reset()
	return errors


## Builds and validates the complete configuration where `action` maps to
## `config` (a bare combo Array or a gesture Dictionary). Returns
## {ok, errors, conflicts, chords, saved}; `chords` is the normalized candidate
## only when the structure itself is valid. Nothing is applied here: the caller
## owns persistence and can roll back.
##
## Only the final trigger is checked against simple bindings, because holding a
## modifier is not what activates an unrelated action. A long or double source
## is expected to share its button with a plain short-press binding, so a
## time-based gesture reports no conflict. UI focus actions are skipped: they
## are consumed by menus, not by gameplay.
static func validate(action: StringName, chords: Dictionary, config: Variant,
		allow_trigger_overlap := false) -> Dictionary:
	var result := empty_edit()
	if String(action).is_empty():
		result.errors.append("Action names must not be empty.")
		return result
	if not InputMap.has_action(action):
		result.errors.append("Action %s is not an InputMap action." % action)
		return result
	var candidate := chords.duplicate(true)
	candidate[String(action)] = config
	var engine := GamepadChords.new()
	result.errors = engine.configure(candidate)
	if not result.errors.is_empty():
		return result
	result.chords = engine.to_data()
	# combo_of() is empty for a time-based gesture, which is exactly the "no
	# conflict" policy documented above.
	result.conflicts = trigger_conflicts(action, engine.combo_of(action))
	result.ok = bool(result.conflicts.is_empty()) or allow_trigger_overlap
	return result


## Empty result shared by the validation and persistence layer.
static func empty_edit() -> Dictionary:
	var errors: Array[String] = []
	var conflicts: Array[Dictionary] = []
	return {
		"ok": false,
		"errors": errors,
		"conflicts": conflicts,
		"chords": {},
		"saved": false,
	}


## InputMap actions whose simple gamepad binding is the chord's final trigger.
## Entries are {action, primitive, reason}; the primitive is informational.
static func trigger_conflicts(action: StringName, sequence: Array) -> Array[Dictionary]:
	var conflicts: Array[Dictionary] = []
	if sequence.is_empty():
		return conflicts
	var trigger := GamepadChords.normalise_primitive(sequence[sequence.size() - 1])
	if trigger.is_empty():
		return conflicts
	for other: StringName in InputMap.get_actions():
		if other == action or String(other).begins_with(UI_ACTION_PREFIX):
			continue
		if _has_simple_binding(other, trigger):
			conflicts.append({
				"action": other,
				"primitive": trigger.duplicate(true),
				"reason": REASON_TRIGGER_OVERLAP,
			})
	return conflicts


## Drops unknown actions, malformed sequences and duplicate gestures from a
## stored dictionary. A hand-edited or outdated file keeps every entry it can
## validate instead of silently losing the whole configuration. Both the legacy
## Array (combo) and the gesture dictionary form are accepted.
static func sanitise(stored: Variant) -> Dictionary:
	var engine := GamepadChords.new()
	if not stored is Dictionary:
		return {}
	for raw_action: Variant in stored:
		if not (raw_action is String or raw_action is StringName):
			continue
		var action := StringName(raw_action)
		if not InputMap.has_action(action):
			push_warning("Stored chord for unknown action %s is ignored." % action)
			continue
		var error := engine.set_gesture(action, stored[raw_action])
		if not error.is_empty():
			push_warning("Stored chord for %s is ignored: %s" % [action, error])
	return engine.to_data()


# --- Runtime -----------------------------------------------------------------

func is_capture_active() -> bool:
	return _capture_active


## Capture reads the same raw presses as play. The explicit flag both stops the
## resolver from acting on the captured sequence and releases a chord that was
## held when the capture started.
func set_capture_active(active: bool) -> void:
	if active == _capture_active:
		return
	_capture_active = active
	reset()


## Consumes one raw event and returns the transitions that changed the global
## action state: completed presses and final releases, deduplicated across pads.
## Started/progressed/cancelled phases of a gesture that never completed do not
## change an InputMap action and are not reported.
func feed(event: InputEvent) -> Array[Dictionary]:
	var effective: Array[Dictionary] = []
	if _capture_active:
		return effective
	_track_physical_event(event)
	return _apply(_engine.feed(event))


## Advances the time-based gestures (long, double) by an explicit delta and
## injects what they produce under the same holder rules as feed(). The caller
## owns the clock: a paused or headless run never fires a gesture by itself.
func advance(delta: float) -> Array[Dictionary]:
	var effective: Array[Dictionary] = []
	if _capture_active:
		return effective
	return _apply(_engine.advance(delta))


func _apply(transitions: Array[Dictionary]) -> Array[Dictionary]:
	var effective: Array[Dictionary] = []
	for transition: Dictionary in transitions:
		match transition.phase:
			GamepadChords.PHASE_PRESSED:
				if _add_holder(transition.action, int(transition.device)):
					_inject(transition.action, true)
					effective.append(transition)
			GamepadChords.PHASE_RELEASED, GamepadChords.PHASE_CANCELLED:
				if _drop_holder(transition.action, int(transition.device)):
					_inject(transition.action, false)
					effective.append(transition)
	return effective


## Reconciles the observed raw presses with the live device state. A modal that
## consumes an event calls set_input_as_handled() before _unhandled_input runs,
## so the runtime would otherwise keep a completed chord (or a pending modifier)
## forever. Releases are synthesized from the raw device state; presses never
## are, so a modal can never enable gameplay through this path.
func poll_physical_state() -> void:
	if _capture_active or _raw_held.is_empty():
		return
	for pad: int in _raw_held.keys():
		var held: Dictionary = _raw_held[pad]
		for key: String in held.keys():
			var primitive: Dictionary = held[key]
			if _is_physically_held(pad, primitive):
				continue
			held.erase(key)
			if held.is_empty():
				_raw_held.erase(pad)
			_feed_physical_release(pad, primitive)


## Forgets one pad (-1 = every pad) and releases the synthetic presses whose
## last holder was forgotten. Safe to call when nothing is held.
func reset(device: int = -1) -> void:
	for action: StringName in _holders.keys():
		var pads: Dictionary = _holders[action]
		if device == -1:
			pads.clear()
		else:
			pads.erase(device)
		if pads.is_empty():
			_holders.erase(action)
			_inject(action, false)
	if device == -1:
		_raw_held.clear()
	else:
		_raw_held.erase(device)
	_engine.reset(device)


func _add_holder(action: StringName, device: int) -> bool:
	var pads: Dictionary = _holders.get(action, {})
	if pads.has(device):
		return false
	pads[device] = true
	_holders[action] = pads
	return pads.size() == 1


func _drop_holder(action: StringName, device: int) -> bool:
	var pads: Dictionary = _holders.get(action, {})
	if not pads.has(device):
		return false
	pads.erase(device)
	if not pads.is_empty():
		return false
	_holders.erase(action)
	return true


func _inject(action: StringName, pressed: bool) -> void:
	if not InputMap.has_action(action):
		return
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.strength = PRESS_STRENGTH
	event.device = SYNTHETIC_DEVICE
	Input.parse_input_event(event)
	# Polling and _input must see the chord in the same frame; the event is
	# buffered until this flush (verified against Godot 4.7.2).
	Input.flush_buffered_events()


# --- Physical release recovery -----------------------------------------------

func _rebuild_primitive_index() -> void:
	_configured_primitives.clear()
	for action: StringName in _engine.configured_actions():
		for primitive: Dictionary in _engine.primitives_of(action):
			var normalised := GamepadChords.normalise_primitive(primitive)
			if not normalised.is_empty():
				_configured_primitives[_primitive_key(normalised)] = true


## Tracks the raw presses that can affect a configured chord. Only those need a
## release reconciliation; an unconfigured gameplay button never drives one.
func _track_physical_event(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		if int(event.device) < 0:
			return
		var primitive := GamepadChords.normalise_primitive(
			{"pad_button": int(event.button_index)})
		if primitive.is_empty():
			return
		if event.pressed:
			_remember_primitive(int(event.device), primitive)
		else:
			_forget_primitive(int(event.device), _primitive_key(primitive))
		return
	if event is InputEventJoypadMotion:
		if int(event.device) < 0:
			return
		var axis := int(event.axis)
		if axis < 0 or axis >= JOY_AXIS_MAX:
			return
		var value := float(event.axis_value)
		if not is_finite(value):
			return
		var pad := int(event.device)
		_forget_primitive(pad, _axis_key(axis, 1))
		_forget_primitive(pad, _axis_key(axis, -1))
		if absf(value) < GamepadChords.AXIS_PRESS_THRESHOLD:
			return
		_remember_primitive(pad, {
			"pad_axis": axis,
			"pad_value": 1.0 if value > 0.0 else -1.0,
		})


func _remember_primitive(pad: int, primitive: Dictionary) -> void:
	var key := _primitive_key(primitive)
	if not _configured_primitives.has(key):
		return
	var held: Dictionary = _raw_held.get(pad, {})
	held[key] = primitive
	_raw_held[pad] = held


func _forget_primitive(pad: int, key: String) -> void:
	if not _raw_held.has(pad):
		return
	var held: Dictionary = _raw_held[pad]
	held.erase(key)
	if held.is_empty():
		_raw_held.erase(pad)


func _feed_physical_release(pad: int, primitive: Dictionary) -> void:
	var event: InputEvent
	if primitive.has("pad_button"):
		var button := InputEventJoypadButton.new()
		button.button_index = int(primitive.pad_button)
		button.device = pad
		event = button
	else:
		var motion := InputEventJoypadMotion.new()
		motion.axis = int(primitive.pad_axis)
		motion.axis_value = 0.0
		motion.device = pad
		event = motion
	# The synthetic event carries the release only; the resolver still decides
	# whether it ends a completed chord or cancels a pending sequence.
	feed(event)


func _is_physically_held(pad: int, primitive: Dictionary) -> bool:
	if primitive.has("pad_button"):
		return Input.is_joy_button_pressed(pad, int(primitive.pad_button))
	var axis := int(primitive.pad_axis)
	var sign := int(signf(float(primitive.pad_value)))
	var value := Input.get_joy_axis(pad, axis)
	return int(signf(value)) == sign and absf(value) >= GamepadChords.AXIS_PRESS_THRESHOLD


static func _primitive_key(primitive: Dictionary) -> String:
	if primitive.has("pad_button"):
		return "button:%d" % int(primitive.pad_button)
	return _axis_key(int(primitive.pad_axis), int(signf(float(primitive.pad_value))))


static func _axis_key(axis: int, sign: int) -> String:
	return "axis:%d:%d" % [axis, sign]


static func _has_simple_binding(action: StringName, primitive: Dictionary) -> bool:
	for event in InputMap.action_get_events(action):
		var binding := _gamepad_primitive(event)
		if not binding.is_empty() and GamepadChords.primitive_equal(binding, primitive):
			return true
	return false


static func _gamepad_primitive(event: InputEvent) -> Dictionary:
	if event is InputEventJoypadButton:
		return GamepadChords.normalise_primitive({"pad_button": int(event.button_index)})
	if event is InputEventJoypadMotion and not is_zero_approx(event.axis_value):
		return GamepadChords.normalise_primitive({
			"pad_axis": int(event.axis),
			"pad_value": float(event.axis_value),
		})
	return {}
