extends SceneTree

## Player preferences: ownership split from the F1 calibration, migration,
## application to every local avatar, transactional display and validation.

const PREFERENCES_PATH: String = "user://__preferences_suite.json"
const MOVEMENT_PATH: String = "user://__preferences_suite_movement.json"
const PLAYER_SCENE: String = "res://player/fps_player.tscn"

var _failures: int = 0
var _checks: int = 0
var _preferences: PlayerPreferences


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func():
		push_error("Preferences test timed out.")
		quit(1))
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, MOVEMENT_PATH)
	_preferences = root.get_node("Preferences") as PlayerPreferences
	_preferences.path = PREFERENCES_PATH
	_clean()
	_check_migration_from_calibration()
	await _check_applies_to_network_avatar()
	_check_mobility_preferences()
	_check_rejects_invalid_values()
	_check_gesture_persistence_and_migration()
	_check_unique_gesture_assignment()
	await _check_display_is_transactional()
	await _check_slider_saves_are_debounced()
	await _check_every_setting_has_an_effect()
	_clean()
	print("Preferences: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _clean() -> void:
	for path in [PREFERENCES_PATH, MOVEMENT_PATH]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _write_json(path: String, payload: Dictionary) -> void:
	JsonFile.write_atomic(path, payload)


func _reload() -> void:
	_preferences._values = PlayerPreferences.DEFAULTS.duplicate(true)
	_preferences._load()


func _check_migration_from_calibration() -> void:
	MovementSettingsStore.new().save_settings(
		{&"mouse_sensitivity": 0.31, &"base_fov": 88.0, &"walk_speed": 5.0}, {}, &"")
	_write_json(PREFERENCES_PATH, {"version": 2, "audio": {"Master": 0.4}})
	_reload()
	_expect(is_equal_approx(_preferences.get_value(&"view", &"mouse_sensitivity"), 0.31)
		and is_equal_approx(_preferences.get_value(&"view", &"base_fov"), 88.0)
		and is_equal_approx(_preferences.get_value(&"audio", &"Master"), 0.4),
		"A v2 file adopts sensitivity and FOV from the old calibration without losing audio")
	_preferences.save()
	var saved := JsonFile.read_versioned(PREFERENCES_PATH, PlayerPreferences.FORMAT_VERSION, "test")
	_expect(int(saved.get("version", 0)) == PlayerPreferences.FORMAT_VERSION and is_equal_approx(float(saved["view"]["base_fov"]), 88.0),
		"The migrated values are saved in the current format")
	MovementSettingsStore.new().save_settings({&"mouse_sensitivity": 0.05}, {}, &"")
	_reload()
	_expect(is_equal_approx(_preferences.get_value(&"view", &"mouse_sensitivity"), 0.31),
		"Once in format 3, a stale calibration value never overrides the preference")
	_preferences.set_value(&"view", &"mouse_sensitivity", 0.12)
	_preferences.set_value(&"view", &"base_fov", 75.0)


## The multiplayer session builds its local input by code (host and client
## alike), so it must receive the preferences like the solo lab player.
func _check_applies_to_network_avatar() -> void:
	_preferences.set_value(&"view", &"mouse_sensitivity", 0.27)
	_preferences.set_value(&"view", &"ads_sensitivity", 0.6)
	_preferences.set_value(&"view", &"base_fov", 90.0)
	var body := (load(PLAYER_SCENE) as PackedScene).instantiate() as FpsController
	root.add_child(body)
	var controls := LocalFpsInput.new()
	controls.name = "LocalInput"
	controls.network_input = true
	body.add_child(controls)
	await process_frame
	var camera := body.get_node("ViewPivot/FirstPersonCamera") as FpsCameraEffects
	_expect(is_equal_approx(controls.mouse_sensitivity, 0.27) and is_equal_approx(controls.ads_sensitivity, 0.6)
		and is_equal_approx(camera.base_fov, 90.0), "A code-built network avatar receives the view preferences")
	body.respawned.emit()
	await process_frame
	_expect(is_equal_approx(camera.base_fov, 90.0) and is_equal_approx(controls.mouse_sensitivity, 0.27),
		"Respawn keeps the view preferences")
	_preferences.set_value(&"view", &"base_fov", 70.0)
	_expect(is_equal_approx(camera.base_fov, 70.0), "A preference change reaches the avatar live")
	_expect(camera.immersive_roll_enabled, "Immersive roll defaults to enabled")
	_preferences.set_value(&"view", &"immersive_roll", false)
	_expect(not camera.immersive_roll_enabled, "Comfort preference reaches camera live")
	_preferences.set_value(&"view", &"immersive_roll", true)
	body.queue_free()
	for key: StringName in [&"mouse_sensitivity", &"ads_sensitivity", &"base_fov"]:
		_preferences.set_value(&"view", key, PlayerPreferences.DEFAULTS[&"view"][key])


func _check_mobility_preferences() -> void:
	_preferences.set_value(&"view", &"lean_auto_enabled", true)
	_preferences.set_value(&"view", &"lean_auto_condition", &"always")
	_preferences.set_value(&"view", &"lean_auto_direction", &"smart")
	_preferences.set_value(&"view", &"lean_auto_distance", 20.0)
	_preferences.set_value(&"view", &"lean_long_press", 0.4)
	_preferences.save()
	_reload()
	_expect(_preferences.get_value(&"view", &"lean_auto_enabled") and _preferences.get_value(&"view", &"lean_auto_condition") == &"always" and _preferences.get_value(&"view", &"lean_auto_direction") == &"smart", "Automatic lean choices persist through restart")
	_expect(is_equal_approx(_preferences.get_value(&"view", &"lean_auto_distance"), 1.2) and is_equal_approx(_preferences.get_value(&"view", &"lean_long_press"), 0.4), "Lean distance is clamped and hold duration is persisted")
	for key: StringName in [&"lean_auto_enabled", &"lean_auto_condition", &"lean_auto_direction", &"lean_auto_distance", &"lean_long_press"]:
		_preferences.set_value(&"view", key, PlayerPreferences.DEFAULTS[&"view"][key])


func _check_rejects_invalid_values() -> void:
	for value: Variant in [NAN, INF, -INF, "loud", [1.0], {}, null]:
		_preferences.set_value(&"audio", &"Master", value)
		_expect(is_equal_approx(_preferences.get_value(&"audio", &"Master"), 0.8),
			"Master volume rejects %s" % var_to_str(value))
		_preferences.set_value(&"view", &"base_fov", value)
		_expect(is_equal_approx(_preferences.get_value(&"view", &"base_fov"), 75.0),
			"Field of view rejects %s" % var_to_str(value))
	_preferences.set_value(&"view", &"base_fov", 500.0)
	_expect(is_equal_approx(_preferences.get_value(&"view", &"base_fov"), 110.0), "Field of view is clamped")
	_preferences.set_value(&"view", &"base_fov", 75.0)
	_write_json(PREFERENCES_PATH, {"version": 3,
		"display": {"render_scale": "big", "resolution": ["a", {}], "max_fps": [60], "window_mode": 7, "msaa": "x"},
		"audio": {"Master": [0.3], "Effects": "quiet"},
		"controls": {"invert_y": "yes"},
		"view": {"mouse_sensitivity": {}, "camera_view": 3, "ads_sensitivity": null},
		"gamepad": {"curve": "steep", "look_speed_hip": [1], "invert_x": 4}})
	_reload()
	var defaults := PlayerPreferences.DEFAULTS
	var intact := true
	for section: StringName in defaults:
		for key: StringName in defaults[section]:
			intact = intact and _preferences.get_value(section, key) == defaults[section][key]
	_expect(intact, "A hand-edited file with wrong types falls back to every default")
	_expect(is_equal_approx(_preferences.gamepad.get_value(&"curve"), GamepadSettings.DEFAULTS[&"curve"])
		and _preferences.gamepad.get_value(&"invert_x") == GamepadSettings.DEFAULTS[&"invert_x"],
		"Gamepad values with wrong types fall back to their defaults")
	_clean()
	_reload()


## Gestures are the v5 replacement of the chord arrays: the legacy section
## migrates to combo gestures, timed kinds persist, and a hand-edited file keeps
## every entry it can still validate.
func _check_gesture_persistence_and_migration() -> void:
	var chord := [
		{"pad_button": int(JOY_BUTTON_LEFT_SHOULDER)},
		{"pad_button": int(JOY_BUTTON_A)},
	]
	_write_json(PREFERENCES_PATH, {"version": 4, "chords": {
		"jump": chord, "reload": [{"pad_button": int(JOY_BUTTON_Y)}]}})
	_reload()
	var migrated := _preferences.gesture_for(&"jump")
	_expect(String(migrated.get("kind", "")) == PlayerPreferences.GESTURE_KIND_COMBO
		and GamepadChords.sequence_equal(migrated.get("sequence", []), chord),
		"A legacy chords array migrates to a combo gesture")
	_expect(_preferences.chord_for(&"jump").size() == 2
		and _preferences.chord_actions().has(&"jump"),
		"The legacy chord accessors still read the migrated combo")
	_expect(InputBindings.primary_event(&"jump", InputBindings.Device.GAMEPAD) == null
		and InputBindings.primary_event(&"jump", InputBindings.Device.KEYBOARD_MOUSE) != null,
		"A migrated gesture clears the action's simple gamepad binding and keeps the keyboard")

	var long_gesture := {"kind": PlayerPreferences.GESTURE_KIND_LONG,
		"source": {"pad_button": int(JOY_BUTTON_X)}, "hold": PlayerPreferences.GESTURE_LONG_HOLD}
	_expect(bool(_preferences.set_gesture(&"interact", long_gesture).get("ok", false)),
		"A long press gesture is accepted")
	var stored_long := _preferences.gesture_for(&"interact")
	_expect(String(stored_long.get("kind", "")) == PlayerPreferences.GESTURE_KIND_LONG
		and is_equal_approx(float(stored_long.get("hold", 0.0)), PlayerPreferences.GESTURE_LONG_HOLD)
		and GamepadChords.primitive_equal(stored_long.get("source", {}), long_gesture["source"]),
		"The long press keeps its source and hold duration")

	var double_gesture := {"kind": PlayerPreferences.GESTURE_KIND_DOUBLE,
		"source": {"pad_button": int(JOY_BUTTON_Y)}, "window": PlayerPreferences.GESTURE_DOUBLE_WINDOW}
	_expect(bool(_preferences.set_gesture(&"reload", double_gesture).get("ok", false)),
		"A double press gesture replaces the migrated combo of the same action")
	var stored_double := _preferences.gesture_for(&"reload")
	_expect(String(stored_double.get("kind", "")) == PlayerPreferences.GESTURE_KIND_DOUBLE
		and is_equal_approx(float(stored_double.get("window", 0.0)), PlayerPreferences.GESTURE_DOUBLE_WINDOW),
		"The double press keeps its source and window")
	_expect(_preferences.chord_for(&"reload").is_empty(),
		"A timed gesture is invisible to the legacy chord accessor")

	for invalid: Dictionary in [{}, {"kind": "teleport", "source": {"pad_button": int(JOY_BUTTON_A)}},
			{"kind": PlayerPreferences.GESTURE_KIND_COMBO, "sequence": []},
			{"kind": PlayerPreferences.GESTURE_KIND_COMBO, "sequence": [{"pad_button": 999}]},
			{"kind": PlayerPreferences.GESTURE_KIND_LONG, "source": {}}]:
		_expect(not bool(_preferences.set_gesture(&"jump", invalid).get("ok", false)),
			"An invalid gesture is refused: %s" % var_to_str(invalid))
	_expect(GamepadChords.gesture_equal(_preferences.gesture_for(&"jump"), migrated),
		"A refused gesture never replaces the stored one")

	var duplicate := _preferences.set_gesture(&"jump", long_gesture)
	_expect(not bool(duplicate.get("ok", false))
		and bool(duplicate.get("errors", []).size() > 0),
		"A gesture already owned by another action is refused")
	_expect(String(_preferences.gesture_for(&"interact").get("kind", "")) == PlayerPreferences.GESTURE_KIND_LONG,
		"The refused duplicate does not displace the first action")

	_preferences.save()
	var saved := JsonFile.read_versioned(PREFERENCES_PATH, PlayerPreferences.FORMAT_VERSION, "test")
	_expect(int(saved.get("version", 0)) == PlayerPreferences.FORMAT_VERSION
		and saved.has("gestures") and not saved.has("chords"),
		"Format 5 writes the gestures section and drops the legacy chords key")
	var saved_gestures: Dictionary = saved.get("gestures", {})
	_expect(String(saved_gestures.get("jump", {}).get("kind", "")) == PlayerPreferences.GESTURE_KIND_COMBO
		and String(saved_gestures.get("interact", {}).get("kind", "")) == PlayerPreferences.GESTURE_KIND_LONG
		and String(saved_gestures.get("reload", {}).get("kind", "")) == PlayerPreferences.GESTURE_KIND_DOUBLE,
		"The saved gestures keep their kind through a JSON round-trip")
	_reload()
	_expect(GamepadChords.gesture_equal(_preferences.gesture_for(&"interact"), long_gesture)
		and String(_preferences.gesture_for(&"reload").get("kind", "")) == PlayerPreferences.GESTURE_KIND_DOUBLE,
		"The gestures survive a restart")

	_write_json(PREFERENCES_PATH, {"version": PlayerPreferences.FORMAT_VERSION, "gestures": {
		"jump": {"kind": PlayerPreferences.GESTURE_KIND_LONG,
			"source": {"pad_button": int(JOY_BUTTON_X)}, "hold": PlayerPreferences.GESTURE_LONG_HOLD},
		"reload": {"kind": "teleport", "source": {"pad_button": int(JOY_BUTTON_Y)}},
		"interact": {"kind": PlayerPreferences.GESTURE_KIND_COMBO, "sequence": []},
		"not_an_action": {"pad_button": int(JOY_BUTTON_A)},
	}})
	_reload()
	_expect(String(_preferences.gesture_for(&"jump").get("kind", "")) == PlayerPreferences.GESTURE_KIND_LONG
		and _preferences.gesture_for(&"reload").is_empty()
		and _preferences.gesture_for(&"interact").is_empty(),
		"A hand-edited file keeps every gesture it can validate and drops the others")
	_expect(not _preferences.gesture_actions().has(&"not_an_action"),
		"A stored gesture for an unknown action is dropped")

	_write_json(PREFERENCES_PATH, {"version": PlayerPreferences.FORMAT_VERSION,
		"gestures": {"jump": {"kind": PlayerPreferences.GESTURE_KIND_COMBO,
			"sequence": [{"pad_button": int(JOY_BUTTON_LEFT_SHOULDER)},
				{"pad_button": int(JOY_BUTTON_A)}]}},
		"bindings": {"keyboard_mouse": {}, "gamepad": {
			"jump": [{"pad_button": int(JOY_BUTTON_A)}]}}})
	_reload()
	_expect(String(_preferences.gesture_for(&"jump").get("kind", "")) == PlayerPreferences.GESTURE_KIND_COMBO
		and InputBindings.primary_event(&"jump", InputBindings.Device.GAMEPAD) == null,
		"A stored gesture wins over a stale simple gamepad binding in the same file")

	_expect(bool(_preferences.reset_gestures().get("ok", false))
		and _preferences.gesture_actions().is_empty(),
		"Resetting the gestures clears every action")
	_expect(bool(_preferences.set_gesture(&"jump", long_gesture).get("ok", false)),
		"A gesture is assigned before the gamepad reset")
	_preferences.reset_gamepad()
	_expect(_preferences.gesture_actions().is_empty()
		and InputBindings.primary_event(&"jump", InputBindings.Device.GAMEPAD) != null,
		"Resetting the gamepad clears the gestures and restores the simple bindings")
	_clean()
	_reload()


## A gesture is THE assignment of its action: setting one clears the action's
## simple gamepad binding, and binding the action to a pad button clears its
## gesture. Keyboard and mouse bindings never take part in that swap.
func _check_unique_gesture_assignment() -> void:
	_preferences.reset_gamepad()
	_preferences.reset_controls()
	var combo := {"kind": PlayerPreferences.GESTURE_KIND_COMBO,
		"sequence": [{"pad_button": int(JOY_BUTTON_LEFT_SHOULDER)},
			{"pad_button": int(JOY_BUTTON_A)}]}
	_expect(bool(_preferences.set_gesture(&"jump", combo).get("ok", false))
		and InputBindings.primary_event(&"jump", InputBindings.Device.GAMEPAD) == null
		and InputBindings.primary_event(&"jump", InputBindings.Device.KEYBOARD_MOUSE) != null,
		"Setting a gesture clears the action's simple gamepad binding but keeps the keyboard")

	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_MISC1
	pad.pressed = true
	_preferences.rebind(&"jump", pad)
	_expect(_preferences.gesture_for(&"jump").is_empty()
		and InputBindings.primary_event(&"jump", InputBindings.Device.GAMEPAD) != null,
		"Assigning a simple gamepad binding clears the action's gesture")

	_expect(bool(_preferences.set_gesture(&"jump", combo).get("ok", false)),
		"A gesture is assigned before the keyboard rebind")
	var letter := InputEventKey.new()
	letter.physical_keycode = KEY_V
	letter.pressed = true
	_preferences.rebind(&"jump", letter)
	_expect(not _preferences.gesture_for(&"jump").is_empty(),
		"A keyboard rebind leaves the gamepad gesture in place")
	_expect(_preferences.clear_gesture(&"jump").get("ok", false)
		and _preferences.gesture_for(&"jump").is_empty()
		and InputBindings.primary_event(&"jump", InputBindings.Device.GAMEPAD) == null,
		"Clearing a gesture leaves the action unassigned instead of restoring the binding")

	_preferences.reset_gamepad()
	_expect(InputBindings.primary_event(&"jump", InputBindings.Device.GAMEPAD) != null,
		"Resetting the gamepad gives the action its simple binding back")
	var unassign := _preferences.unassign(&"jump")
	_expect(bool(unassign.get("ok", false))
		and _preferences.gesture_for(&"jump").is_empty()
		and InputBindings.primary_event(&"jump", InputBindings.Device.GAMEPAD) == null
		and InputBindings.primary_event(&"jump", InputBindings.Device.KEYBOARD_MOUSE) != null,
		"Non assignée clears the simple gamepad binding and keeps the keyboard")
	_expect(bool(_preferences.set_gesture(&"reload", combo).get("ok", false)),
		"A gesture is assigned to the second action before its clear")
	_expect(bool(_preferences.unassign(&"reload").get("ok", false))
		and _preferences.gesture_for(&"reload").is_empty()
		and InputBindings.primary_event(&"reload", InputBindings.Device.GAMEPAD) == null,
		"Non assignée clears the gesture and the binding of an assigned action")
	_preferences.reset_gamepad()
	_preferences.reset_controls()
	_clean()
	_reload()


func _saved_display(key: String) -> Variant:
	var saved := JsonFile.read_versioned(PREFERENCES_PATH, PlayerPreferences.FORMAT_VERSION, "test")
	var value: Variant = saved.get("display", {}).get(key)
	return Vector2i(int(value[0]), int(value[1])) if value is Array else value


func _check_display_is_transactional() -> void:
	_preferences.save()
	var fullscreen := InputEventAction.new()
	fullscreen.action = &"toggle_fullscreen"
	fullscreen.pressed = true
	Input.parse_input_event(fullscreen)
	await process_frame
	await process_frame
	_expect(_preferences.get_value(&"display", &"window_mode") == &"fullscreen"
		and _saved_display("window_mode") == "windowed", "F11 switches the session without persisting it")
	_preferences.set_value(&"audio", &"Effects", 0.3)
	_expect(_saved_display("window_mode") == "windowed",
		"Saving another preference never persists an unconfirmed display mode")
	Input.parse_input_event(fullscreen)
	await process_frame
	await process_frame
	_expect(_preferences.get_value(&"display", &"window_mode") == &"windowed", "F11 toggles back")

	var menu := SettingsMenu.new()
	root.add_child(menu)
	await process_frame
	menu._set_display_with_confirmation(&"resolution", Vector2i(1280, 720))
	_expect(_preferences.get_value(&"display", &"resolution") == Vector2i(1280, 720)
		and _saved_display("resolution") == Vector2i(1600, 900), "A menu display change is previewed, not saved")
	menu._revert_display()
	_expect(_preferences.get_value(&"display", &"resolution") == Vector2i(1600, 900)
		and _saved_display("resolution") == Vector2i(1600, 900), "Cancelling restores the previous resolution")
	menu._set_display_with_confirmation(&"resolution", Vector2i(1280, 720))
	menu._keep_display()
	_expect(_saved_display("resolution") == Vector2i(1280, 720), "Confirming persists the display change")
	menu.queue_free()
	_preferences.set_value(&"display", &"resolution", Vector2i(1600, 900))
	_preferences.set_value(&"audio", &"Effects", 1.0)


func _check_slider_saves_are_debounced() -> void:
	_preferences.save()
	var menu := SettingsMenu.new()
	root.add_child(menu)
	await process_frame
	var slider := _find_slider(menu, "Effets")
	if not _expect(slider != null, "The settings screen exposes an effects slider"):
		return
	for step in range(10):
		slider.value = 0.1 + step * 0.05
	var saved := JsonFile.read_versioned(PREFERENCES_PATH, PlayerPreferences.FORMAT_VERSION, "test")
	_expect(is_equal_approx(float(saved["audio"]["Effects"]), 1.0) and _preferences.has_pending_save()
		and is_equal_approx(_preferences.get_value(&"audio", &"Effects"), 0.55),
		"Dragging a slider applies live but defers the file write")
	await create_timer(PlayerPreferences.SAVE_DEBOUNCE_SECONDS + 0.2).timeout
	saved = JsonFile.read_versioned(PREFERENCES_PATH, PlayerPreferences.FORMAT_VERSION, "test")
	_expect(is_equal_approx(float(saved["audio"]["Effects"]), 0.55) and not _preferences.has_pending_save(),
		"The settled slider value is written once")
	slider.value = 0.25
	_preferences.flush_pending_save()
	saved = JsonFile.read_versioned(PREFERENCES_PATH, PlayerPreferences.FORMAT_VERSION, "test")
	_expect(is_equal_approx(float(saved["audio"]["Effects"]), 0.25), "A pending write is flushed on demand (quit)")
	menu.queue_free()
	_preferences.set_value(&"audio", &"Effects", 1.0)


## Each listed control was shown without any consumer: no audio player on the
## Interface and Music buses, no rumble call, no scoped zoom stage.
func _check_every_setting_has_an_effect() -> void:
	var menu := SettingsMenu.new()
	root.add_child(menu)
	await process_frame
	for title in ["Interface", "Musique", "Vibration", "Vitesse de visée · lunette"]:
		_expect(_find_slider(menu, title) == null, "No inert « %s » slider is offered" % title)
	_expect(_find_slider(menu, "Effets") != null and _find_slider(menu, "Volume général") != null,
		"The volumes with real consumers stay available")
	menu.queue_free()


func _find_slider(menu: Node, title: String) -> HSlider:
	for label: Node in menu.find_children("*", "Label", true, false):
		if (label as Label).text == title:
			return label.get_parent().find_children("*", "HSlider", true, false).front() \
				if not label.get_parent().find_children("*", "HSlider", true, false).is_empty() else null
	return null


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + label)
	else:
		print("PASS: ", label)
	return condition
