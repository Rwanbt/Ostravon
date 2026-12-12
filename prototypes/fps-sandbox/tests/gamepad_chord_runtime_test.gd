extends SceneTree

## Gamepad chords: synthetic InputMap action injection from the pure resolver,
## coalescing across pads, reset on focus/disconnect/reconfigure, capture
## gating, conflict policy against simple bindings, and JSON persistence.

const PREFERENCES_PATH: String = "user://__gamepad_chord_runtime_test.json"

const ACTION_ROLL: StringName = &"__chord_test_roll"
const ACTION_ALT: StringName = &"__chord_test_alt"
const ACTION_HOLD: StringName = &"__chord_test_hold"
const ACTION_UI: StringName = &"ui_chord_test_probe"


## Consumes raw gamepad events like a modal screen does. The runtime never sees
## the release through _unhandled_input, which used to leave its action pressed.
class InputConsumer extends Node:
	var active := false

	func _input(event: InputEvent) -> void:
		if active and (event is InputEventJoypadButton or event is InputEventJoypadMotion):
			get_viewport().set_input_as_handled()

var _checks: int = 0
var _failures: int = 0
var _preferences: PlayerPreferences


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func():
		printerr("gamepad_chord_runtime_test timed out.")
		quit(1))
	InputBindings.restore_defaults()
	_register_actions()
	_check_injection_and_release()
	_check_two_pads_coalesce()
	_check_same_pad_only()
	_check_reset_paths()
	_check_capture_gate()
	_check_keyboard_press_survives()
	_check_input_pipeline()
	await _check_modal_release_recovery()
	await _check_modal_axis_release_recovery()
	_check_policy_and_round_trip()
	_check_preferences_reset_paths()
	_cleanup()
	print("Gamepad chord runtime: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


# --- Runtime suites ----------------------------------------------------------

func _check_injection_and_release() -> void:
	_reset_action_state()
	var runtime := _runtime_for(_roll_config())
	_expect(not Input.is_action_pressed(ACTION_ROLL), "The action starts released")

	var started: Array = runtime.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	_expect(started.is_empty() and not Input.is_action_pressed(ACTION_ROLL),
		"Holding the modifier only starts the chord")
	_expect(runtime.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true)).is_empty(),
		"A duplicate modifier press is consumed once")

	var pressed: Array = runtime.feed(_button(JOY_BUTTON_MISC1, true))
	_expect(_phases(pressed) == "pressed" and Input.is_action_pressed(ACTION_ROLL),
		"The final trigger injects the InputMap action")
	_expect(runtime.feed(_button(JOY_BUTTON_MISC1, true)).is_empty(),
		"A held trigger does not repeat the action press")

	var released: Array = runtime.feed(_button(JOY_BUTTON_MISC1, false))
	_expect(_phases(released) == "released" and not Input.is_action_pressed(ACTION_ROLL),
		"Releasing the final trigger releases the InputMap action")

	runtime.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	var cancelled: Array = runtime.feed(_button(JOY_BUTTON_LEFT_SHOULDER, false))
	_expect(cancelled.is_empty() and not Input.is_action_pressed(ACTION_ROLL),
		"Cancelling a pending chord changes no InputMap action")


func _check_two_pads_coalesce() -> void:
	_reset_action_state()
	var runtime := _runtime_for(_roll_config())
	_press_roll(runtime, 0)
	_expect(Input.is_action_pressed(ACTION_ROLL), "Pad 0 holds the injected action")

	runtime.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true, 1))
	var duplicate: Array = runtime.feed(_button(JOY_BUTTON_MISC1, true, 1))
	_expect(duplicate.is_empty() and Input.is_action_pressed(ACTION_ROLL),
		"Pad 1 completing the same chord injects no duplicate transition")

	runtime.feed(_button(JOY_BUTTON_MISC1, false, 0))
	_expect(Input.is_action_pressed(ACTION_ROLL),
		"Releasing one holder keeps the action pressed for the other pad")

	runtime.feed(_button(JOY_BUTTON_MISC1, false, 1))
	_expect(not Input.is_action_pressed(ACTION_ROLL),
		"Releasing the last holder releases the action once")


