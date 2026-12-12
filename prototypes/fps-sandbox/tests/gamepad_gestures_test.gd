extends SceneTree

## Gamepad gestures: per-action long press (hold threshold) and double press
## (window) driven by an explicit delta, legacy combo compatibility, mixed kinds
## sharing one source, validation, JSON round-trip, and InputMap injection with
## the existing holder/injection rules.

const GamepadChordsScript = preload("res://systems/settings/gamepad_chords.gd")

const ACTION_LONG: StringName = &"__gesture_test_long"
const ACTION_DOUBLE: StringName = &"__gesture_test_double"
const ACTION_COMBO: StringName = &"__gesture_test_combo"
const ACTION_SHORT: StringName = &"__gesture_test_short"

const LONG_SOURCE: JoyButton = JOY_BUTTON_A
const DOUBLE_SOURCE: JoyButton = JOY_BUTTON_B
const PLAIN_SOURCE: JoyButton = JOY_BUTTON_MISC1

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(20.0).timeout.connect(func():
		printerr("gamepad_gestures_test timed out.")
		quit(1))
	_register_actions()
	_check_legacy_combo()
	_check_long_exact_threshold()
	_check_long_early_release()
	_check_double_press()
	_check_double_window_expiry()
	_check_mixed_kinds_share_source()
	_check_axis_source()
	_check_validation()
	_check_data_round_trip()
	_check_runtime_long_injection()
	_check_runtime_double_injection()
	_check_runtime_pads_and_reset()
	_check_runtime_capture_gate()
	_check_runtime_sanitise_and_policy()
	_check_runtime_plain_binding_independence()
	_cleanup()
	print("Gamepad gestures: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


# --- Model suites ------------------------------------------------------------

func _check_legacy_combo() -> void:
	var engine = GamepadChordsScript.new()
	var errors: Array = engine.configure({&"combo": [
		{"pad_button": JOY_BUTTON_LEFT_SHOULDER}, {"pad_button": LONG_SOURCE}]})
	_expect(errors.is_empty(), "A legacy bare Array configures as a combo")
	_expect(String(engine.gesture_of(&"combo").get("kind", "")) == "combo",
		"gesture_of reports the combo kind for a legacy Array")
	_expect(GamepadChordsScript.gesture_equal(
		[{"pad_button": JOY_BUTTON_LEFT_SHOULDER}, {"pad_button": LONG_SOURCE}],
		{"kind": "combo", "sequence": [
			{"pad_button": JOY_BUTTON_LEFT_SHOULDER}, {"pad_button": LONG_SOURCE}]}),
		"A legacy Array and its combo dictionary compare equal")
	_expect(engine.to_data()["combo"] is Array,
		"to_data keeps the legacy Array shape for a combo")

	_expect(_phases(engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true))) == "started",
		"The combo modifier still starts the chord")
	_expect(_phases(engine.feed(_button(LONG_SOURCE, true))) == "pressed",
		"The combo trigger still completes the chord")
	_expect(engine.is_pressed(&"combo", 0), "The completed combo is pressed")
	_expect(_phases(engine.feed(_button(LONG_SOURCE, false))) == "released",
		"Releasing the trigger still ends the combo")


func _check_long_exact_threshold() -> void:
	var engine = _fresh({&"long": _long_gesture(LONG_SOURCE, 0.45)})
	_expect(engine.feed(_button(LONG_SOURCE, true)).is_empty(),
		"A long press injects nothing on the press")
	_expect(engine.is_pending(&"long", 0) and not engine.is_pressed(&"long", 0),
		"The long press is pending before the threshold")
	_expect(engine.pending_actions(0).has(&"long"), "The pending long press is listed")
	_expect(engine.advance(0.44).is_empty() and not engine.is_pressed(&"long", 0),
		"The long press does not fire before the threshold")
	_expect(engine.advance(0.01).size() == 1
		and engine.advance(0.0).is_empty(), "The long press fires exactly at the threshold")
	_expect(engine.is_pressed(&"long", 0) and not engine.is_pending(&"long", 0),
		"The long press is pressed after activation")
	_expect(engine.progress(&"long", 0) == 1, "The long press reports one matched step")
	_expect(engine.pressed_actions(0).has(&"long"), "The activated long press is listed")
	_expect(engine.advance(5.0).is_empty() and engine.is_pressed(&"long", 0),
		"The activated long press never repeats while held")
	_expect(_phases(engine.feed(_button(LONG_SOURCE, false))) == "released",
		"Releasing after activation releases the long press")
	_expect(not engine.is_pressed(&"long", 0) and not engine.is_pending(&"long", 0),
		"The released long press is idle")

	var single = _fresh({&"long": _long_gesture(LONG_SOURCE, 0.45)})
	single.feed(_button(LONG_SOURCE, true))
	_expect(_phases(single.advance(0.45)) == "pressed",
		"A single advance of the exact hold activates the long press")


