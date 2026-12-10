extends SceneTree

const PREFERENCES_PATH: String = "user://__preferences_test.json"
const MOVEMENT_PATH: String = "user://__settings_menu_movement.json"
const MAIN_MENU: String = "res://ui/menus/main_menu.tscn"

var _failures: int = 0
var _checks: int = 0
var _preferences: PlayerPreferences


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(60.0).timeout.connect(func():
		push_error("Settings menu test timed out.")
		quit(1))
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, MOVEMENT_PATH)
	for path in [PREFERENCES_PATH, MOVEMENT_PATH]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_preferences = root.get_node_or_null("Preferences") as PlayerPreferences
	if not _expect(_preferences != null, "Preferences autoload is registered"):
		quit(1)
		return
	_preferences.path = PREFERENCES_PATH
	_preferences.reset_controls()

	_check_physical_bindings()
	_check_rebind_swaps_conflicts()
	_check_preferences_round_trip()
	_check_corrupt_file_falls_back()
	_check_legacy_binding_migration()
	await _check_device_capture_and_reset()
	await _check_main_menu_navigation()
	await _check_settings_menu_writes_owners()
	await _check_invert_look()
	await _check_menu_is_centred()
	await _check_main_menu_is_centred()

	_preferences.reset_controls()
	for path in [PREFERENCES_PATH, MOVEMENT_PATH]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Settings menu: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_physical_bindings() -> void:
	# On AZERTY the key in the "1" position types "&": it must still select the pistol.
	var azerty_one := InputEventKey.new()
	azerty_one.keycode = KEY_AMPERSAND
	azerty_one.physical_keycode = KEY_1
	azerty_one.pressed = true
	_expect(azerty_one.is_action_pressed(&"weapon_slot_1"), "The AZERTY 1/& key selects the first weapon")
	var azerty_z := InputEventKey.new()
	azerty_z.keycode = KEY_Z
	azerty_z.physical_keycode = KEY_W
	azerty_z.pressed = true
	_expect(azerty_z.is_action_pressed(&"move_forward"), "AZERTY Z moves forward through its physical position")
	for action: StringName in [&"fire", &"aim", &"reload", &"weapon_slot_2", &"holster_weapon"]:
		_expect(InputMap.has_action(action), "InputMap exposes the generic action %s" % action)
	_expect(not InputMap.has_action(&"fire_pistol"), "Weapon-specific action names are gone")


func _check_rebind_swaps_conflicts() -> void:
	var c_key := InputEventKey.new()
	c_key.physical_keycode = KEY_C
	c_key.pressed = true
	var displaced := _preferences.rebind(&"jump", c_key)
	_expect(displaced == &"crouch", "Binding jump to C reports the crouch conflict")
	_expect(InputBindings.describe(InputBindings.primary_event(&"crouch")) == "Space",
		"Crouch receives the previous jump key instead of staying unbound")
	_preferences.reset_controls()
	_expect(InputBindings.primary_event(&"jump").physical_keycode == KEY_SPACE,
		"Resetting the controls restores the project defaults")
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	_expect(not InputBindings.is_bindable(escape), "Escape stays reserved for the pause menu")


func _check_preferences_round_trip() -> void:
	_preferences.set_value(&"audio", &"Effects", 0.35)
	_preferences.set_value(&"display", &"max_fps", 144)
	_preferences.set_value(&"display", &"render_scale", 3.0)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_V
	_preferences.rebind(&"reload", key)
	var reloaded := PlayerPreferences.new()
	ProjectSettings.set_setting(PlayerPreferences.PATH_SETTING, PREFERENCES_PATH)
	InputBindings.restore_defaults()
	root.add_child(reloaded)
	_expect(is_equal_approx(reloaded.get_value(&"audio", &"Effects"), 0.35), "Audio volume survives a restart")
	_expect(reloaded.get_value(&"display", &"max_fps") == 144 and Engine.max_fps == 144,
		"Frame limit survives a restart and is applied")
	_expect(is_equal_approx(reloaded.get_value(&"display", &"render_scale"), 1.0),
		"Out-of-range render scale is clamped")
	_expect(InputBindings.primary_event(&"reload").physical_keycode == KEY_V,
		"A remapped key survives a restart")
	var effects := AudioServer.get_bus_index(&"Effects")
	_expect(effects >= 0 and absf(AudioServer.get_bus_volume_db(effects) - linear_to_db(0.35)) < 0.01,
		"The Effects bus exists and follows its volume")
	reloaded.queue_free()
	ProjectSettings.set_setting(PlayerPreferences.PATH_SETTING, "")
	_preferences.reset_controls()
	_preferences.set_value(&"display", &"max_fps", 0)


