extends SceneTree

## Gamepad chords: ordered held modifiers, one final trigger, one pad only,
## raw press/release state, validation/format/equality and reset transitions.

const GamepadChordsScript = preload("res://systems/settings/gamepad_chords.gd")

var _checks := 0
var _failures := 0
var _engine


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(20.0).timeout.connect(func():
		printerr("gamepad_chords_test timed out.")
		quit(1))
	_check_configuration_and_format()
	_check_validation()
	_check_ordered_press_and_release()
	_check_same_pad_only()
	_check_two_modifiers()
	_check_axis_trigger()
	_check_axis_flip()
	_check_reset()
	_check_edit_api()
	_check_event_conversion()
	_check_ignores_other_devices()
	print("Gamepad chords: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


# --- Suites ------------------------------------------------------------------

func _check_configuration_and_format() -> void:
	var engine = GamepadChordsScript.new()
	var errors: Array = engine.configure({
		&"dodge": [{"pad_button": JOY_BUTTON_LEFT_SHOULDER}, {"pad_button": JOY_BUTTON_A}],
		"inspect": [
			{"pad_axis": JOY_AXIS_TRIGGER_LEFT, "pad_value": 0.5},
			{"pad_button": JOY_BUTTON_DPAD_UP},
		],
	})
	_expect(errors.is_empty(), "A valid configuration is accepted")
	_expect(engine.configured_actions().size() == 2, "Both actions are configured")
	_expect(engine.find_action([{"pad_button": JOY_BUTTON_LEFT_SHOULDER},
		{"pad_button": JOY_BUTTON_A}]) == &"dodge", "Equality finds an existing sequence")
	_expect(engine.find_action([{"pad_button": JOY_BUTTON_Y}]) == &"",
		"Equality reports a free sequence")
	_expect(GamepadChordsScript.sequence_equal(
		[{"pad_axis": JOY_AXIS_TRIGGER_LEFT, "pad_value": -2.0}, {"pad_button": JOY_BUTTON_A}],
		[{"pad_axis": JOY_AXIS_TRIGGER_LEFT, "pad_value": -1.0}, {"pad_button": JOY_BUTTON_A}]),
		"Axis signs are normalised for equality")
	_expect(not GamepadChordsScript.sequence_equal(
		[{"pad_button": JOY_BUTTON_A}, {"pad_button": JOY_BUTTON_B}],
		[{"pad_button": JOY_BUTTON_B}, {"pad_button": JOY_BUTTON_A}]),
		"Order matters for equality")
	_expect(GamepadChordsScript.primitive_equal(
		{"pad_axis": JOY_AXIS_TRIGGER_RIGHT, "pad_value": 0.37},
		{"pad_axis": JOY_AXIS_TRIGGER_RIGHT, "pad_value": 9.0}),
		"primitive_equal normalises the axis sign")
	_expect(GamepadChordsScript.format_primitive(
		{"pad_axis": JOY_AXIS_TRIGGER_RIGHT, "pad_value": -4}) == "pad_axis:%d-" % JOY_AXIS_TRIGGER_RIGHT,
		"format_primitive prints a stable primitive")
	_expect(GamepadChordsScript.format_primitive({"nope": 1}) == "<invalid>",
		"format_primitive marks invalid input")

	var data: Dictionary = engine.to_data()
	_expect(data.has("dodge") and data.has("inspect"), "to_data uses String action keys")
	var encoded := JSON.stringify(data)
	_expect(not encoded.is_empty(), "The configuration is JSON serialisable")
	var parsed: Variant = JSON.parse_string(encoded)
	_expect(parsed is Dictionary, "The encoded configuration parses back as a Dictionary")
	var reloaded = GamepadChordsScript.new()
	var reload_errors: Array = reloaded.configure(parsed)
	_expect(reload_errors.is_empty(), "A JSON round-trip keeps a valid configuration")
	_expect(GamepadChordsScript.sequence_equal(reloaded.combo_of(&"inspect"), engine.combo_of(&"inspect")),
		"A JSON round-trip preserves normalised primitives")


func _check_validation() -> void:
	var engine = GamepadChordsScript.new()
	_expect(engine.set_combo(&"good",
		[{"pad_button": JOY_BUTTON_LEFT_SHOULDER}, {"pad_button": JOY_BUTTON_A}]) == "",
		"set_combo accepts a valid chord")
	_expect(engine.set_combo(&"", [{"pad_button": JOY_BUTTON_A}]) != "",
		"An empty action name is rejected")
	for entry: Array in [
		[{}, "empty primitive dictionary"],
		[{"pad_button": JOY_BUTTON_A, "pad_axis": JOY_AXIS_TRIGGER_RIGHT}, "both pad fields"],
		[{"pad_button": -1}, "negative button"],
		[{"pad_button": JOY_BUTTON_MAX}, "out-of-range button"],
		[{"pad_axis": JOY_AXIS_MAX, "pad_value": 1.0}, "out-of-range axis"],
		[{"pad_axis": JOY_AXIS_TRIGGER_RIGHT, "pad_value": 0.0}, "zero axis value"],
		[{"pad_axis": JOY_AXIS_TRIGGER_RIGHT, "pad_value": "pulled"}, "string axis value"],
		[{"pad_button": JOY_BUTTON_A}, "valid primitive"],
	]:
		var error := engine.set_combo(&"bad", [entry[0]])
		if entry[1] == "valid primitive":
			_expect(error == "", "A single-button chord is valid")
			engine.erase_combo(&"bad")
		else:
			_expect(error != "", "Rejected: %s" % entry[1])
	_expect(engine.set_combo(&"repeat",
		[{"pad_button": JOY_BUTTON_B}, {"pad_button": JOY_BUTTON_B}]) != "",
		"A primitive repeated inside one sequence is rejected")
	_expect(engine.set_combo(&"duplicate",
		[{"pad_button": JOY_BUTTON_LEFT_SHOULDER}, {"pad_button": JOY_BUTTON_A}]) != "",
		"A sequence used by another action is rejected")
	_expect(engine.configured_actions().has(&"good"), "Rejected edits leave the previous action")
	var broken: Array = engine.configure({&"broken": [{"pad_button": -5}]})
	_expect(not broken.is_empty(), "configure reports validation errors")
	_expect(engine.configured_actions().has(&"good"),
		"A failed configure keeps the previous configuration")
	var replaced: Array = engine.configure({&"only": [{"pad_button": JOY_BUTTON_BACK}]})
	_expect(replaced.is_empty() and engine.configured_actions().size() == 1
		and engine.configured_actions().has(&"only"), "A valid configure replaces the configuration")
	engine.configure({})
	_expect(engine.configured_actions().is_empty(), "An empty dictionary clears the configuration")


func _check_ordered_press_and_release() -> void:
	var engine = _fresh({&"dodge": [
		{"pad_button": JOY_BUTTON_LEFT_SHOULDER}, {"pad_button": JOY_BUTTON_A}]})
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_A, true))) == "",
		"The final trigger alone does not start a chord")
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true))) == "started",
		"Holding the modifier starts the chord")
	_expect(engine.is_pending(&"dodge", 0) and engine.progress(&"dodge", 0) == 1,
		"The chord remembers its matched modifier")
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_A, true))) == "",
		"A duplicate trigger press without a release is ignored")
	engine.reset()

	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true))) == "started",
		"The modifier restarts the chord after reset")
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_A, true))) == "pressed",
		"Trigger press after the held modifier completes the chord")
	_expect(engine.is_pressed(&"dodge", 0) and engine.pressed_actions(0).has(&"dodge"),
		"The completed chord is reported as pressed")
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_A, true))) == "",
		"A held trigger does not repeat the chord")
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, false))) == "",
		"Releasing a modifier after completion keeps the chord pressed")
	_expect(engine.is_pressed(&"dodge", 0), "The completed chord stays pressed")
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_A, false))) == "released",
		"Releasing the final trigger ends the chord")
	_expect(not engine.is_pressed(&"dodge", 0), "The released chord is idle")

	engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, false))) == "cancelled",
		"Releasing a held modifier before the trigger cancels the chord")
	_expect(not engine.is_pending(&"dodge", 0), "The cancelled chord is idle")