func _check_long_early_release() -> void:
	var engine = _fresh({&"long": _long_gesture(LONG_SOURCE, 0.45)})
	engine.feed(_button(LONG_SOURCE, true))
	_expect(engine.advance(0.3).is_empty(), "A short hold stays silent")
	_expect(engine.feed(_button(LONG_SOURCE, false)).is_empty(),
		"Releasing before the hold injects nothing")
	_expect(not engine.is_pressed(&"long", 0) and not engine.is_pending(&"long", 0),
		"The early release leaves the long press idle")
	_expect(engine.advance(1.0).is_empty(), "No timer survives the early release")

	engine.feed(_button(LONG_SOURCE, true))
	_expect(_phases(engine.advance(0.45)) == "pressed",
		"A fresh press restarts the long timer after an early release")


func _check_double_press() -> void:
	var engine = _fresh({&"double": _double_gesture(DOUBLE_SOURCE, 0.3)})
	_expect(engine.feed(_button(DOUBLE_SOURCE, true)).is_empty(),
		"The first press of a double injects nothing")
	_expect(engine.is_pending(&"double", 0), "The first press waits for a second one")
	_expect(engine.feed(_button(DOUBLE_SOURCE, false)).is_empty(),
		"Releasing the first press injects nothing")
	_expect(_phases(engine.feed(_button(DOUBLE_SOURCE, true))) == "pressed,released",
		"The second press inside the window emits one pressed+released pair")
	_expect(not engine.is_pressed(&"double", 0) and not engine.is_pending(&"double", 0),
		"The double pulse leaves no held or pending state")
	_expect(engine.progress(&"double", 0) == 0, "A double pulse reports no matched step")
	_expect(engine.feed(_button(DOUBLE_SOURCE, false)).is_empty(),
		"The release that follows the pulse is consumed silently")

	_expect(engine.feed(_button(DOUBLE_SOURCE, true)).is_empty(),
		"A press after the pulse starts a fresh single press")
	_expect(engine.advance(0.29).is_empty(), "The fresh single press stays pending")
	engine.feed(_button(DOUBLE_SOURCE, false))
	_expect(_phases(engine.feed(_button(DOUBLE_SOURCE, true))) == "pressed,released",
		"The pair still fires when the second press lands inside the window")


func _check_double_window_expiry() -> void:
	var engine = _fresh({&"double": _double_gesture(DOUBLE_SOURCE, 0.3)})
	engine.feed(_button(DOUBLE_SOURCE, true))
	_expect(engine.advance(1.0).is_empty(), "A lone press times out without a transition")
	_expect(not engine.is_pending(&"double", 0), "The expired lone press is forgotten")
	engine.feed(_button(DOUBLE_SOURCE, false))
	_expect(engine.feed(_button(DOUBLE_SOURCE, true)).is_empty(),
		"A press after the expired window is a new first press")
	_expect(engine.is_pending(&"double", 0), "The new first press waits again")
	engine.feed(_button(DOUBLE_SOURCE, false))
	_expect(_phases(engine.feed(_button(DOUBLE_SOURCE, true))) == "pressed,released",
		"The double press restarts cleanly after the window expired")


