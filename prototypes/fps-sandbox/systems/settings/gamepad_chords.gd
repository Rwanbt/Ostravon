class_name GamepadChords
extends RefCounted

## Pure resolver for configurable gamepad chords.
##
## A chord is an ordered array of raw gamepad primitives: zero or more held
## modifiers followed by exactly one final trigger. Every primitive is observed
## on one physical pad, so a modifier held on pad 0 can never complete a chord
## with a trigger pressed on pad 1.
##
## The resolver consumes raw InputEvents, keeps one state per (pad, action) and
## returns explicit transitions. It never reads InputMap, never writes global
## Input state and owns no node, timer or autoload: the caller decides how to
## inject `pressed` and `released`.
##
## Config format (JSON-safe, same primitive keys as InputBindings.to_data):
##   {
##     "dodge_roll": [{"pad_button": 4}, {"pad_button": 0}],
##     "inspect": [{"pad_axis": 4, "pad_value": 1.0}, {"pad_button": 11}],
##   }
## The last primitive is the trigger; `pad_value` is normalised to -1.0/1.0.

## Same threshold as InputBindings capture: a trigger below it is not held.
const AXIS_PRESS_THRESHOLD: float = 0.6

const PHASE_STARTED: StringName = &"started"
const PHASE_PROGRESSED: StringName = &"progressed"
const PHASE_PRESSED: StringName = &"pressed"
const PHASE_RELEASED: StringName = &"released"
const PHASE_CANCELLED: StringName = &"cancelled"

const _KIND_BUTTON: StringName = &"button"
const _KIND_AXIS: StringName = &"axis"

## action -> Array of normalised primitives, insertion order preserved.
var _combos: Dictionary = {}
## pad -> action -> matched step (0 = idle, size = pressed).
var _states: Dictionary = {}
## pad -> primitive key -> current sign (0 released, +/-1 held axis or button).
var _held: Dictionary = {}


# --- Configuration -----------------------------------------------------------

