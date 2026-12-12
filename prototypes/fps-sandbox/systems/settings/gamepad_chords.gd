class_name GamepadChords
extends RefCounted

## Pure resolver for configurable gamepad chords and gestures.
##
## A gesture is the configurable activation attached to one InputMap action:
##   - combo: an ordered array of raw primitives, zero or more held modifiers
##     followed by exactly one final trigger.
##   - long: one source primitive activated after being held `hold` seconds.
##   - double: one source primitive pressed twice within `window` seconds.
## Every primitive is observed on one physical pad, so a modifier held on pad 0
## can never complete a gesture with a trigger pressed on pad 1.
##
## The resolver consumes raw InputEvents, keeps one state per (pad, action) and
## returns explicit transitions. It never reads InputMap, never writes global
## Input state and owns no node, timer or autoload: the caller decides how to
## inject `pressed` and `released`. Time-based kinds are driven by an explicit
## `advance(delta)`, never by the engine clock, so headless runs stay
## deterministic.
##
## Config format (JSON-safe, same primitive keys as InputBindings.to_data):
##   {
##     "dodge_roll": [{"pad_button": 4}, {"pad_button": 0}],
##     "inspect": {"kind": "long", "source": {"pad_button": 11}, "hold": 0.45},
##     "sprint": {"kind": "double", "source": {"pad_button": 2}, "window": 0.3},
##   }
## A bare Array is a combo, which keeps every legacy file readable. The last
## combo primitive is the trigger; `pad_value` is normalised to -1.0/1.0.
## `to_data()` writes a bare Array for combos and the dictionary form for the
## time-based kinds, so both shapes round-trip through JSON.
##
## Combo semantics are unchanged. Long and double report no trigger conflict
## against a simple InputMap binding on purpose: their source is expected to sit
## on a button whose short press keeps the plain binding.

## Same threshold as InputBindings capture: a trigger below it is not held.
const AXIS_PRESS_THRESHOLD: float = 0.6

const PHASE_STARTED: StringName = &"started"
const PHASE_PROGRESSED: StringName = &"progressed"
const PHASE_PRESSED: StringName = &"pressed"
const PHASE_RELEASED: StringName = &"released"
const PHASE_CANCELLED: StringName = &"cancelled"

const KIND_COMBO: String = "combo"
const KIND_LONG: String = "long"
const KIND_DOUBLE: String = "double"

## A combo stays under five primitives; the settings UI offers two to four.
const MAX_COMBO_LENGTH: int = 4
const DEFAULT_HOLD: float = 0.45
const DEFAULT_WINDOW: float = 0.3
## Accumulated deltas can land a hair under the threshold; activation must not
## depend on float summation order. One nanosecond is far below any frame while
## staying too small to fire the gesture early by any measurable margin.
const TIMING_EPSILON: float = 0.000000001

const _KIND_BUTTON: StringName = &"button"
const _KIND_AXIS: StringName = &"axis"

## action -> canonical gesture, insertion order preserved. Canonical gestures:
##   {"kind": "combo", "sequence": Array[Dictionary]}
##   {"kind": "long", "source": Dictionary, "hold": float}
##   {"kind": "double", "source": Dictionary, "window": float}
var _gestures: Dictionary = {}
## pad -> action -> state Dictionary:
##   {"step": int, "elapsed": float, "active": bool, "presses": int}
## `step` is the matched combo count; time-based kinds keep 1 while engaged.
var _states: Dictionary = {}
## pad -> primitive key -> current sign (0 released, +/-1 held axis or button).
var _held: Dictionary = {}


# --- Configuration -----------------------------------------------------------