func _check_mixed_kinds_share_source() -> void:
	var engine = _fresh({
		&"long": _long_gesture(LONG_SOURCE, 0.45),
		&"double": _double_gesture(LONG_SOURCE, 0.3),
	})
	_expect(engine.feed(_button(LONG_SOURCE, true)).is_empty(),
		"One source can start a long and a double press at once")
	_expect(engine.is_pending(&"long", 0) and engine.is_pending(&"double", 0),
		"Both gestures observe the same source independently")
	var fired: Array = engine.advance(0.45)
	_expect(_phases(fired) == "pressed" and fired[0].action == &"long",
		"Only the long press fires when its threshold is reached")
	_expect(not engine.is_pending(&"double", 0),
		"The double window expired while the long press was held")
	_expect(_phases(engine.feed(_button(LONG_SOURCE, false))) == "released",
		"The long press releases independently of the double gesture")
	engine.feed(_button(LONG_SOURCE, true))
	engine.advance(0.1)
	engine.feed(_button(LONG_SOURCE, false))
	_expect(_phases(engine.feed(_button(LONG_SOURCE, true))) == "pressed,released",
		"The double gesture still pairs after the long gesture completed")


func _check_axis_source() -> void:
	var trigger := {"pad_axis": JOY_AXIS_TRIGGER_RIGHT, "pad_value": 1.0}
	var engine = _fresh({
		&"long": {"kind": "long", "source": trigger, "hold": 0.45},
		&"double": {"kind": "double", "source": trigger, "window": 0.3},
	})
	_expect(engine.feed(_axis(JOY_AXIS_TRIGGER_RIGHT, 0.9)).is_empty(),
		"An analogue source starts both gestures above the threshold")
	_expect(engine.is_pending(&"long", 0) and engine.is_pending(&"double", 0),
		"Both gestures observe the analogue source")
	_expect(_phases(engine.advance(0.45)) == "pressed" and engine.is_pressed(&"long", 0),
		"The long press activates from an analogue source")
	_expect(_phases(engine.feed(_axis(JOY_AXIS_TRIGGER_RIGHT, 0.4))) == "released",
		"A trigger pulled below the threshold releases the long press")

	engine.feed(_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0))
	engine.feed(_axis(JOY_AXIS_TRIGGER_RIGHT, 0.9))
	_expect(engine.is_pending(&"double", 0), "The analogue double press waits for a second pull")
	engine.feed(_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0))
	_expect(_phases(engine.feed(_axis(JOY_AXIS_TRIGGER_RIGHT, 0.9))) == "pressed,released",
		"The analogue double press fires on the second pull")


func _check_validation() -> void:
	var engine = GamepadChordsScript.new()
	_expect(engine.set_gesture(&"long", _long_gesture(LONG_SOURCE, 0.45)) == "",
		"A valid long gesture is accepted")
	_expect(engine.set_gesture(&"dup", _long_gesture(LONG_SOURCE, 0.45)) != "",
		"The same long gesture cannot be assigned twice")
	_expect(engine.set_gesture(&"double", _double_gesture(LONG_SOURCE, 0.3)) == "",
		"Another kind may share the same source")
	_expect(engine.set_gesture(&"long2", _long_gesture(LONG_SOURCE, 0.6)) == "",
		"The same source may carry a different hold threshold")
	_expect(engine.gesture_of(&"missing").is_empty(), "gesture_of returns {} when unconfigured")
	_expect(engine.combo_of(&"long").is_empty(), "combo_of is empty for a time-based gesture")
	_expect(engine.primitives_of(&"long").size() == 1,
		"primitives_of reports the long source")
	_expect(engine.primitives_of(&"double").size() == 1,
		"primitives_of reports the double source")

	for entry: Array in [
		[{"kind": "banana", "source": {"pad_button": LONG_SOURCE}}, "unknown kind"],
		[{"kind": "long", "source": {}}, "missing source"],
		[{"kind": "long", "source": {"pad_button": LONG_SOURCE}, "hold": 0.0},
			"non-positive hold"],
		[{"kind": "long", "source": {"pad_button": LONG_SOURCE}, "hold": "soon"},
			"non-numeric hold"],
		[{"kind": "double", "source": {"pad_button": LONG_SOURCE}, "window": -1.0},
			"negative window"],
		[{"kind": "combo", "sequence": []}, "empty combo sequence"],
		[{"kind": "combo", "sequence": [{"pad_button": LONG_SOURCE},
			{"pad_button": DOUBLE_SOURCE}, {"pad_button": PLAIN_SOURCE},
			{"pad_button": JOY_BUTTON_X}, {"pad_button": JOY_BUTTON_Y}]}, "combo over four"],
		[{"kind": "combo", "sequence": [{"pad_button": LONG_SOURCE},
			{"pad_button": LONG_SOURCE}]}, "combo repeating a primitive"],
		[[{"pad_button": -1}], "invalid combo primitive"],
	]:
		_expect(engine.set_gesture(&"bad", entry[0]) != "", "Rejected: %s" % entry[1])

	_expect(engine.set_gesture(&"defaulted",
		{"kind": "long", "source": {"pad_button": DOUBLE_SOURCE}}) == "",
		"A long gesture accepts a default hold")
	_expect(is_equal_approx(float(engine.gesture_of(&"defaulted")["hold"]), 0.45),
		"The default hold matches the documented 0.45 second")
	_expect(engine.set_gesture(&"defaulted", {
		"kind": "double", "source": {"pad_button": DOUBLE_SOURCE}}) == "",
		"A double gesture accepts a default window")
	_expect(is_equal_approx(float(engine.gesture_of(&"defaulted")["window"]), 0.3),
		"The default window matches the documented 0.3 second")

	var broken: Array = engine.configure({&"broken": {"kind": "long", "source": {}}})
	_expect(not broken.is_empty() and engine.configured_actions().has(&"long"),
		"A failed configure keeps the previous gestures")
	engine.erase_gesture(&"long")
	_expect(not engine.configured_actions().has(&"long"), "erase_gesture removes the action")
	engine.erase_gesture(&"missing")
	_expect(engine.configured_actions().has(&"double"), "Erasing an unknown action is harmless")