func _check_same_pad_only() -> void:
	var engine = _fresh({&"dodge": [
		{"pad_button": JOY_BUTTON_LEFT_SHOULDER}, {"pad_button": JOY_BUTTON_A}]})
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true, 0))) == "started",
		"Pad 0 starts the chord")
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_A, true, 1))) == "",
		"Pad 1 cannot finish a chord started on pad 0")
	_expect(not engine.is_pressed(&"dodge", 1), "Pad 1 remains idle")
	_expect(engine.is_pending(&"dodge", 0), "Pad 0 still waits for its own trigger")
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_A, true, 0))) == "pressed",
		"Pad 0 finishes its own chord")
	engine.feed(_button(JOY_BUTTON_A, false, 1))
	var other_start: Array = engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true, 1))
	_expect(_phase_text(other_start) == "started" and int(other_start[0].device) == 1,
		"Pad 1 keeps an independent state and reports its device")
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_A, true, 1))) == "pressed",
		"Pad 1 completes its own chord")
	_expect(engine.is_pressed(&"dodge", 0) and engine.is_pressed(&"dodge", 1),
		"Both pads can hold the same chord independently")


func _check_two_modifiers() -> void:
	var engine = _fresh({&"inspect": [
		{"pad_button": JOY_BUTTON_LEFT_SHOULDER},
		{"pad_axis": JOY_AXIS_TRIGGER_LEFT, "pad_value": 1.0},
		{"pad_button": JOY_BUTTON_DPAD_UP},
	]})
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true))) == "started",
		"The first modifier starts a three-step chord")
	_expect(_phase_text(engine.feed(_axis(JOY_AXIS_TRIGGER_LEFT, 0.9))) == "progressed",
		"The second held modifier progresses the chord")
	_expect(engine.progress(&"inspect", 0) == 2, "Two modifiers are matched")
	_expect(_phase_text(engine.feed(_axis(JOY_AXIS_TRIGGER_LEFT, 0.4))) == "cancelled",
		"Releasing a held modifier cancels the chord")
	_expect(not engine.is_pending(&"inspect", 0), "The cancelled chord is idle")

	engine.reset()
	engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	engine.feed(_axis(JOY_AXIS_TRIGGER_LEFT, 0.9))
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_DPAD_UP, true))) == "pressed",
		"The final trigger completes the ordered chord")
	engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, false))
	_expect(engine.is_pressed(&"inspect", 0),
		"Releasing a modifier after completion keeps the chord pressed")
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_DPAD_UP, false))) == "released",
		"Releasing the final trigger ends the three-step chord")


