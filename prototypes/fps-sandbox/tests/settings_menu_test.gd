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
	await _check_main_menu_navigation()
	await _check_settings_menu_writes_owners()
	await _check_invert_look()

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


func _check_main_menu_navigation() -> void:
	_expect(ProjectSettings.get_setting("application/run/main_scene") == MAIN_MENU,
		"The exported game starts on the main menu")
	change_scene_to_file(MAIN_MENU)
	await scene_changed
	var buttons := current_scene.find_children("*", "Button", true, false)
	var titles := buttons.map(func(button: Button) -> String: return button.text)
	for title in ["Movement Lab et Gunplay Lab", "Arena Lab (solo)", "Multijoueur", "Paramètres", "Quitter"]:
		_expect(title in titles, "Main menu offers « %s »" % title)
	for scene in [MainMenuScenes.ARENA, MainMenuScenes.MULTIPLAYER, MainMenuScenes.MOVEMENT]:
		_expect(change_scene_to_file(scene) == OK, "Main menu target loads: %s" % scene)
		await scene_changed
		await process_frame


func _check_settings_menu_writes_owners() -> void:
	var menu := SettingsMenu.new()
	root.add_child(menu)
	await process_frame
	menu._write_movement_value(&"mouse_sensitivity", 0.2)
	var panel := current_scene.find_child("FpsSettingsPanel", true, false) as FpsSettingsPanel
	_expect(panel != null and is_equal_approx(panel.get_parameter(&"mouse_sensitivity"), 0.2),
		"In a lab, sensitivity goes through the F1 panel")
	change_scene_to_file(MAIN_MENU)
	await scene_changed
	await create_timer(0.6).timeout
	menu._write_movement_value(&"base_fov", 82.0)
	var saved := MovementSettingsStore.new().load_settings()
	_expect(is_equal_approx(float(saved.get("values", {}).get(&"base_fov", 0.0)), 82.0)
		and is_equal_approx(float(saved.values.get(&"mouse_sensitivity", 0.0)), 0.2),
		"From the main menu, the field of view is saved with the panel's other values")
	_expect(is_equal_approx(menu._movement_value(&"base_fov", 75.0), 82.0),
		"The settings menu reads back the saved field of view")
	menu.queue_free()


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