func _check_data_round_trip() -> void:
	var engine = GamepadChordsScript.new()
	engine.set_gesture(&"combo", {
		"kind": "combo",
		"sequence": [{"pad_button": JOY_BUTTON_LEFT_SHOULDER}, {"pad_button": LONG_SOURCE}],
	})
	engine.set_gesture(&"long", _long_gesture(LONG_SOURCE, 0.45))
	engine.set_gesture(&"double", {
		"kind": "double",
		"source": {"pad_axis": JOY_AXIS_TRIGGER_RIGHT, "pad_value": 0.5},
		"window": 0.3,
	})
	var data: Dictionary = engine.to_data()
	_expect(data.size() == 3, "to_data emits the configured actions only")
	_expect(data["combo"] is Array, "to_data emits a combo as a legacy Array")
	_expect(data["long"] is Dictionary and data["long"]["kind"] == "long",
		"to_data emits a long gesture as a dictionary")
	var encoded := JSON.stringify(data)
	var parsed: Variant = JSON.parse_string(encoded)
	_expect(parsed is Dictionary, "The gesture configuration is JSON serialisable")
	var reloaded = GamepadChordsScript.new()
	var errors: Array = reloaded.configure(parsed)
	_expect(errors.is_empty(), "A JSON round-trip keeps a valid configuration")
	for action: StringName in [&"combo", &"long", &"double"]:
		_expect(GamepadChordsScript.gesture_equal(
			engine.gesture_of(action), reloaded.gesture_of(action)),
			"A JSON round-trip preserves the %s gesture" % action)
	_expect(is_equal_approx(float(reloaded.gesture_of(&"long")["hold"]), 0.45),
		"A JSON round-trip preserves the hold threshold")
	_expect(int(reloaded.gesture_of(&"double")["source"]["pad_axis"]) == JOY_AXIS_TRIGGER_RIGHT,
		"A JSON round-trip preserves an axis source")


# --- Runtime suites ----------------------------------------------------------

func _check_runtime_long_injection() -> void:
	_reset_actions()
	var runtime := _runtime_for({ACTION_LONG: _long_gesture(LONG_SOURCE, 0.45)})
	_expect(runtime.feed(_button(LONG_SOURCE, true)).is_empty()
		and not Input.is_action_pressed(ACTION_LONG),
		"The long press injects nothing before the threshold")
	_expect(runtime.advance(0.44).is_empty() and not Input.is_action_pressed(ACTION_LONG),
		"The runtime does not inject the long press early")
	_expect(_phases(runtime.advance(0.01)) == "pressed" and Input.is_action_pressed(ACTION_LONG),
		"The long press injects its InputMap action at the threshold")
	_expect(runtime.advance(5.0).is_empty() and Input.is_action_pressed(ACTION_LONG),
		"A held long press never repeats the injection")
	_expect(_phases(runtime.feed(_button(LONG_SOURCE, false))) == "released"
		and not Input.is_action_pressed(ACTION_LONG),
		"Releasing the source releases the injected action")