## Replaces every gesture at once. The call is atomic: any error keeps the
## previous configuration and returns the complete error list.
func configure(config: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var next: Dictionary = {}
	for raw_action: Variant in config:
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
		var gesture := normalise_gesture(config[raw_action])
		if gesture.is_empty():
			errors.append(_gesture_error(config[raw_action], action))
			continue
		var duplicate := _find_duplicate(gesture, action, next)
		if duplicate != &"":
			errors.append("Action %s duplicates the gesture of %s." % [action, duplicate])
			continue
		next[action] = gesture
	if not errors.is_empty():
		return errors
	_gestures = next
	_states.clear()
	_held.clear()
	return errors


## Adds or replaces the gesture of one action. `gesture` is either a bare Array
## (combo) or one of the three gesture dictionaries. Returns "" on success.
func set_gesture(action: StringName, gesture: Variant) -> String:
	if String(action).is_empty():
		return "Action names must not be empty."
	var normalised := normalise_gesture(gesture)
	if normalised.is_empty():
		return _gesture_error(gesture, action)
	var duplicate := _find_duplicate(normalised, action)
	if duplicate != &"":
		return "Action %s duplicates the gesture of %s." % [action, duplicate]
	_gestures[action] = normalised
	_clear_action_state(action)
	return ""


## Legacy entry point: assigns a combo from a bare sequence.
func set_combo(action: StringName, primitives: Array) -> String:
	return set_gesture(action, primitives)


func erase_gesture(action: StringName) -> void:
	_gestures.erase(action)
	_clear_action_state(action)


func erase_combo(action: StringName) -> void:
	erase_gesture(action)


## Canonical gesture of one action, {} when unconfigured.
func gesture_of(action: StringName) -> Dictionary:
	var gesture: Variant = _gestures.get(action)
	return (gesture as Dictionary).duplicate(true) if gesture is Dictionary else {}


## Sequence of a combo gesture; [] for a time-based gesture or an unknown action.
func combo_of(action: StringName) -> Array:
	var gesture: Dictionary = _gestures.get(action, {})
	if String(gesture.get("kind", "")) != KIND_COMBO:
		return []
	return (gesture["sequence"] as Array).duplicate(true)


## Every primitive this action observes: the combo modifiers and trigger, or
## the single source of a time-based gesture. Used for release reconciliation.
func primitives_of(action: StringName) -> Array:
	var primitives: Array = []
	var gesture: Dictionary = _gestures.get(action, {})
	if gesture.is_empty():
		return primitives
	if String(gesture["kind"]) == KIND_COMBO:
		for primitive: Dictionary in gesture["sequence"]:
			primitives.append(primitive.duplicate(true))
	else:
		primitives.append((gesture["source"] as Dictionary).duplicate(true))
	return primitives


## Action whose combo equals this sequence, ignoring `ignored`. "" when free.
## `source` is an optional alternative configuration (used by configure).
func find_action(primitives: Array, ignored: StringName = &"", source: Variant = null) -> StringName:
	var wanted := normalise_gesture(primitives)
	if wanted.is_empty():
		return &""
	var pool: Dictionary = _gestures
	if source is Dictionary:
		pool = source
	for action: StringName in pool:
		if action == ignored:
			continue
		if gesture_equal(pool[action], wanted):
			return action
	return &""


func configured_actions() -> Array[StringName]:
	var actions: Array[StringName] = []
	for action: StringName in _gestures:
		actions.append(action)
	return actions


## JSON-safe copy of the configured actions only, keyed by String so it survives
## JSON.stringify. Combos keep the legacy bare Array shape.
func to_data() -> Dictionary:
	var data := {}
	for action: StringName in _gestures:
		data[String(action)] = _gesture_data(_gestures[action])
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

	_release_gestures(update, pad, transitions)
	if current == 0:
		return transitions
	_press_gestures(update, pad, transitions)
	return transitions


## Advances the time-based gestures by an explicit delta and returns the
## transitions they produced. Long activates once the hold is reached; an
## expired double window drops the lone press. Combo ignores time.
func advance(delta: float) -> Array[Dictionary]:
	var transitions: Array[Dictionary] = []
	if not is_finite(delta) or delta < 0.0:
		return transitions
	for pad: int in _states.keys():
		var by_action: Dictionary = _states[pad]
		for action: StringName in by_action.keys():
			var gesture: Dictionary = _gestures.get(action, {})
			match String(gesture.get("kind", "")):
				KIND_LONG:
					_advance_long(action, pad, gesture, delta, transitions)
				KIND_DOUBLE:
					_advance_double(action, pad, gesture, delta, transitions)
	return transitions


## Forgets progress for one pad (or all pads when device is -1) and clears its
## raw held state. In-progress gestures are cancelled, pressed gestures are
## released, so a caller can forward the result and stay neutral on focus loss.
func reset(device: int = -1) -> Array[Dictionary]:
	var transitions: Array[Dictionary] = []
	for pad: int in _states.keys():
		if device != -1 and pad != device:
			continue
		var by_action: Dictionary = _states[pad]
		for action: StringName in by_action.keys():
			var state: Dictionary = by_action[action]
			var step := int(state.get("step", 0))
			if _state_is_pressed(action, state):
				transitions.append(_transition(action, pad, PHASE_RELEASED, step))
			else:
				transitions.append(_transition(action, pad, PHASE_CANCELLED, step))
		_states.erase(pad)
		_held.erase(pad)
	if device == -1:
		_states.clear()
		_held.clear()
	else:
		# A pad may hold primitives without any gesture having started.
		_held.erase(device)
	return transitions


func is_pressed(action: StringName, device: int) -> bool:
	return _state_is_pressed(action, _state_of(device, action))


func is_pending(action: StringName, device: int) -> bool:
	var gesture: Dictionary = _gestures.get(action, {})
	if gesture.is_empty():
		return false
	var state := _state_of(device, action)
	if state.is_empty():
		return false
	match String(gesture["kind"]):
		KIND_COMBO:
			var step := int(state.get("step", 0))
			return step > 0 and step < (gesture["sequence"] as Array).size()
		KIND_LONG:
			return not bool(state.get("active", false))
	return true


## Matched primitive count: 0 idle, size pressed for a combo; 1 once a long
## press activated, 0 otherwise. A double press reports 0: its pulse is emitted
## as a whole and never stays matched.
func progress(action: StringName, device: int) -> int:
	var gesture: Dictionary = _gestures.get(action, {})
	if gesture.is_empty():
		return 0
	if String(gesture["kind"]) == KIND_COMBO:
		return _step_of(device, action)
	return 1 if is_pressed(action, device) else 0


func pressed_actions(device: int) -> Array[StringName]:
	var actions: Array[StringName] = []
	for action: StringName in _gestures:
		if is_pressed(action, device):
			actions.append(action)
	return actions


func pending_actions(device: int) -> Array[StringName]:
	var actions: Array[StringName] = []
	for action: StringName in _gestures:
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


## Validates and normalises one gesture: a bare Array is a combo, a Dictionary
## is one of the three kinds. Returns {} for anything malformed.
static func normalise_gesture(value: Variant) -> Dictionary:
	if value is Array:
		var sequence := _normalised_sequence(value)
		if sequence.is_empty():
			return {}
		return {"kind": KIND_COMBO, "sequence": sequence}
	if value is Dictionary:
		return _normalised_timed(value)
	return {}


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


## Two gestures are equal when they normalise to the same kind and payload. A
## legacy Array and its combo dictionary compare equal.
static func gesture_equal(first: Variant, second: Variant) -> bool:
	var a := normalise_gesture(first)
	var b := normalise_gesture(second)
	if a.is_empty() or b.is_empty() or String(a["kind"]) != String(b["kind"]):
		return false
	if String(a["kind"]) == KIND_COMBO:
		return sequence_equal(a["sequence"], b["sequence"])
	if not primitive_equal(a["source"], b["source"]):
		return false
	var field := "hold" if String(a["kind"]) == KIND_LONG else "window"
	return is_equal_approx(float(a[field]), float(b[field]))


static func format_primitive(value: Variant) -> String:
	var primitive := normalise_primitive(value)
	if primitive.is_empty():
		return "<invalid>"
	if primitive.has("pad_button"):
		return "pad_button:%d" % int(primitive.pad_button)
	return "pad_axis:%d%s" % [
		int(primitive.pad_axis), "+" if float(primitive.pad_value) > 0.0 else "-"]


# --- Validation --------------------------------------------------------------

static func _normalised_sequence(value: Variant) -> Array:
	var empty: Array = []
	if not value is Array:
		return empty
	var source: Array = value
	if source.is_empty() or source.size() > MAX_COMBO_LENGTH:
		return empty
	var sequence: Array = []
	for entry: Variant in source:
		var primitive := normalise_primitive(entry)
		if primitive.is_empty():
			return empty
		for existing: Dictionary in sequence:
			if _same_binding(existing, primitive):
				return empty
		sequence.append(primitive)
	return sequence


static func _normalised_timed(value: Dictionary) -> Dictionary:
	var raw_kind: Variant = value.get("kind")
	if not (raw_kind is String or raw_kind is StringName):
		return {}
	var kind := String(raw_kind)
	if kind == KIND_COMBO:
		var sequence := _normalised_sequence(value.get("sequence"))
		if sequence.is_empty():
			return {}
		return {"kind": KIND_COMBO, "sequence": sequence}
	if kind != KIND_LONG and kind != KIND_DOUBLE:
		return {}
	var source := normalise_primitive(value.get("source"))
	if source.is_empty():
		return {}
	if kind == KIND_LONG:
		var hold := _duration(value.get("hold"), DEFAULT_HOLD)
		if is_nan(hold):
			return {}
		return {"kind": KIND_LONG, "source": source, "hold": hold}
	var window := _duration(value.get("window"), DEFAULT_WINDOW)
	if is_nan(window):
		return {}
	return {"kind": KIND_DOUBLE, "source": source, "window": window}


## Positive finite duration, `fallback` when the field is absent, NAN when the
## stored value cannot be a duration.
static func _duration(value: Variant, fallback: float) -> float:
	if value == null:
		return fallback
	if not _is_number(value):
		return NAN
	var number := float(value)
	if not is_finite(number) or number <= 0.0:
		return NAN
	return number


static func _gesture_data(gesture: Dictionary) -> Variant:
	if String(gesture["kind"]) == KIND_COMBO:
		var sequence: Array = []
		for primitive: Dictionary in gesture["sequence"]:
			sequence.append(primitive.duplicate(true))
		return sequence
	var data := {
		"kind": String(gesture["kind"]),
		"source": (gesture["source"] as Dictionary).duplicate(true),
	}
	if String(gesture["kind"]) == KIND_LONG:
		data["hold"] = float(gesture["hold"])
	else:
		data["window"] = float(gesture["window"])
	return data


static func _gesture_error(value: Variant, action: StringName) -> String:
	if value is Dictionary:
		var kind: Variant = value.get("kind")
		if (kind is String or kind is StringName) and not String(kind).is_empty():
			return "Action %s does not map to a valid %s gesture." % [action, String(kind)]
	return "Action %s does not map to a valid chord or gesture." % action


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


## A completed combo only ends when its final trigger is released; modifiers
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


# --- Gesture flow ------------------------------------------------------------

func _release_gestures(update: Dictionary, pad: int, transitions: Array[Dictionary]) -> void:
	for action: StringName in _gestures:
		if not _has_state(pad, action):
			continue
		var gesture: Dictionary = _gestures[action]
		match String(gesture["kind"]):
			KIND_COMBO:
				_release_combo(action, pad, gesture, update, transitions)
			KIND_LONG:
				_release_long(action, pad, gesture, update, transitions)
			KIND_DOUBLE:
				# A double press needs no release: its pulse fires on the press.
				continue


func _press_gestures(update: Dictionary, pad: int, transitions: Array[Dictionary]) -> void:
	for action: StringName in _gestures:
		var gesture: Dictionary = _gestures[action]
		match String(gesture["kind"]):
			KIND_COMBO:
				_press_combo(action, pad, gesture, update, transitions)
			KIND_LONG:
				if _has_state(pad, action) or not _primitive_matches(gesture["source"], update):
					continue
				_put_state(pad, action, {"step": 1, "elapsed": 0.0, "active": false})
			KIND_DOUBLE:
				_press_double(action, pad, gesture, update, transitions)


func _release_combo(action: StringName, pad: int, gesture: Dictionary,
		update: Dictionary, transitions: Array[Dictionary]) -> void:
	var sequence: Array = gesture["sequence"]
	var step := _step_of(pad, action)
	if step <= 0 or not _releases_match(update, sequence, step):
		return
	var phase := PHASE_RELEASED if step == sequence.size() else PHASE_CANCELLED
	transitions.append(_transition(action, pad, phase, step))
	_clear_state(pad, action)


func _release_long(action: StringName, pad: int, gesture: Dictionary,
		update: Dictionary, transitions: Array[Dictionary]) -> void:
	if not _binding_released(update, gesture["source"]):
		return
	var active := bool(_state_of(pad, action).get("active", false))
	# Releasing before the hold reached the threshold injects nothing.
	if active:
		transitions.append(_transition(action, pad, PHASE_RELEASED, 1))
	_clear_state(pad, action)


func _press_combo(action: StringName, pad: int, gesture: Dictionary,
		update: Dictionary, transitions: Array[Dictionary]) -> void:
	var sequence: Array = gesture["sequence"]
	var step := _step_of(pad, action)
	if step >= sequence.size() or not _primitive_matches(sequence[step], update):
		return
	step += 1
	_set_step(pad, action, step)
	if step == sequence.size():
		transitions.append(_transition(action, pad, PHASE_PRESSED, step))
	elif step == 1:
		transitions.append(_transition(action, pad, PHASE_STARTED, step))
	else:
		transitions.append(_transition(action, pad, PHASE_PROGRESSED, step))


func _press_double(action: StringName, pad: int, gesture: Dictionary,
		update: Dictionary, transitions: Array[Dictionary]) -> void:
	if not _primitive_matches(gesture["source"], update):
		return
	var state := _state_of(pad, action)
	var window := float(gesture["window"])
	if state.is_empty() or float(state.get("elapsed", 0.0)) >= window:
		_put_state(pad, action, {"step": 1, "elapsed": 0.0, "presses": 1})
		return
	# Second press inside the window: one pressed+released pair, then a clean
	# slate so the following release or a third press starts over.
	_clear_state(pad, action)
	transitions.append(_transition(action, pad, PHASE_PRESSED, 1))
	transitions.append(_transition(action, pad, PHASE_RELEASED, 1))


func _advance_long(action: StringName, pad: int, gesture: Dictionary, delta: float,
		transitions: Array[Dictionary]) -> void:
	var state := _state_of(pad, action)
	if state.is_empty() or bool(state.get("active", false)):
		return
	var elapsed := float(state.get("elapsed", 0.0)) + delta
	if elapsed + TIMING_EPSILON < float(gesture["hold"]):
		state["elapsed"] = elapsed
		return
	state["elapsed"] = elapsed
	state["active"] = true
	state["step"] = 1
	transitions.append(_transition(action, pad, PHASE_PRESSED, 1))


func _advance_double(action: StringName, pad: int, gesture: Dictionary, delta: float,
		_transitions: Array[Dictionary]) -> void:
	var state := _state_of(pad, action)
	if state.is_empty():
		return
	var elapsed := float(state.get("elapsed", 0.0)) + delta
	if elapsed + TIMING_EPSILON < float(gesture["window"]):
		state["elapsed"] = elapsed
		return
	# A lone press injects nothing; the next press starts a fresh pair.
	_clear_state(pad, action)


# --- State helpers -----------------------------------------------------------

func _state_is_pressed(action: StringName, state: Dictionary) -> bool:
	if state.is_empty():
		return false
	var gesture: Dictionary = _gestures.get(action, {})
	if gesture.is_empty():
		return false
	match String(gesture["kind"]):
		KIND_COMBO:
			return int(state.get("step", 0)) == (gesture["sequence"] as Array).size()
		KIND_LONG:
			return bool(state.get("active", false))
	return false


## Live state dictionary of one (pad, action); {} when idle.
func _state_of(device: int, action: StringName) -> Dictionary:
	var by_action: Dictionary = _states.get(device, {})
	return by_action.get(action, {})


func _has_state(device: int, action: StringName) -> bool:
	return (_states.get(device, {}) as Dictionary).has(action)


func _put_state(device: int, action: StringName, state: Dictionary) -> void:
	var by_action: Dictionary = _states.get(device, {})
	by_action[action] = state
	_states[device] = by_action


func _clear_state(device: int, action: StringName) -> void:
	if not _states.has(device):
		return
	var by_action: Dictionary = _states[device]
	by_action.erase(action)
	if by_action.is_empty():
		_states.erase(device)


func _step_of(device: int, action: StringName) -> int:
	return int(_state_of(device, action).get("step", 0))


func _set_step(device: int, action: StringName, step: int) -> void:
	if step <= 0:
		_clear_state(device, action)
		return
	var state := _state_of(device, action)
	state["step"] = step
	_put_state(device, action, state)


func _clear_action_state(action: StringName) -> void:
	for device: int in _states.keys():
		var by_action: Dictionary = _states[device]
		by_action.erase(action)
		if by_action.is_empty():
			_states.erase(device)


func _find_duplicate(gesture: Dictionary, ignored: StringName, pool: Variant = null) -> StringName:
	var candidate: Dictionary = _gestures if pool == null else pool
	for action: StringName in candidate:
		if action == ignored:
			continue
		if gesture_equal(candidate[action], gesture):
			return action
	return &""


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
