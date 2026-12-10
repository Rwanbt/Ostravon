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