func _check_corrupt_file_falls_back() -> void:
	var file := FileAccess.open(PREFERENCES_PATH, FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	var parsed := JsonFile.read_versioned(PREFERENCES_PATH, PlayerPreferences.FORMAT_VERSION, "Test")
	_expect(parsed.is_empty(), "A corrupt preferences file falls back to defaults")
	_preferences.save()


func _check_legacy_binding_migration() -> void:
	JsonFile.write_atomic(PREFERENCES_PATH, {"version": 1, "bindings": {
		"fire": [{"key": int(KEY_G)}], "jump": [{"pad_button": int(JOY_BUTTON_X)}],
		"reload": [{"pad_button": int(JOY_BUTTON_A)}],
		"weapon_slot_1": [{"pad_button": int(JOY_BUTTON_RIGHT_SHOULDER)}],
	}, "gamepad": {"curve": 2.25}})
	var reloaded := _reload_preferences()
	_expect(_send_pad(JOY_BUTTON_X, &"jump") and _send_pad(JOY_BUTTON_A, &"reload"),
		"Legacy gamepad swaps remain active when injected on a different device")
	_expect(_send_key(KEY_G, &"fire") and _send_key(KEY_SPACE, &"jump")
		and _send_key(KEY_R, &"reload") and _send_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0, &"fire"),
		"Migration restores missing device defaults without losing explicit overrides")
	_expect(_send_pad(JOY_BUTTON_RIGHT_SHOULDER, &"weapon_slot_1")
		and not _send_pad(JOY_BUTTON_RIGHT_SHOULDER, &"next_weapon"),
		"A recovered default does not duplicate another action’s migrated binding")
	_expect(reloaded.save() == OK and is_equal_approx(reloaded.gamepad.get_value(&"curve"), 2.25),
		"Migration keeps gamepad tuning and saves successfully")
	reloaded.free()
	var stored := JsonFile.read_versioned(PREFERENCES_PATH, PlayerPreferences.FORMAT_VERSION, "Test")
	_expect(int(stored.version) == PlayerPreferences.FORMAT_VERSION and stored.bindings.gamepad.has("jump")
		and stored.bindings.keyboard_mouse.has("fire"), "The current format persists per-device differences")
	reloaded = _reload_preferences()
	_expect(_send_pad(JOY_BUTTON_X, &"jump") and _send_key(KEY_G, &"fire"),
		"Independent bindings survive a v2 restart")
	_expect(not _send_pad(JOY_BUTTON_RIGHT_SHOULDER, &"next_weapon"),
		"An explicit empty device override survives a v2 restart")
	reloaded.free()
	_preferences.reset_controls()
	_preferences.reset_gamepad()


func _reload_preferences() -> PlayerPreferences:
	InputBindings.restore_defaults()
	ProjectSettings.set_setting(PlayerPreferences.PATH_SETTING, PREFERENCES_PATH)
	var reloaded := PlayerPreferences.new()
	root.add_child(reloaded)
	ProjectSettings.set_setting(PlayerPreferences.PATH_SETTING, "")
	return reloaded