func _check_runtime_double_injection() -> void:
	_reset_actions()
	var runtime := _runtime_for({ACTION_DOUBLE: _double_gesture(DOUBLE_SOURCE, 0.3)})
	_expect(runtime.feed(_button(DOUBLE_SOURCE, true)).is_empty()
		and not Input.is_action_pressed(ACTION_DOUBLE),
		"A single press injects nothing")
	_expect(runtime.feed(_button(DOUBLE_SOURCE, false)).is_empty(),
		"The single press release injects nothing")
	var pulse: Array = runtime.feed(_button(DOUBLE_SOURCE, true))
	_expect(_phases(pulse) == "pressed,released",
		"The double press forwards one pressed+released pair")
	_expect(not Input.is_action_pressed(ACTION_DOUBLE),
		"The forwarded pair leaves the InputMap action released")
	_expect(runtime.feed(_button(DOUBLE_SOURCE, false)).is_empty(),
		"The release after the pair injects nothing")


func _check_runtime_pads_and_reset() -> void:
	_reset_actions()
	var runtime := _runtime_for({ACTION_LONG: _long_gesture(LONG_SOURCE, 0.45)})
	runtime.feed(_button(LONG_SOURCE, true, 0))
	runtime.feed(_button(LONG_SOURCE, true, 1))
	var fired: Array = runtime.advance(0.45)
	_expect(_phases(fired) == "pressed" and int(fired[0].device) == 0,
		"Two pads holding the same long press inject one action press")
	_expect(Input.is_action_pressed(ACTION_LONG), "The long press is held on the InputMap")
	runtime.feed(_button(LONG_SOURCE, false, 0))
	_expect(Input.is_action_pressed(ACTION_LONG),
		"Releasing one pad keeps the long press held for the other")
	runtime.feed(_button(LONG_SOURCE, false, 1))
	_expect(not Input.is_action_pressed(ACTION_LONG),
		"Releasing the last pad releases the long press")

	runtime.feed(_button(LONG_SOURCE, true, 0))
	runtime.advance(0.45)
	_expect(Input.is_action_pressed(ACTION_LONG), "The long press is held before the reset")
	runtime.reset()
	_expect(not Input.is_action_pressed(ACTION_LONG), "reset() releases an active long press")
	_expect(runtime.advance(1.0).is_empty(), "reset() forgets the long timer")


func _check_runtime_capture_gate() -> void:
	_reset_actions()
	var runtime := _runtime_for({ACTION_LONG: _long_gesture(LONG_SOURCE, 0.45)})
	runtime.set_capture_active(true)
	runtime.feed(_button(LONG_SOURCE, true))
	_expect(runtime.advance(1.0).is_empty() and not Input.is_action_pressed(ACTION_LONG),
		"Capture mode ignores the long press")
	runtime.set_capture_active(false)
	runtime.feed(_button(LONG_SOURCE, true))
	_expect(_phases(runtime.advance(0.45)) == "pressed",
		"The long press works again after leaving capture mode")
	runtime.reset()


func _check_runtime_sanitise_and_policy() -> void:
	InputMap.action_add_event(ACTION_SHORT, _button(PLAIN_SOURCE, true))
	var stored := {
		String(ACTION_COMBO): [
			{"pad_button": JOY_BUTTON_LEFT_SHOULDER}, {"pad_button": PLAIN_SOURCE}],
		String(ACTION_LONG): _long_gesture(LONG_SOURCE, 0.45),
		String(ACTION_DOUBLE): {"kind": "double", "source": {"pad_button": -2}},
		String(&"__gesture_missing_action"): _long_gesture(LONG_SOURCE, 0.45),
	}
	var clean := GamepadChordRuntime.sanitise(stored)
	_expect(clean.has(String(ACTION_COMBO)) and clean[String(ACTION_COMBO)] is Array,
		"sanitise keeps a legacy combo Array")
	_expect(clean.has(String(ACTION_LONG)) and clean[String(ACTION_LONG)] is Dictionary,
		"sanitise keeps a long gesture dictionary")
	_expect(not clean.has(String(ACTION_DOUBLE)),
		"sanitise drops a malformed time-based gesture")
	_expect(not clean.has(String(&"__gesture_missing_action")),
		"sanitise drops an unknown InputMap action")

	var combo := GamepadChordRuntime.validate(ACTION_COMBO, {},
		[{"pad_button": JOY_BUTTON_LEFT_SHOULDER}, {"pad_button": PLAIN_SOURCE}])
	_expect(not combo.ok and _has_conflict(combo, ACTION_SHORT),
		"A combo trigger on a simple binding is still a conflict")
	var long_result := GamepadChordRuntime.validate(ACTION_LONG, {},
		_long_gesture(PLAIN_SOURCE, 0.45))
	_expect(long_result.ok and long_result.conflicts.is_empty()
		and String(long_result.chords[String(ACTION_LONG)].get("kind", "")) == "long",
		"A long gesture on a simple-bound button is accepted without a conflict")