## Replaces every chord at once. The call is atomic: any error keeps the
## previous configuration and returns the complete error list.
func configure(combos: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var next: Dictionary = {}
	for raw_action: Variant in combos:
		if not (raw_action is String or raw_action is StringName):
			errors.append("Action names must be String or StringName.")
			continue
		var action := StringName(raw_action)
		if String(action).is_empty():
			errors.append("Action names must not be empty.")
			continue
		if next.has(action):
			errors.append("Action %s is defined more than once." % action)
			continue
		var primitives := _validated_sequence(combos[raw_action], action, errors)
		if primitives.is_empty():
			continue
		var duplicate := find_action(primitives, action, next)
		if duplicate != &"":
			errors.append("Action %s duplicates the sequence of %s." % [action, duplicate])
			continue
		next[action] = primitives
	if not errors.is_empty():
		return errors
	_combos = next
	_states.clear()
	_held.clear()
	return errors


## Adds or replaces one chord. Returns "" on success or a validation error.
func set_combo(action: StringName, primitives: Array) -> String:
	if String(action).is_empty():
		return "Action names must not be empty."
	var errors: Array[String] = []
	var sequence := _validated_sequence(primitives, action, errors)
	if not errors.is_empty():
		return errors[0]
	var duplicate := find_action(sequence, action)
	if duplicate != &"":
		return "Action %s duplicates the sequence of %s." % [action, duplicate]
	_combos[action] = sequence
	_clear_action_state(action)
	return ""


func erase_combo(action: StringName) -> void:
	_combos.erase(action)
	_clear_action_state(action)


## Action whose sequence equals this one, ignoring `ignored`. "" when free.
## `source` is an optional alternative configuration (used by configure).
func find_action(primitives: Array, ignored: StringName = &"", source: Variant = null) -> StringName:
	var pool: Dictionary = _combos
	if source is Dictionary:
		pool = source
	for action: StringName in pool:
		if action == ignored:
			continue
		if sequence_equal(pool[action], primitives):
			return action
	return &""


func configured_actions() -> Array[StringName]:
	var actions: Array[StringName] = []
	for action: StringName in _combos:
		actions.append(action)
	return actions


func combo_of(action: StringName) -> Array:
	if not _combos.has(action):
		return []
	return (_combos[action] as Array).duplicate(true)


## JSON-safe copy, keyed by String so it survives JSON.stringify.
func to_data() -> Dictionary:
	var data := {}
	for action: StringName in _combos:
		var sequence: Array = []
		for primitive: Dictionary in _combos[action]:
			sequence.append(primitive.duplicate(true))
		data[String(action)] = sequence
	return data


# --- Runtime -----------------------------------------------------------------

## Consumes one raw gamepad event and returns every transition it caused.
## Unsupported events and events that do not change the raw state return [].
## Transitions are dictionaries: {action, device, phase, step}.
func feed(event: InputEvent) -> Array[Dictionary]:
	var transitions: Array[Dictionary] = []
	var update := _event_update(event)
	if update.is_empty():
		return transitions
	var pad := int(event.device)
	var held: Dictionary = _held.get(pad, {})
	var key := _held_key(update)
	var previous := int(held.get(key, 0))
	var current := int(update.sign)
	if previous == current:
		return transitions
	held[key] = current
	_held[pad] = held

	for action: StringName in _combos:
		var step := _step_of(pad, action)
		if step <= 0:
			continue
		var sequence: Array = _combos[action]
		if not _releases_match(update, sequence, step):
			continue
		if step == sequence.size():
			transitions.append(_transition(action, pad, PHASE_RELEASED, step))
		else:
			transitions.append(_transition(action, pad, PHASE_CANCELLED, step))
		_set_step(pad, action, 0)

	if current == 0:
		return transitions
	for action: StringName in _combos:
		var sequence: Array = _combos[action]
		var step := _step_of(pad, action)
		if step >= sequence.size():
			continue
		if not _primitive_matches(sequence[step], update):
			continue
		step += 1
		_set_step(pad, action, step)
		if step == sequence.size():
			transitions.append(_transition(action, pad, PHASE_PRESSED, step))
		elif step == 1:
			transitions.append(_transition(action, pad, PHASE_STARTED, step))
		else:
			transitions.append(_transition(action, pad, PHASE_PROGRESSED, step))
	return transitions


## Forgets progress for one pad (or all pads when device is -1) and clears its
## raw held state. In-progress chords are cancelled, pressed chords are
## released, so a caller can forward the result and stay neutral on focus loss.
func reset(device: int = -1) -> Array[Dictionary]:
	var transitions: Array[Dictionary] = []
	for pad: int in _states.keys():
		if device != -1 and pad != device:
			continue
		var by_action: Dictionary = _states[pad]
		for action: StringName in by_action.keys():
			var step := int(by_action[action])
			if step <= 0:
				continue
			var size := (_combos.get(action, []) as Array).size()
			if size > 0 and step == size:
				transitions.append(_transition(action, pad, PHASE_RELEASED, step))
			else:
				transitions.append(_transition(action, pad, PHASE_CANCELLED, step))
		_states.erase(pad)
		_held.erase(pad)
	if device == -1:
		_states.clear()
		_held.clear()
	else:
		# A pad may hold primitives without any chord having started.
		_held.erase(device)
	return transitions


func is_pressed(action: StringName, device: int) -> bool:
	var sequence: Array = _combos.get(action, [])
	return not sequence.is_empty() and _step_of(device, action) == sequence.size()


func is_pending(action: StringName, device: int) -> bool:
	var sequence: Array = _combos.get(action, [])
	var step := _step_of(device, action)
	return step > 0 and step < sequence.size()


## Matched primitive count: 0 idle, size pressed.
func progress(action: StringName, device: int) -> int:
	return _step_of(device, action)


func pressed_actions(device: int) -> Array[StringName]:
	var actions: Array[StringName] = []
	for action: StringName in _combos:
		if is_pressed(action, device):
			actions.append(action)
	return actions


func pending_actions(device: int) -> Array[StringName]:
	var actions: Array[StringName] = []
	for action: StringName in _combos:
		if is_pending(action, device):
			actions.append(action)
	return actions


# --- Data helpers ------------------------------------------------------------

## Canonical primitive for one captured event. Releases and stick drift return
## {}: only a pressed button or a trigger above the threshold can be captured.
static func primitive_from_event(event: InputEvent) -> Dictionary:
	if event is InputEventJoypadButton:
		if not event.pressed:
			return {}
		return normalise_primitive({"pad_button": int(event.button_index)})
	if event is InputEventJoypadMotion:
		if absf(event.axis_value) < AXIS_PRESS_THRESHOLD:
			return {}
		return normalise_primitive({
			"pad_axis": int(event.axis),
			"pad_value": float(event.axis_value),
		})
	return {}


## Validates and normalises one primitive. Returns {} for anything that is not
## exactly one in-range pad button or one in-range non-zero pad axis.
static func normalise_primitive(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var has_button: bool = value.has("pad_button")
	var has_axis: bool = value.has("pad_axis")
	if has_button == has_axis:
		return {}
	if has_button:
		var button: Variant = value["pad_button"]
		if not _is_number(button) or not is_finite(float(button)):
			return {}
		var button_index := int(button)
		if float(button_index) != float(button) or button_index < 0 or button_index >= JOY_BUTTON_MAX:
			return {}
		return {"pad_button": button_index}
	var axis: Variant = value["pad_axis"]
	if not _is_number(axis) or not is_finite(float(axis)):
		return {}
	var axis_index := int(axis)
	if float(axis_index) != float(axis) or axis_index < 0 or axis_index >= JOY_AXIS_MAX:
		return {}
	if not value.has("pad_value") or not _is_number(value["pad_value"]):
		return {}
	var number := float(value["pad_value"])
	if not is_finite(number) or is_zero_approx(number):
		return {}
	return {"pad_axis": axis_index, "pad_value": signf(number)}


static func primitive_equal(first: Variant, second: Variant) -> bool:
	var a := normalise_primitive(first)
	var b := normalise_primitive(second)
	if a.is_empty() or b.is_empty():
		return false
	if a.has("pad_button"):
		return b.has("pad_button") and int(a.pad_button) == int(b.pad_button)
	return b.has("pad_axis") and int(a.pad_axis) == int(b.pad_axis) \
		and is_equal_approx(float(a.pad_value), float(b.pad_value))


static func sequence_equal(first: Variant, second: Variant) -> bool:
	if not (first is Array) or not (second is Array):
		return false
	var a: Array = first
	var b: Array = second
	if a.size() != b.size():
		return false
	for index in a.size():
		if not primitive_equal(a[index], b[index]):
			return false
	return true


static func format_primitive(value: Variant) -> String:
	var primitive := normalise_primitive(value)
	if primitive.is_empty():
		return "<invalid>"
	if primitive.has("pad_button"):
		return "pad_button:%d" % int(primitive.pad_button)
	return "pad_axis:%d%s" % [
		int(primitive.pad_axis), "+" if float(primitive.pad_value) > 0.0 else "-"]


# --- Validation --------------------------------------------------------------

func _validated_sequence(value: Variant, action: StringName, errors: Array[String]) -> Array:
	var empty: Array = []
	if not value is Array:
		errors.append("Action %s must map to an Array of primitives." % action)
		return empty
	var source: Array = value
	if source.is_empty():
		errors.append("Action %s has an empty sequence." % action)
		return empty
	var before := errors.size()
	var sequence: Array = []
	for index in source.size():
		var primitive := normalise_primitive(source[index])
		if primitive.is_empty():
			errors.append("Action %s primitive %d is not a valid pad button or signed pad axis."
				% [action, index])
			continue
		var repeated := false
		for existing: Dictionary in sequence:
			if _same_binding(existing, primitive):
				errors.append("Action %s repeats %s in its sequence."
					% [action, format_primitive(primitive)])
				repeated = true
				break
		if not repeated:
			sequence.append(primitive)
	return sequence if errors.size() == before else empty


static func _same_binding(first: Dictionary, second: Dictionary) -> bool:
	if first.has("pad_button") and second.has("pad_button"):
		return int(first.pad_button) == int(second.pad_button)
	if first.has("pad_axis") and second.has("pad_axis"):
		return int(first.pad_axis) == int(second.pad_axis)
	return false


# --- Event matching ----------------------------------------------------------

## One raw event reduced to its binding kind, index and resulting sign.
## Buttons use sign 1/0; axes use the sign above the threshold, else 0.
static func _event_update(event: InputEvent) -> Dictionary:
	if event is InputEventJoypadButton:
		if event.button_index < 0 or event.button_index >= JOY_BUTTON_MAX:
			return {}
		return {
			"kind": _KIND_BUTTON,
			"id": int(event.button_index),
			"sign": 1 if event.pressed else 0,
		}
	if event is InputEventJoypadMotion:
		if event.axis < 0 or event.axis >= JOY_AXIS_MAX:
			return {}
		var value := float(event.axis_value)
		if not is_finite(value):
			return {}
		var sign := 0
		if absf(value) >= AXIS_PRESS_THRESHOLD:
			sign = 1 if value > 0.0 else -1
		return {"kind": _KIND_AXIS, "id": int(event.axis), "sign": sign}
	return {}


static func _held_key(update: Dictionary) -> String:
	return "%s:%d" % [String(update.kind), int(update.id)]


## True when the update stops holding this primitive: a button release, or an
## axis whose new sign differs from the configured one.
static func _binding_released(update: Dictionary, primitive: Dictionary) -> bool:
	if primitive.has("pad_button"):
		return update.kind == _KIND_BUTTON and int(primitive.pad_button) == int(update.id) \
			and int(update.sign) == 0
	if primitive.has("pad_axis"):
		return update.kind == _KIND_AXIS and int(primitive.pad_axis) == int(update.id) \
			and int(update.sign) != int(signf(float(primitive.pad_value)))
	return false


## A completed chord only ends when its final trigger is released; modifiers
## released after completion leave the pressed state intact.
static func _releases_match(update: Dictionary, sequence: Array, step: int) -> bool:
	if step == sequence.size():
		return _binding_released(update, sequence[step - 1])
	for index in step:
		if _binding_released(update, sequence[index]):
			return true
	return false


static func _primitive_matches(primitive: Dictionary, update: Dictionary) -> bool:
	if int(update.sign) == 0:
		return false
	if primitive.has("pad_button"):
		return update.kind == _KIND_BUTTON and int(primitive.pad_button) == int(update.id)
	if primitive.has("pad_axis"):
		return update.kind == _KIND_AXIS and int(primitive.pad_axis) == int(update.id) \
			and int(signf(float(primitive.pad_value))) == int(update.sign)
	return false


static func _transition(action: StringName, device: int, phase: StringName, step: int) -> Dictionary:
	return {"action": action, "device": device, "phase": phase, "step": step}


# --- State helpers -----------------------------------------------------------

func _step_of(device: int, action: StringName) -> int:
	var by_action: Dictionary = _states.get(device, {})
	return int(by_action.get(action, 0))


func _set_step(device: int, action: StringName, step: int) -> void:
	var by_action: Dictionary = _states.get(device, {})
	if step <= 0:
		by_action.erase(action)
	else:
		by_action[action] = step
	if by_action.is_empty():
		_states.erase(device)
	else:
		_states[device] = by_action


func _clear_action_state(action: StringName) -> void:
	for device: int in _states.keys():
		var by_action: Dictionary = _states[device]
		by_action.erase(action)
		if by_action.is_empty():
			_states.erase(device)


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