func _check_device_capture_and_reset() -> void:
	var menu := SettingsMenu.new()
	root.add_child(menu)
	await process_frame
	var tabs := menu.get_child(0).get_child(1) as TabContainer
	var gamepad := InputBindings.Device.GAMEPAD
	var desktop := InputBindings.Device.KEYBOARD_MOUSE
	var menu_style := menu.get_theme_stylebox("panel") as StyleBoxFlat
	var tabs_style := tabs.get_theme_stylebox("panel") as StyleBoxFlat
	_expect(menu_style != null and menu_style.bg_color.a == 1.0
		and tabs_style != null and tabs_style.bg_color.a == 1.0, "Both settings surfaces are opaque")
	tabs.current_tab = 3
	await process_frame
	await _activate_button(menu._binding_buttons[gamepad][&"jump"])
	_send_key(KEY_G, &"jump")
	_send_axis(JOY_AXIS_RIGHT_X, 0.35, &"jump")
	_expect(menu.is_capturing(), "Gamepad capture ignores keyboard input and stick drift")
	_send_pad(JOY_BUTTON_BACK, &"jump")
	_expect(not menu.is_capturing() and _send_pad(JOY_BUTTON_A, &"jump"),
		"Select cancels capture without changing the existing mapping")
	await _activate_button(menu._binding_buttons[gamepad][&"jump"])
	_send_pad(JOY_BUTTON_X, &"reload")
	_expect(not menu.is_capturing() and _send_pad(JOY_BUTTON_X, &"jump")
		and _send_pad(JOY_BUTTON_A, &"reload") and _send_key(KEY_SPACE, &"jump")
		and _send_key(KEY_R, &"reload"), "The menu swaps gamepad conflicts without touching keys")
	await _activate_button(menu._binding_buttons[gamepad][&"jump"])
	_send_axis(JOY_AXIS_LEFT_X, -1.0, &"move_left")
	_expect(_send_axis(JOY_AXIS_LEFT_X, -1.0, &"jump")
		and not _send_axis(JOY_AXIS_LEFT_X, 1.0, &"jump")
		and _send_pad(JOY_BUTTON_X, &"move_left"), "Signed axes are remappable and swap correctly")
	tabs.current_tab = 4
	await process_frame
	await _activate_button(menu._binding_buttons[desktop][&"jump"])
	_send_pad(JOY_BUTTON_Y, &"jump")
	_expect(menu.is_capturing(), "Keyboard/mouse capture ignores gamepad buttons")
	_send_key(KEY_G, &"jump")
	_expect(_send_key(KEY_G, &"jump") and _send_axis(JOY_AXIS_LEFT_X, -1.0, &"jump"),
		"Editing a key does not erase the gamepad override")
	tabs.current_tab = 3
	var page := tabs.get_tab_control(3)
	var tuning := _preferences.gamepad
	_preferences.set_gamepad_value(&"curve", 2.5)
	for iteration in range(2):
		await _activate_button(page.get_child(0).get_child(0).get_child(0) as Button)
		_expect(tabs.get_tab_count() == 6 and tabs.current_tab == 3 and tabs.get_tab_control(3) == page,
			"Gamepad reset %d retains the selected page without a ghost tab" % (iteration + 1))
	_expect(tuning == _preferences.gamepad and is_equal_approx(tuning.get_value(&"curve"), GamepadSettings.DEFAULTS[&"curve"])
		and _send_pad(JOY_BUTTON_A, &"jump") and _send_key(KEY_G, &"jump"),
		"Gamepad reset restores live tuning and pad defaults but keeps the key override")
	menu.queue_free()
	await process_frame
	_preferences.reset_controls()


func _activate_button(button: Button) -> void:
	button.grab_focus()
	await process_frame
	_send_key(KEY_ENTER, &"ui_accept")
	await process_frame


func _send_pad(button: JoyButton, action: StringName) -> bool:
	var event := InputEventJoypadButton.new()
	event.device = 2
	event.button_index = button
	event.pressed = true
	_inject(event)
	var matched := Input.is_action_pressed(action)
	var release := event.duplicate() as InputEventJoypadButton
	release.pressed = false
	_inject(release)
	return matched


func _send_axis(axis: JoyAxis, value: float, action: StringName) -> bool:
	var event := InputEventJoypadMotion.new()
	event.device = 2
	event.axis = axis
	event.axis_value = value
	_inject(event)
	var matched := Input.is_action_pressed(action)
	var release := event.duplicate() as InputEventJoypadMotion
	release.axis_value = 0.0
	_inject(release)
	return matched


func _send_key(key: Key, action: StringName) -> bool:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	_inject(event)
	var matched := Input.is_action_pressed(action)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	_inject(release)
	return matched


func _inject(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _check_main_menu_navigation() -> void:
	_expect(ProjectSettings.get_setting("application/run/main_scene") == MAIN_MENU,
		"The exported game starts on the main menu")
	change_scene_to_file(MAIN_MENU)
	await scene_changed
	var buttons := current_scene.find_children("*", "Button", true, false)
	var titles := buttons.map(func(button: Button) -> String: return button.text)
	for title in ["Movement Lab et Gunplay Lab", "Arena Lab (solo)", "Laboratoire acoustique", "Multijoueur", "Paramètres", "Quitter"]:
		_expect(title in titles, "Main menu offers « %s »" % title)
	for scene in [MainMenuScenes.ARENA, MainMenuScenes.MULTIPLAYER, MainMenuScenes.MOVEMENT]:
		_expect(change_scene_to_file(scene) == OK, "Main menu target loads: %s" % scene)
		await scene_changed
		await process_frame


func _check_settings_menu_writes_owners() -> void:
	var player := current_scene.find_child("Player", true, false) as FpsController
	_preferences.set_value(&"view", &"mouse_sensitivity", 0.2)
	_preferences.set_value(&"view", &"base_fov", 82.0)
	var input := player.get_node("LocalInput") as LocalFpsInput if player else null
	var camera := player.get_node("ViewPivot/FirstPersonCamera") as FpsCameraEffects if player else null
	_expect(input != null and is_equal_approx(input.mouse_sensitivity, 0.2)
		and is_equal_approx(camera.base_fov, 82.0),
		"In a lab, view preferences reach the local avatar live")
	var calibration := MovementSettingsStore.new().load_settings().get("values", {}) as Dictionary
	_expect(not calibration.has(&"mouse_sensitivity") and not calibration.has(&"base_fov"),
		"View preferences are never written into the F1 calibration file")
	_preferences.set_value(&"view", &"mouse_sensitivity", 0.12)
	_preferences.set_value(&"view", &"base_fov", 75.0)


func _check_invert_look() -> void:
	change_scene_to_file(MainMenuScenes.MOVEMENT)
	await scene_changed
	await create_timer(0.2).timeout
	var player := current_scene.get_node("Player") as FpsController
	var pivot := player.first_person_camera.get_parent() as Node3D
	_preferences.set_value(&"controls", &"invert_y", true)
	var before := pivot.rotation.x
	var motion := InputEventMouseMotion.new()
	motion.screen_relative = Vector2(0.0, -40.0)
	Input.parse_input_event(motion)
	await process_frame
	await process_frame
	_expect(pivot.rotation.x < before - 0.01, "Inverted look turns an upward motion into a downward pitch")
	_preferences.set_value(&"controls", &"invert_y", false)


## Regression: the menu block and the settings panel used to be pinned to the
## top-left corner, so they only looked centred for one viewport size.
func _check_main_menu_is_centred() -> void:
	change_scene_to_file(MAIN_MENU)
	await scene_changed
	await process_frame
	await process_frame
	for viewport_size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720),
			Vector2i(1152, 648)]:
		root.content_scale_size = viewport_size
		root.size = viewport_size
		await process_frame
		await process_frame
		var column := current_scene.get_child(1) as Control
		var rect := column.get_global_rect()
		var expected := (Vector2(viewport_size) - rect.size) * 0.5
		_expect(rect.position.is_equal_approx(expected),
			"The main menu block is centred in %s (got %s, expected %s)"
				% [viewport_size, rect.position, expected])
		_expect(root.get_visible_rect().encloses(rect),
			"The main menu block stays inside %s" % viewport_size)