func _check_axis_trigger() -> void:
	var engine = _fresh({&"sprint_lock": [
		{"pad_button": JOY_BUTTON_LEFT_SHOULDER},
		{"pad_axis": JOY_AXIS_TRIGGER_RIGHT, "pad_value": 1.0},
	]})
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true))) == "started",
		"An axis-trigger chord starts on its button modifier")
	_expect(_phase_text(engine.feed(_axis(JOY_AXIS_TRIGGER_RIGHT, 0.3))) == "",
		"A trigger below the threshold does not fire")
	_expect(_phase_text(engine.feed(_axis(JOY_AXIS_TRIGGER_RIGHT, 0.9))) == "pressed",
		"A trigger above the threshold is the final press")
	_expect(_phase_text(engine.feed(_axis(JOY_AXIS_TRIGGER_RIGHT, 0.8))) == "",
		"A held trigger does not repeat the chord")
	_expect(_phase_text(engine.feed(_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0))) == "released",
		"Returning the trigger to zero releases the chord")
	_expect(not engine.is_pressed(&"sprint_lock", 0), "The axis-trigger chord is idle")


func _check_axis_flip() -> void:
	var engine = _fresh({&"peek": [
		{"pad_axis": JOY_AXIS_TRIGGER_LEFT, "pad_value": 1.0},
		{"pad_button": JOY_BUTTON_A},
	]})
	_expect(_phase_text(engine.feed(_axis(JOY_AXIS_TRIGGER_LEFT, 0.9))) == "started",
		"A positive trigger starts the chord")
	_expect(_phase_text(engine.feed(_axis(JOY_AXIS_TRIGGER_LEFT, -0.9))) == "cancelled",
		"Flipping the trigger sign releases the held modifier and cancels")
	_expect(engine.progress(&"peek", 0) == 0, "The flipped axis leaves no progress")
	_expect(_phase_text(engine.feed(_axis(JOY_AXIS_TRIGGER_LEFT, -0.9))) == "",
		"A duplicate flipped value is ignored")
	_expect(_phase_text(engine.feed(_axis(JOY_AXIS_TRIGGER_LEFT, 0.0))) == "",
		"Releasing an unmatched axis sign produces no transition")