func _check_same_pad_only() -> void:
	_reset_action_state()
	var runtime := _runtime_for(_roll_config())
	runtime.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true, 0))
	_expect(runtime.feed(_button(JOY_BUTTON_MISC1, true, 1)).is_empty(),
		"A trigger on another pad cannot complete the chord")
	_expect(not Input.is_action_pressed(ACTION_ROLL), "The cross-pad trigger injects nothing")
	_expect(_phases(runtime.feed(_button(JOY_BUTTON_MISC1, true, 0))) == "pressed",
		"The pad that started the chord can complete it")


func _check_reset_paths() -> void:
	_reset_action_state()
	var runtime := _runtime_for(_roll_config())
	_press_roll(runtime, 0)
	_press_roll(runtime, 1)
	runtime.reset(0)
	_expect(Input.is_action_pressed(ACTION_ROLL), "reset(0) keeps the action held by pad 1")
	runtime.reset()
	_expect(not Input.is_action_pressed(ACTION_ROLL), "reset() releases the last holder")

	_press_roll(runtime, 0)
	_expect(runtime.configure(_roll_config()).is_empty() and not Input.is_action_pressed(ACTION_ROLL),
		"Reconfiguring releases a chord held under the previous configuration")

	var pending := _runtime_for(_roll_config())
	pending.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	pending.reset()
	pending.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	_expect(_phases(pending.feed(_button(JOY_BUTTON_MISC1, true))) == "pressed",
		"reset() forgets a pending modifier so the chord can restart")


func _check_capture_gate() -> void:
	_reset_action_state()
	var runtime := _runtime_for(_roll_config())
	runtime.set_capture_active(true)
	runtime.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	_expect(runtime.feed(_button(JOY_BUTTON_MISC1, true)).is_empty()
		and not Input.is_action_pressed(ACTION_ROLL),
		"Capture mode ignores the raw chord presses")

	runtime.set_capture_active(false)
	runtime.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	_expect(_phases(runtime.feed(_button(JOY_BUTTON_MISC1, true))) == "pressed",
		"The chord works again after leaving capture mode")

	runtime.set_capture_active(true)
	_expect(not Input.is_action_pressed(ACTION_ROLL),
		"Entering capture mode releases a chord held during play")
	_expect(runtime.is_capture_active(), "The capture mode is observable")


func _check_keyboard_press_survives() -> void:
	_reset_action_state()
	var runtime := _runtime_for({ACTION_HOLD: _roll_chord()})
	Input.parse_input_event(_key(KEY_SPACE, true))
	Input.flush_buffered_events()
	_expect(Input.is_action_pressed(ACTION_HOLD), "Physical Space presses the test action")

	_press_roll(runtime, 0)
	runtime.feed(_button(JOY_BUTTON_MISC1, false))
	_expect(Input.is_action_pressed(ACTION_HOLD),
		"A synthetic chord release keeps the still-held keyboard Space pressed")

	Input.parse_input_event(_key(KEY_SPACE, false))
	Input.flush_buffered_events()
	_expect(not Input.is_action_pressed(ACTION_HOLD), "Releasing Space ends the hold")


# --- Preferences suites ------------------------------------------------------