func _check_menu_is_centred() -> void:
	var menu := SettingsMenu.new()
	root.add_child(menu)
	await process_frame
	await process_frame
	for viewport_size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720),
			Vector2i(1366, 768), Vector2i(1152, 648)]:
		root.content_scale_size = viewport_size
		root.size = viewport_size
		await process_frame
		await process_frame
		await process_frame
		var rect := menu.get_global_rect()
		var expected := (Vector2(viewport_size) - menu.size) * 0.5
		_expect(rect.position.is_equal_approx(expected)
				and is_equal_approx(rect.position.x + rect.size.x, Vector2(viewport_size).x - expected.x),
			"The settings panel stays centred in %s (got %s, expected %s)"
				% [viewport_size, rect.position, expected])
	var viewport := root.get_visible_rect()
	var title := menu.get_child(0).get_child(0) as Label
	_expect(viewport.encloses(title.get_global_rect()),
		"The settings title of the smallest window stays inside the viewport")
	var tabs := menu.get_child(0).get_child(1) as TabContainer
	var rail := tabs.get_child(0) as Control
	_expect(viewport.encloses(rail.get_global_rect()),
		"The settings tab rail starts inside the viewport instead of being cut at the left")
	# TabContainer only lays out the current page, so each tab is opened in turn.
	for page_index: int in range(tabs.get_tab_count()):
		tabs.current_tab = page_index
		await process_frame
		await process_frame
		var page := tabs.get_tab_control(page_index)
		if page is CrosshairSettingsTab:
			var layout := page.get_child(0) as Control
			_expect(page.get_global_rect().encloses(layout.get_global_rect()),
				"The crosshair editor and preview fit their tab: %s in %s" % [
					layout.get_global_rect(), page.get_global_rect()])
			continue
		var scroll := page.get_child(0) as ScrollContainer
		var rows := scroll.get_child(0)
		_expect(scroll.size.y > 0.0 and scroll.size.x > 0.0,
			"The %s tab keeps a scroll area sized by its page (got %s)"
				% [page.name, scroll.size])
		var overflow: Array[String] = []
		for row: Control in rows.get_children():
			# Rows below the fold scroll vertically, but nothing may hide sideways.
			if row.get_global_rect().position.x < page.get_global_rect().position.x \
				or row.get_global_rect().end.x > page.get_global_rect().end.x:
				overflow.append("%s %s" % [row.get_class(), row.get_global_rect()])
		_expect(overflow.is_empty(), "No %s row spills sideways in %s (offenders: %s)"
			% [page.name, viewport.size, overflow])
	menu.queue_free()
	await process_frame


class MainMenuScenes:
	const MOVEMENT := "res://labs/movement_lab/movement_lab.tscn"
	const ARENA := "res://labs/arena_lab/arena_lab.tscn"
	const MULTIPLAYER := "res://network/multiplayer_lab.tscn"


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: %s" % label)
	else:
		_failures += 1
		print("FAIL: %s" % label)
	return condition