func _check_reset() -> void:
	var engine = _fresh({&"dodge": [
		{"pad_button": JOY_BUTTON_LEFT_SHOULDER}, {"pad_button": JOY_BUTTON_A}]})
	engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true, 0))
	engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true, 1))
	_expect(_phase_text(engine.reset(0)) == "cancelled", "reset(device) cancels that pad")
	_expect(not engine.is_pending(&"dodge", 0), "The reset pad is idle")
	_expect(engine.is_pending(&"dodge", 1), "The other pad keeps its progress")
	_expect(_phase_text(engine.reset()) == "cancelled", "reset() cancels every remaining pad")
	_expect(not engine.is_pending(&"dodge", 0) and not engine.is_pending(&"dodge", 1),
		"Every pad is idle after a full reset")

	engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true, 0))
	engine.feed(_button(JOY_BUTTON_A, true, 0))
	_expect(engine.is_pressed(&"dodge", 0), "The chord is pressed before the reset")
	_expect(_phase_text(engine.reset(0)) == "released", "reset(device) releases a pressed chord")
	_expect(not engine.is_pressed(&"dodge", 0), "The released chord is idle")

	engine.feed(_button(JOY_BUTTON_A, true, 0))
	engine.feed(_button(JOY_BUTTON_A, false, 0))
	engine.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true, 0))
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_A, true, 0))) == "pressed",
		"A reset clears raw state so a fresh sequence can complete")


func _check_edit_api() -> void:
	var engine = GamepadChordsScript.new()
	_expect(engine.set_combo(&"one", [{"pad_button": JOY_BUTTON_A}]) == "",
		"set_combo adds a one-primitive chord")
	_expect(engine.set_combo(&"two", [{"pad_button": JOY_BUTTON_A}]) != "",
		"set_combo rejects an existing sequence")
	_expect(engine.set_combo(&"two", [{"pad_button": JOY_BUTTON_B}]) == "",
		"set_combo accepts a distinct sequence")
	_expect(engine.combo_of(&"missing").is_empty(), "combo_of returns an empty array for unknown actions")
	engine.erase_combo(&"one")
	_expect(not engine.configured_actions().has(&"one"), "erase_combo removes the action")
	engine.erase_combo(&"missing")
	_expect(engine.configured_actions().has(&"two"), "Erasing an unknown action is harmless")
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_B, true))) == "pressed",
		"A one-primitive chord presses on the button press")
	_expect(_phase_text(engine.feed(_button(JOY_BUTTON_B, false))) == "released",
		"A one-primitive chord releases on the button release")


func _check_event_conversion() -> void:
	var press := GamepadChordsScript.primitive_from_event(_button(JOY_BUTTON_X, true))
	_expect(press.has("pad_button") and int(press.pad_button) == JOY_BUTTON_X,
		"primitive_from_event captures a pressed button")
	_expect(GamepadChordsScript.primitive_from_event(_button(JOY_BUTTON_X, false)).is_empty(),
		"primitive_from_event ignores a button release")
	var trigger := GamepadChordsScript.primitive_from_event(_axis(JOY_AXIS_TRIGGER_RIGHT, 0.9))
	_expect(trigger.has("pad_axis") and int(trigger.pad_axis) == JOY_AXIS_TRIGGER_RIGHT
		and is_equal_approx(float(trigger.pad_value), 1.0),
		"primitive_from_event captures a trigger above the threshold")
	_expect(GamepadChordsScript.primitive_from_event(_axis(JOY_AXIS_TRIGGER_RIGHT, 0.2)).is_empty(),
		"primitive_from_event rejects stick or trigger drift")


func _check_ignores_other_devices() -> void:
	_engine = _fresh({&"dodge": [
		{"pad_button": JOY_BUTTON_LEFT_SHOULDER}, {"pad_button": JOY_BUTTON_A}]})
	var key := InputEventKey.new()
	key.physical_keycode = KEY_A
	key.pressed = true
	_expect(_engine.feed(key).is_empty(), "Keyboard events are not gamepad chords")
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	_expect(_engine.feed(mouse).is_empty(), "Mouse events are not gamepad chords")
	_expect(_engine.feed(InputEventAction.new()).is_empty(), "Action events are not gamepad chords")
	_expect(_engine.pending_actions(0).is_empty() and _engine.pressed_actions(0).is_empty(),
		"Unsupported events leave every pad idle")


# --- Helpers -----------------------------------------------------------------

func _fresh(combos: Dictionary) -> RefCounted:
	var engine = GamepadChordsScript.new()
	var errors: Array = engine.configure(combos)
	_expect(errors.is_empty(), "The test configuration is valid")
	return engine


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


func _phase_text(transitions: Array) -> String:
	var parts := PackedStringArray()
	for transition: Dictionary in transitions:
		parts.append(String(transition.phase))
	return ",".join(parts)


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		printerr("FAIL: ", label)
	return condition