func _check_input_pipeline() -> void:
	_prepare_preferences()
	_preferences.set_chord(ACTION_ROLL, _roll_chord())
	Input.parse_input_event(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	Input.flush_buffered_events()
	Input.parse_input_event(_button(JOY_BUTTON_MISC1, true))
	Input.flush_buffered_events()
	_expect(Input.is_action_pressed(ACTION_ROLL),
		"A raw pad event dispatched by the engine reaches the chord runtime")
	Input.parse_input_event(_button(JOY_BUTTON_MISC1, false))
	Input.flush_buffered_events()
	_expect(not Input.is_action_pressed(ACTION_ROLL),
		"A raw trigger release dispatched by the engine releases the chord")


## A modal consumes raw gamepad events before _unhandled_input, so the release
## of a synthesized action would never reach the resolver. The runtime must
## recover that release from the device state without acting on presses a modal
## swallowed.
func _check_modal_release_recovery() -> void:
	_prepare_preferences()
	_preferences.set_chord(ACTION_ROLL, _roll_chord())
	var consumer := InputConsumer.new()
	root.add_child(consumer)

	_dispatch(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	_dispatch(_button(JOY_BUTTON_MISC1, true))
	_expect(Input.is_action_pressed(ACTION_ROLL), "The chord is held before the modal opens")
	await _settle_frames(2)
	_expect(Input.is_action_pressed(ACTION_ROLL),
		"Polling never releases a trigger the player still holds")
	consumer.active = true
	_dispatch(_button(JOY_BUTTON_MISC1, false))
	_expect(Input.is_action_pressed(ACTION_ROLL),
		"A consuming modal reproduces the stuck synthetic action")
	await _settle_frames(2)
	_expect(not Input.is_action_pressed(ACTION_ROLL),
		"The raw device state releases the stuck action after a consumed release")

	consumer.active = false
	_dispatch(_button(JOY_BUTTON_LEFT_SHOULDER, false))
	_dispatch(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	consumer.active = true
	_dispatch(_button(JOY_BUTTON_LEFT_SHOULDER, false))
	await _settle_frames(2)
	consumer.active = false
	_dispatch(_button(JOY_BUTTON_MISC1, true))
	_expect(not Input.is_action_pressed(ACTION_ROLL),
		"A consumed modifier release cannot leave a stale pending chord")
	_dispatch(_button(JOY_BUTTON_MISC1, false))
	await _settle_frames(1)

	consumer.active = true
	_dispatch(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	_dispatch(_button(JOY_BUTTON_MISC1, true))
	await _settle_frames(2)
	_expect(not Input.is_action_pressed(ACTION_ROLL),
		"Presses swallowed by a modal never complete a chord")
	_dispatch(_button(JOY_BUTTON_MISC1, false))
	_dispatch(_button(JOY_BUTTON_LEFT_SHOULDER, false))
	await _settle_frames(1)
	consumer.active = false
	consumer.queue_free()


## The same recovery must handle an analogue trigger, where the release is a
## zero axis event and the poll reads get_joy_axis() instead of a button state.
func _check_modal_axis_release_recovery() -> void:
	_prepare_preferences()
	var chord := [
		{"pad_button": JOY_BUTTON_LEFT_SHOULDER},
		{"pad_axis": JOY_AXIS_TRIGGER_RIGHT, "pad_value": 1.0},
	]
	_expect(_preferences.set_chord(ACTION_ALT, chord, true).ok,
		"The axis chord is configured with an explicit trigger overlap")
	var consumer := InputConsumer.new()
	root.add_child(consumer)

	_dispatch(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	_dispatch(_motion(JOY_AXIS_TRIGGER_RIGHT, 0.9))
	_expect(Input.is_action_pressed(ACTION_ALT), "The analogue chord presses its action")
	consumer.active = true
	_dispatch(_motion(JOY_AXIS_TRIGGER_RIGHT, 0.0))
	_expect(Input.is_action_pressed(ACTION_ALT),
		"A consuming modal reproduces the stuck analogue action")
	await _settle_frames(2)
	_expect(not Input.is_action_pressed(ACTION_ALT),
		"The raw axis state releases the stuck analogue action")

	consumer.active = false
	_dispatch(_button(JOY_BUTTON_LEFT_SHOULDER, false))
	await _settle_frames(1)
	consumer.queue_free()


func _check_policy_and_round_trip() -> void:
	_prepare_preferences()
	var stored: Dictionary = _preferences.set_chord(ACTION_ROLL, _roll_chord())
	_expect(stored.ok and stored.saved, "A chord free of simple-bind conflicts is saved")
	_expect(_same_roll(_preferences.chord_for(ACTION_ROLL)), "The saved chord reads back normalized")
	_expect(_preferences.chord_actions().has(ACTION_ROLL), "The action is listed as configured")

	var persisted := JsonFile.read_versioned(PREFERENCES_PATH, PlayerPreferences.FORMAT_VERSION, "test")
	_expect(_stores_action(persisted, ACTION_ROLL),
		"The chord is persisted under the chords or gestures section")

	_preferences._values = PlayerPreferences.DEFAULTS.duplicate(true)
	_preferences._load()
	_expect(_same_roll(_preferences.chord_for(ACTION_ROLL)),
		"A reload restores the chord instead of a default")
	_preferences._unhandled_input(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	_preferences._unhandled_input(_button(JOY_BUTTON_MISC1, true))
	_expect(Input.is_action_pressed(ACTION_ROLL), "A reloaded chord drives its InputMap action")
	_preferences.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_expect(not Input.is_action_pressed(ACTION_ROLL), "Losing focus releases the chord")

	var conflict: Dictionary = _preferences.set_chord(
		ACTION_ROLL, [{"pad_button": JOY_BUTTON_A}])
	_expect(not conflict.ok and _has_conflict(conflict, &"jump"),
		"A trigger already bound to jump is reported as a conflict")
	_expect(conflict.saved == false and _same_roll(_preferences.chord_for(ACTION_ROLL)),
		"A rejected conflict applies nothing")

	var accepted: Dictionary = _preferences.set_chord(
		ACTION_ROLL, [{"pad_button": JOY_BUTTON_A}], true)
	_expect(accepted.ok and accepted.saved, "An explicit overlap resolution saves the chord")
	var jump := InputBindings.primary_event(&"jump", InputBindings.Device.GAMEPAD)
	_expect(jump is InputEventJoypadButton and jump.button_index == JOY_BUTTON_A,
		"Resolving a trigger overlap never displaces the simple binding")
	_expect(_preferences.clear_chord(ACTION_ROLL).ok, "The conflicting chord can be cleared")

	var own_trigger: Dictionary = _preferences.set_chord(&"jump", [
		{"pad_button": JOY_BUTTON_LEFT_SHOULDER}, {"pad_button": JOY_BUTTON_A}])
	_expect(own_trigger.ok, "A trigger already bound to the chord's own action is not a conflict")
	_preferences.clear_chord(&"jump")

	_preferences.set_chord(ACTION_ROLL, _roll_chord())
	var duplicate: Dictionary = _preferences.set_chord(ACTION_ALT, _roll_chord())
	_expect(not duplicate.ok and not duplicate.errors.is_empty()
		and _preferences.chord_for(ACTION_ALT).is_empty(),
		"A chord sequence cannot be assigned to two actions")

	var ui_chord := [
		{"pad_button": JOY_BUTTON_RIGHT_SHOULDER}, {"pad_button": JOY_BUTTON_MISC1}]
	var ui_result: Dictionary = _preferences.set_chord(ACTION_ALT, ui_chord)
	_expect(ui_result.ok, "A ui_* simple binding is not a gameplay trigger conflict")
	_expect(not _preferences.set_chord(&"__missing_action", _roll_chord()).ok,
		"An unknown InputMap action is rejected")
	_expect(not _preferences.set_chord(ACTION_ALT, [{"pad_button": -1}]).ok,
		"An invalid primitive is rejected")
	_preferences.clear_chord(ACTION_ALT)

	var broken := JsonFile.write_atomic(PREFERENCES_PATH, {
		"version": PlayerPreferences.FORMAT_VERSION,
		"chords": {
			String(ACTION_ROLL): _roll_chord(),
			String(ACTION_ALT): [{"pad_button": 999}],
			"__removed_action": [{"pad_button": JOY_BUTTON_A}],
		},
	})
	_expect(broken == OK, "A hand-edited chord file can be written")
	_preferences._values = PlayerPreferences.DEFAULTS.duplicate(true)
	_preferences._load()
	_expect(_same_roll(_preferences.chord_for(ACTION_ROLL))
		and _preferences.chord_for(ACTION_ALT).is_empty(),
		"Loading keeps every valid chord and drops malformed or unknown entries")


func _check_preferences_reset_paths() -> void:
	_prepare_preferences()
	_preferences.set_chord(ACTION_ROLL, _roll_chord())
	_preferences.begin_chord_capture()
	_preferences._unhandled_input(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	_preferences._unhandled_input(_button(JOY_BUTTON_MISC1, true))
	_expect(not Input.is_action_pressed(ACTION_ROLL),
		"The preferences capture mode suppresses chord interaction")
	_preferences.end_chord_capture()

	_preferences._unhandled_input(_button(JOY_BUTTON_MISC1, false))
	_preferences._unhandled_input(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	_preferences._unhandled_input(_button(JOY_BUTTON_MISC1, true))
	_expect(Input.is_action_pressed(ACTION_ROLL), "The chord fires after the capture ends")

	_preferences.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_expect(not Input.is_action_pressed(ACTION_ROLL), "Focus loss releases a held chord")

	_preferences._unhandled_input(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	_preferences._unhandled_input(_button(JOY_BUTTON_MISC1, true))
	_expect(Input.joy_connection_changed.is_connected(_preferences._on_joy_connection_changed),
		"The preferences owner listens for pad connections")
	Input.joy_connection_changed.emit(0, false)
	_expect(not Input.is_action_pressed(ACTION_ROLL), "Disconnecting the pad releases its chord")

	_preferences._unhandled_input(_button(JOY_BUTTON_LEFT_SHOULDER, true))
	_preferences._unhandled_input(_button(JOY_BUTTON_MISC1, true))
	var replaced := _preferences.set_chord(ACTION_ROLL, [
		{"pad_button": JOY_BUTTON_RIGHT_SHOULDER}, {"pad_button": JOY_BUTTON_MISC1}])
	_expect(replaced.ok and not Input.is_action_pressed(ACTION_ROLL),
		"Reconfiguring a held chord releases its previous press")

	_preferences.set_chord(ACTION_ROLL, _roll_chord())
	_preferences.reset_gamepad()
	_expect(_preferences.chord_for(ACTION_ROLL).is_empty()
		and _preferences.chord_actions().is_empty(),
		"Resetting the gamepad settings clears the chords")
	_expect(InputBindings.primary_event(&"jump", InputBindings.Device.GAMEPAD) is InputEventJoypadButton,
		"The gamepad reset restores simple bindings")


# --- Helpers -----------------------------------------------------------------

func _register_actions() -> void:
	_erase_actions()
	for action: StringName in [ACTION_ROLL, ACTION_ALT, ACTION_HOLD]:
		InputMap.add_action(action)
	InputMap.add_action(ACTION_UI)
	InputMap.action_add_event(ACTION_HOLD, _key(KEY_SPACE, true))
	InputMap.action_add_event(ACTION_UI, _button(JOY_BUTTON_MISC1, true))


func _erase_actions() -> void:
	for action: StringName in [ACTION_ROLL, ACTION_ALT, ACTION_HOLD, ACTION_UI]:
		if InputMap.has_action(action):
			InputMap.erase_action(action)


func _prepare_preferences() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFERENCES_PATH))
	_preferences = root.get_node("Preferences") as PlayerPreferences
	_preferences.path = PREFERENCES_PATH
	_preferences.reset_chords()
	_reset_action_state()


func _cleanup() -> void:
	if _preferences != null:
		_preferences.end_chord_capture()
		_preferences.reset_chords()
	_erase_actions()
	InputBindings.restore_defaults()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFERENCES_PATH))


func _runtime_for(combos: Dictionary) -> GamepadChordRuntime:
	var runtime := GamepadChordRuntime.new()
	var errors := runtime.configure(combos)
	_expect(errors.is_empty(), "The test chord configuration is valid")
	return runtime


func _roll_config() -> Dictionary:
	return {ACTION_ROLL: _roll_chord()}


func _roll_chord() -> Array:
	return [
		{"pad_button": JOY_BUTTON_LEFT_SHOULDER},
		{"pad_button": JOY_BUTTON_MISC1},
	]


func _press_roll(runtime: GamepadChordRuntime, device: int) -> void:
	runtime.feed(_button(JOY_BUTTON_LEFT_SHOULDER, true, device))
	runtime.feed(_button(JOY_BUTTON_MISC1, true, device))


func _reset_action_state() -> void:
	for action: StringName in [ACTION_ROLL, ACTION_ALT, ACTION_HOLD]:
		Input.action_release(action)


func _same_roll(sequence: Array) -> bool:
	if sequence.size() != 2:
		return false
	return int(sequence[0].get("pad_button", -1)) == JOY_BUTTON_LEFT_SHOULDER \
		and int(sequence[1].get("pad_button", -1)) == JOY_BUTTON_MISC1


func _has_conflict(result: Dictionary, action: StringName) -> bool:
	for conflict: Dictionary in result.get("conflicts", []):
		if StringName(conflict.get("action", &"")) == action:
			return true
	return false


## The preferences layer owns the storage section name; accepting either keeps
## this runtime test decoupled from the chord-to-gesture migration.
func _stores_action(persisted: Dictionary, action: StringName) -> bool:
	for section: String in ["chords", "gestures"]:
		var stored: Variant = persisted.get(section, {})
		if stored is Dictionary and (stored as Dictionary).has(String(action)):
			return true
	return false


func _phases(transitions: Array) -> String:
	var phases := PackedStringArray()
	for transition: Dictionary in transitions:
		phases.append(String(transition.phase))
	return ",".join(phases)


func _button(index: JoyButton, pressed: bool, device: int = 0) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = pressed
	event.device = device
	return event


func _motion(axis: JoyAxis, value: float, device: int = 0) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	event.device = device
	return event


func _dispatch(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _settle_frames(count: int) -> void:
	for frame in count:
		await process_frame


func _key(keycode: Key, pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = pressed
	return event


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		printerr("FAIL: ", label)
	return condition