## The physical button that carries the plain binding is a different InputMap
## source than the synthetic press: releasing the gesture must not clear the
## player's still-held short press.
func _check_runtime_plain_binding_independence() -> void:
	_reset_actions()
	InputMap.action_add_event(ACTION_LONG, _button(LONG_SOURCE, true))
	var runtime := _runtime_for({ACTION_LONG: _long_gesture(LONG_SOURCE, 0.45)})
	_dispatch(_button(LONG_SOURCE, true))
	_expect(Input.is_action_pressed(ACTION_LONG), "The plain binding presses the action")
	runtime.feed(_button(LONG_SOURCE, true))
	_expect(_phases(runtime.advance(0.45)) == "pressed",
		"The long gesture also fires on the plain-bound button")
	_expect(Input.is_action_pressed(ACTION_LONG), "The action stays pressed after the threshold")
	runtime.reset()
	_expect(Input.is_action_pressed(ACTION_LONG),
		"Releasing the synthetic gesture keeps the still-held plain binding pressed")
	_dispatch(_button(LONG_SOURCE, false))
	_expect(not Input.is_action_pressed(ACTION_LONG),
		"Releasing the physical button ends the plain binding hold")


# --- Helpers -----------------------------------------------------------------

func _long_gesture(source: JoyButton, hold: float) -> Dictionary:
	return {"kind": "long", "source": {"pad_button": source}, "hold": hold}


func _double_gesture(source: JoyButton, window: float) -> Dictionary:
	return {"kind": "double", "source": {"pad_button": source}, "window": window}


func _fresh(gestures: Dictionary) -> RefCounted:
	var engine = GamepadChordsScript.new()
	var errors: Array = engine.configure(gestures)
	_expect(errors.is_empty(), "The test gesture configuration is valid")
	return engine


func _runtime_for(gestures: Dictionary) -> GamepadChordRuntime:
	var runtime := GamepadChordRuntime.new()
	var errors := runtime.configure(gestures)
	_expect(errors.is_empty(), "The runtime gesture configuration is valid")
	return runtime


func _register_actions() -> void:
	_erase_actions()
	for action: StringName in [ACTION_LONG, ACTION_DOUBLE, ACTION_COMBO, ACTION_SHORT]:
		InputMap.add_action(action)


func _erase_actions() -> void:
	for action: StringName in [ACTION_LONG, ACTION_DOUBLE, ACTION_COMBO, ACTION_SHORT]:
		if InputMap.has_action(action):
			InputMap.erase_action(action)


func _reset_actions() -> void:
	for action: StringName in [ACTION_LONG, ACTION_DOUBLE, ACTION_COMBO, ACTION_SHORT]:
		Input.action_release(action)


func _cleanup() -> void:
	_erase_actions()


func _button(index: JoyButton, pressed: bool, device: int = 0) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = pressed
	event.device = device
	return event


func _axis(axis: JoyAxis, value: float, device: int = 0) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	event.device = device
	return event


func _dispatch(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _phases(transitions: Array) -> String:
	var parts := PackedStringArray()
	for transition: Dictionary in transitions:
		parts.append(String(transition.phase))
	return ",".join(parts)


func _has_conflict(result: Dictionary, action: StringName) -> bool:
	for conflict: Dictionary in result.get("conflicts", []):
		if StringName(conflict.get("action", &"")) == action:
			return true
	return false


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		printerr("FAIL: ", label)
	return condition
