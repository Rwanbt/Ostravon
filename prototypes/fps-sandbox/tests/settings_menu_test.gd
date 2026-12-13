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
	await _check_gestures_and_glyphs()
	await _check_main_menu_navigation()
	await _check_settings_menu_writes_owners()
	await _check_invert_look()
	await _check_pause_navigation()
	await _check_settings_fills_viewport()
	await _check_main_menu_layout()
	await _check_crosshair_pad_edit()
	await _check_gamepad_reset_focus()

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
	var tabs := menu._tabs as TabContainer
	var gamepad := InputBindings.Device.GAMEPAD
	var desktop := InputBindings.Device.KEYBOARD_MOUSE
	var menu_style := menu.get_theme_stylebox("panel") as StyleBoxFlat
	var tabs_style := tabs.get_theme_stylebox("panel") as StyleBoxFlat
	_expect(menu_style != null and menu_style.bg_color.a == 1.0
		and tabs_style != null and tabs_style.bg_color.a == 1.0, "Both settings surfaces are opaque")
	_expect(not tabs.tabs_visible and menu._navigation_buttons.size() == tabs.get_tab_count(),
		"Settings uses seven accessible side navigation entries for its existing pages")
	var selected_style := menu._navigation_buttons[0].get_theme_stylebox("pressed") as StyleBoxFlat
	_expect(selected_style != null and selected_style.border_width_left == selected_style.border_width_right
		and selected_style.border_width_left == selected_style.border_width_top
		and selected_style.border_width_left == selected_style.border_width_bottom,
		"Selected navigation has a complete, evenly bordered outline")
	tabs.current_tab = 3
	await process_frame
	_expect(menu._navigation_buttons[3].button_pressed and menu._navigation_buttons[3].text == "Manette",
		"Changing the underlying page synchronizes the selected side navigation entry")
	menu._navigation_buttons[3].pressed.emit()
	_expect(menu._navigation_buttons[3].button_pressed and tabs.current_tab == 3,
		"Pressing an already selected section keeps it selected")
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
		_expect(tabs.get_tab_count() == 7 and tabs.current_tab == 3 and tabs.get_tab_control(3) == page,
			"Gamepad reset %d retains the selected page without a ghost tab" % (iteration + 1))
	_expect(tuning == _preferences.gamepad and is_equal_approx(tuning.get_value(&"curve"), GamepadSettings.DEFAULTS[&"curve"])
		and _send_pad(JOY_BUTTON_A, &"jump") and _send_key(KEY_G, &"jump"),
		"Gamepad reset restores live tuning and pad defaults but keeps the key override")
	menu.queue_free()
	await process_frame
	_preferences.reset_controls()


## Glyphs and per-row gestures live on the same page: the glyph family must
## restyle the binding prompts and the gesture chips, and every gamepad row must
## expose its own gesture button instead of the removed standalone combo section.
func _check_gestures_and_glyphs() -> void:
	var menu := SettingsMenu.new()
	root.add_child(menu)
	await process_frame
	var tabs := menu._tabs as TabContainer
	tabs.current_tab = 3
	await process_frame
	var gamepad := InputBindings.Device.GAMEPAD
	var jump_button: Button = menu._binding_buttons[gamepad][&"jump"]
	var jump_gesture: Button = menu._gesture_buttons[gamepad][&"jump"]
	var page := tabs.get_tab_control(3)
	var capture := menu._gesture_capture as GamepadGestureCapture
	_expect(jump_button.icon != null, "Gamepad bindings show a rasterised glyph")
	_expect(page.find_child("ChordEditor", true, false) == null
		and _find_label(page, "Combos manette") == null,
		"The standalone combo section is gone from the Manette page")
	_expect(jump_gesture != null and jump_gesture.text == "—"
		and jump_gesture.get_index() == jump_button.get_index() + 1,
		"Every gamepad binding row ends with a compact gesture button")
	_expect(capture != null and not capture.is_open() and not capture.is_capturing(),
		"The capture panel is built once and stays hidden until a row asks for it")
	_expect(int(_preferences.gamepad.get_value(&"glyph_family")) == GamepadSettings.GLYPH_FAMILY_AUTO,
		"A gamepad profile starts with Automatic glyphs")
	menu._glyph_family.select(1)
	menu._glyph_family.item_selected.emit(1)
	_expect(menu._glyphs.family == GamepadGlyphs.Family.XBOX and jump_button.icon != null
		and jump_button.accessibility_name.contains("Bouton A")
		and int(_preferences.gamepad.get_value(&"glyph_family")) == GamepadSettings.GLYPH_FAMILY_XBOX,
		"The Xbox selection forces Xbox glyphs and stores the family")
	menu._glyph_family.select(2)
	menu._glyph_family.item_selected.emit(2)
	_expect(menu._glyphs.family == GamepadGlyphs.Family.PLAYSTATION
		and jump_button.accessibility_name.contains("croix")
		and int(_preferences.gamepad.get_value(&"glyph_family")) == GamepadSettings.GLYPH_FAMILY_PLAYSTATION,
		"The PlayStation selection forces PlayStation glyphs and stores the family")
	_expect(_preferences.save() == OK, "The glyph family writes with the gamepad settings")
	var persisted := JsonFile.read_versioned(PREFERENCES_PATH, PlayerPreferences.FORMAT_VERSION, "Test")
	var stored_gamepad: Dictionary = persisted.get("gamepad", {})
	_expect(int(stored_gamepad.get("glyph_family", -1)) == GamepadSettings.GLYPH_FAMILY_PLAYSTATION,
		"The glyph family is persisted in the gamepad section")
	var reloaded := _reload_preferences()
	_expect(int(reloaded.gamepad.get_value(&"glyph_family")) == GamepadSettings.GLYPH_FAMILY_PLAYSTATION,
		"The glyph family survives a preferences reload")
	reloaded.set_gamepad_value(&"glyph_family", 7)
	_expect(int(reloaded.gamepad.get_value(&"glyph_family")) == GamepadSettings.GLYPH_FAMILY_AUTO,
		"An out-of-enum glyph family falls back to Automatic")
	reloaded.set_gamepad_value(&"glyph_family", 1.0)
	_expect(int(reloaded.gamepad.get_value(&"glyph_family")) == GamepadSettings.GLYPH_FAMILY_XBOX,
		"An integral stored value is accepted as a glyph family")
	reloaded.free()
	var reopened := SettingsMenu.new()
	root.add_child(reopened)
	await process_frame
	_expect(reopened._glyph_family.selected == GamepadSettings.GLYPH_FAMILY_PLAYSTATION
		and reopened._glyphs.family == GamepadGlyphs.Family.PLAYSTATION,
		"A new settings screen restores the stored glyph family")
	reopened.queue_free()
	await process_frame
	var settings_probe := GamepadSettings.new()
	settings_probe.load_data({"glyph_family": "xbox"})
	_expect(int(settings_probe.get_value(&"glyph_family")) == GamepadSettings.GLYPH_FAMILY_AUTO,
		"A malformed stored glyph family falls back to Automatic")
	settings_probe.load_data({"glyph_family": 2.5})
	_expect(int(settings_probe.get_value(&"glyph_family")) == GamepadSettings.GLYPH_FAMILY_AUTO,
		"A fractional glyph family is rejected")
	menu._glyph_family.select(0)
	menu._glyph_family.item_selected.emit(0)
	_expect(int(_preferences.gamepad.get_value(&"glyph_family")) == GamepadSettings.GLYPH_FAMILY_AUTO
		and jump_button.icon != null, "Automatic glyphs keep a fallback without a detected pad")

	var scroll := page.get_child(0) as ScrollContainer
	if not _expect(scroll != null, "The Manette page keeps a scroll area"):
		menu.queue_free()
		return
	# Hover opens the popup without moving the page scroll or stealing the focus.
	jump_gesture.grab_focus()
	await process_frame
	scroll.scroll_vertical = 360
	await process_frame
	var scroll_before := scroll.scroll_vertical
	jump_gesture.mouse_entered.emit()
	await process_frame
	_expect(capture.is_open() and capture.action() == &"jump",
		"Hovering the row gesture button opens the chooser for that action")
	_expect(scroll.scroll_vertical == scroll_before and root.gui_get_focus_owner() == jump_gesture,
		"Opening the chooser moves neither the page scroll nor the focus")
	_expect(capture.get_parent() == menu and not scroll.is_ancestor_of(capture)
		and root.get_visible_rect().encloses(Rect2(capture.position, capture.size)),
		"The chooser is a popup anchored next to the row, not a block inside the page")
	jump_gesture.mouse_exited.emit()
	await create_timer(GamepadGestureCapture.HOVER_CLOSE_SECONDS + 0.1).timeout
	_expect(not capture.is_open() and scroll.scroll_vertical == scroll_before,
		"Leaving an idle chooser closes it without moving the page scroll")

	# Pad-only path: focus chain, chooser navigation, activation and cancel.
	jump_button.grab_focus()
	await process_frame
	_push_pad(JOY_BUTTON_DPAD_RIGHT)
	await process_frame
	_expect(root.gui_get_focus_owner() == jump_gesture,
		"Pad right reaches the row gesture button")
	var gesture_order: Array = menu._gesture_buttons[gamepad].values()
	var jump_index := gesture_order.find(jump_gesture)
	var below: Button = gesture_order[jump_index + 1] \
		if jump_index + 1 < gesture_order.size() else null
	_push_pad(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_expect(below != null and root.gui_get_focus_owner() == below,
		"Pad down reaches the gesture button of the next row")
	_push_pad(JOY_BUTTON_DPAD_UP)
	await process_frame
	_expect(root.gui_get_focus_owner() == jump_gesture,
		"Pad up returns to the row gesture button")
	var scroll_for_pad := scroll.scroll_vertical
	_push_pad(JOY_BUTTON_A)
	await _settle_gesture_panel()
	_expect(capture.is_open()
		and capture.gui_get_focus_owner() == capture._mode_buttons[PlayerPreferences.GESTURE_KIND_COMBO],
		"Pad A opens the chooser and focuses its first command")
	_push_pad(JOY_BUTTON_DPAD_RIGHT)
	await process_frame
	_expect(capture.gui_get_focus_owner() == capture._mode_buttons[PlayerPreferences.GESTURE_KIND_LONG],
		"Pad right reaches the long press command")
	_push_pad(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_expect(capture.gui_get_focus_owner() == capture._mode_buttons[PlayerPreferences.GESTURE_KIND_DOUBLE],
		"Pad down reaches the double press command")
	_push_pad(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_expect(capture.gui_get_focus_owner() == capture._mode_buttons[GamepadGestureCapture.REMOVE_MODE],
		"Pad down reaches the Non assignée command")
	_push_pad(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	_expect(capture.gui_get_focus_owner() == capture._mode_buttons[GamepadGestureCapture.REMOVE_MODE],
		"The command ends clamp like the rest of the settings focus graph")
	_push_pad(JOY_BUTTON_DPAD_UP)
	await process_frame
	_expect(capture.gui_get_focus_owner() == capture._mode_buttons[PlayerPreferences.GESTURE_KIND_DOUBLE],
		"Pad up moves back to the previous command")
	_expect(scroll.scroll_vertical == scroll_for_pad,
		"Focus moving inside the chooser never scrolls the page")
	_push_pad(JOY_BUTTON_A)
	await process_frame
	_expect(capture.is_capturing(),
		"Pad A activates the focused command and starts its capture")
	_push_pad(JOY_BUTTON_B)
	await _settle_gesture_panel()
	_expect(not capture.is_open() and root.gui_get_focus_owner() == jump_gesture
		and _preferences.gesture_for(&"jump").is_empty()
		and scroll.scroll_vertical == scroll_for_pad,
		"Pad B cancels the capture, returns the focus to the row and keeps the scroll")

	# The keyboard path opens the same chooser and puts the focus inside.
	await _activate_button(jump_gesture)
	await process_frame
	_expect(capture.is_open()
		and capture.gui_get_focus_owner() == capture._mode_buttons[PlayerPreferences.GESTURE_KIND_COMBO],
		"Pressing the gesture button opens the same chooser and focuses its first command")
	_expect(capture._mode_buttons.size() == 4
		and capture._mode_buttons.has(PlayerPreferences.GESTURE_KIND_COMBO)
		and capture._mode_buttons.has(PlayerPreferences.GESTURE_KIND_LONG)
		and capture._mode_buttons.has(PlayerPreferences.GESTURE_KIND_DOUBLE)
		and capture._mode_buttons.has(GamepadGestureCapture.REMOVE_MODE),
		"The chooser offers Combo, Appui long, Double appui and Non assignée")

	capture._mode_buttons[PlayerPreferences.GESTURE_KIND_COMBO].pressed.emit()
	await process_frame
	_expect(capture.is_capturing() and _preferences.is_chord_capture_active(),
		"Choosing Combo starts the capture")
	_press_pad(JOY_BUTTON_LEFT_SHOULDER, 2)
	_expect(capture._steps.size() == 1 and _preferences.gesture_for(&"jump").is_empty(),
		"The first combo entry is recorded without writing")
	_press_pad(JOY_BUTTON_A, 3)
	_expect(capture._steps.size() == 1 and capture._status.text.contains("Même manette"),
		"A second pad cannot join the combo being captured")
	_press_pad(JOY_BUTTON_A, 2)
	await process_frame
	var combo := _preferences.gesture_for(&"jump")
	_expect(not capture.is_capturing() and not _preferences.is_chord_capture_active()
		and String(combo.get("kind", "")) == PlayerPreferences.GESTURE_KIND_COMBO
		and (combo.get("sequence", []) as Array).size() == 2,
		"The second entry writes the combo automatically, without Start")
	_expect(not capture.is_open() and scroll.scroll_vertical == scroll_for_pad,
		"The chooser closes itself once the assignment is written and keeps the scroll")
	_expect(jump_gesture.text == "Combo" and jump_button.text.contains("→")
		and jump_button.icon != null and jump_button.tooltip_text.contains("Geste"),
		"The row shows the combo as its single assignment")
	_expect(not _send_pad(JOY_BUTTON_A, &"jump") and _send_key(KEY_SPACE, &"jump"),
		"The gesture replaced the simple gamepad binding and kept the keyboard binding")
	var stored := JsonFile.read_versioned(PREFERENCES_PATH, PlayerPreferences.FORMAT_VERSION, "Test")
	_expect((stored.get("gestures", {}) as Dictionary).has("jump") and not stored.has("chords"),
		"The gesture is persisted in the gestures section")

	await _activate_button(jump_gesture)
	await process_frame
	capture._mode_buttons[PlayerPreferences.GESTURE_KIND_LONG].pressed.emit()
	_press_pad(JOY_BUTTON_X, 2)
	await process_frame
	var long_gesture := _preferences.gesture_for(&"jump")
	_expect(not capture.is_capturing() and not _preferences.is_chord_capture_active()
		and String(long_gesture.get("kind", "")) == PlayerPreferences.GESTURE_KIND_LONG
		and GamepadChords.primitive_equal(long_gesture.get("source", {}),
			{"pad_button": int(JOY_BUTTON_X)})
		and is_equal_approx(float(long_gesture.get("hold", 0.0)), PlayerPreferences.GESTURE_LONG_HOLD)
		and jump_gesture.text == "Long" and jump_button.text.contains("appui long"),
		"A long press saves one entry and shows as the row assignment")

	await _activate_button(jump_gesture)
	await process_frame
	capture._mode_buttons[PlayerPreferences.GESTURE_KIND_DOUBLE].pressed.emit()
	_press_pad(JOY_BUTTON_Y, 2)
	await process_frame
	var double_gesture := _preferences.gesture_for(&"jump")
	_expect(not capture.is_capturing() and not _preferences.is_chord_capture_active()
		and String(double_gesture.get("kind", "")) == PlayerPreferences.GESTURE_KIND_DOUBLE
		and GamepadChords.primitive_equal(double_gesture.get("source", {}),
			{"pad_button": int(JOY_BUTTON_Y)})
		and is_equal_approx(float(double_gesture.get("window", 0.0)), PlayerPreferences.GESTURE_DOUBLE_WINDOW)
		and jump_gesture.text == "Double" and jump_button.text.contains("double"),
		"A double press saves one entry and shows as the row assignment")

	await _activate_button(jump_gesture)
	await process_frame
	capture._mode_buttons[PlayerPreferences.GESTURE_KIND_COMBO].pressed.emit()
	_press_pad(JOY_BUTTON_LEFT_SHOULDER, 2)
	_send_key(KEY_ESCAPE, &"ui_cancel")
	await process_frame
	_expect(not capture.is_open() and not capture.is_capturing()
		and not _preferences.is_chord_capture_active()
		and String(_preferences.gesture_for(&"jump").get("kind", "")) == PlayerPreferences.GESTURE_KIND_DOUBLE,
		"Escape closes the chooser and writes nothing")

	await _activate_button(jump_gesture)
	await process_frame
	capture._mode_buttons[PlayerPreferences.GESTURE_KIND_COMBO].pressed.emit()
	_press_pad(JOY_BUTTON_LEFT_SHOULDER, 2)
	_press_pad(JOY_BUTTON_B, 2)
	await process_frame
	_expect(not capture.is_open() and not capture.is_capturing()
		and String(_preferences.gesture_for(&"jump").get("kind", "")) == PlayerPreferences.GESTURE_KIND_DOUBLE,
		"Pad B closes the chooser and writes nothing")

	await _activate_button(jump_gesture)
	await process_frame
	capture._mode_buttons[PlayerPreferences.GESTURE_KIND_COMBO].pressed.emit()
	_press_pad(JOY_BUTTON_LEFT_SHOULDER, 2)
	jump_gesture.mouse_exited.emit()
	await create_timer(GamepadGestureCapture.HOVER_CLOSE_SECONDS + 0.1).timeout
	_expect(capture.is_open() and capture.is_capturing(),
		"A pointer leaving during a capture never aborts it")
	_send_key(KEY_ESCAPE, &"ui_cancel")
	await process_frame
	_expect(not capture.is_open() and not capture.is_capturing(),
		"The capture can still be cancelled after the pointer left")

	# A gesture is unique: the same combo cannot be assigned twice.
	await _activate_button(jump_gesture)
	await process_frame
	capture._mode_buttons[PlayerPreferences.GESTURE_KIND_COMBO].pressed.emit()
	_press_pad(JOY_BUTTON_LEFT_SHOULDER, 2)
	_press_pad(JOY_BUTTON_A, 2)
	await process_frame
	_expect(String(_preferences.gesture_for(&"jump").get("kind", "")) == PlayerPreferences.GESTURE_KIND_COMBO,
		"The duplicate test starts from a stored combo")
	menu._open_gesture_capture(&"interact")
	await _settle_gesture_panel()
	capture._mode_buttons[PlayerPreferences.GESTURE_KIND_COMBO].pressed.emit()
	_press_pad(JOY_BUTTON_LEFT_SHOULDER, 2)
	_press_pad(JOY_BUTTON_A, 2)
	await process_frame
	_expect(_preferences.gesture_for(&"interact").is_empty()
		and capture._status.text.contains("refusé") and capture.is_open(),
		"A duplicate gesture is refused without displacing the first one")
	_send_key(KEY_ESCAPE, &"ui_cancel")
	await process_frame

	await _activate_button(jump_gesture)
	await process_frame
	# Compare two forced families: Automatic follows the connected pad, so it is
	# not a stable reference on a machine that actually has a DualSense plugged.
	menu._glyph_family.select(1)
	menu._glyph_family.item_selected.emit(1)
	var xbox_chip := capture._chips.get_child(0) as TextureRect
	menu._glyph_family.select(2)
	menu._glyph_family.item_selected.emit(2)
	var playstation_chip := capture._chips.get_child(0) as TextureRect
	_expect(xbox_chip != null and playstation_chip != null
		and playstation_chip.texture != xbox_chip.texture,
		"The gesture chips follow the selected glyph family")
	menu._glyph_family.select(0)
	menu._glyph_family.item_selected.emit(0)
	capture._mode_buttons[GamepadGestureCapture.REMOVE_MODE].pressed.emit()
	await process_frame
	_expect(_preferences.gesture_for(&"jump").is_empty() and not capture.is_open()
		and jump_button.text == "Non assignée" and jump_gesture.text == "—"
		and not _send_pad(JOY_BUTTON_A, &"jump"),
		"Non assignée clears the gesture and its gamepad binding in one click")

	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	_preferences.rebind(&"jump", pad)
	menu._refresh_bindings(InputBindings.Device.GAMEPAD)
	_expect(jump_button.text != "Non assignée" and _send_pad(JOY_BUTTON_A, &"jump"),
		"The row shows the simple gamepad binding after reassigning it")
	menu._open_gesture_capture(&"jump")
	await _settle_gesture_panel()
	capture._mode_buttons[GamepadGestureCapture.REMOVE_MODE].pressed.emit()
	await process_frame
	_expect(jump_button.text == "Non assignée"
		and InputBindings.primary_event(&"jump", InputBindings.Device.GAMEPAD) == null,
		"Non assignée also clears a row that only had a simple gamepad binding")

	_preferences.set_gesture(&"reload", {"kind": PlayerPreferences.GESTURE_KIND_LONG,
		"source": {"pad_button": int(JOY_BUTTON_Y)}, "hold": PlayerPreferences.GESTURE_LONG_HOLD})
	_expect(not _preferences.gesture_actions().is_empty(), "A gesture is stored before the reset")
	menu._glyph_family.select(2)
	menu._glyph_family.item_selected.emit(2)
	_expect(int(_preferences.gamepad.get_value(&"glyph_family")) == GamepadSettings.GLYPH_FAMILY_PLAYSTATION,
		"A forced glyph family is stored before the gamepad reset")
	await _activate_button(page.get_child(0).get_child(0).get_child(0) as Button)
	await process_frame
	_expect(_preferences.gesture_actions().is_empty() and menu._gesture_capture != null
		and int(_preferences.gamepad.get_value(&"glyph_family")) == GamepadSettings.GLYPH_FAMILY_AUTO
		and menu._glyph_family.selected == GamepadSettings.GLYPH_FAMILY_AUTO
		and _send_pad(JOY_BUTTON_A, &"jump"),
		"Resetting the gamepad clears the gestures, restores the bindings and the glyphs")
	var tilt_panel := menu._tilt_panel as GamepadTiltPanel
	_expect(tilt_panel != null and tilt_panel._left_choice != null
		and tilt_panel._right_choice != null and tilt_panel._forward_choice != null
		and tilt_panel._backward_choice != null
		and _find_label(tilt_panel, "Incliner en avant") != null
		and _find_label(tilt_panel, "Incliner en arrière") != null,
		"The tilt panel assigns the two roll and the two pitch directions")
	_expect(tilt_panel._forward_choice.get_item_text(0) == GamepadTiltPanel.NONE_LABEL
		and tilt_panel._backward_choice.get_item_text(0) == GamepadTiltPanel.NONE_LABEL,
		"The pitch directions start unassigned")
	menu.queue_free()
	await process_frame
	_preferences.reset_controls()


## The opening press is also dispatched to the popup viewport one frame later;
## the chooser debounces that duplicate before accepting a command activation.
func _settle_gesture_panel() -> void:
	for frame in 3:
		await process_frame


func _find_label(root_node: Node, text: String) -> Label:
	for node: Node in root_node.find_children("*", "Label", true, false):
		if (node as Label).text == text:
			return node as Label
	return null


## One raw press/release: the capture only reads the press, and the release
## keeps the injected Input state clean for the next assertion.
func _press_pad(button: JoyButton, device: int) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = true
	_inject(event)
	var release := event.duplicate() as InputEventJoypadButton
	release.pressed = false
	_inject(release)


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
	for title in ["Movement Lab et Gunplay Lab", "Arena Lab (solo)", "Harvest Lab (minage)", "Character Lab", "Laboratoire acoustique", "Material & Shader Lab", "Shader, Light & Météo", "Multijoueur", "Paramètres", "Quitter"]:
		_expect(title in titles, "Main menu offers « %s »" % title)
	_expect(titles.count("Character Lab")==1 and "Créer mon personnage" not in titles,"Single character entry")
	current_scene._show_settings()
	await process_frame
	_expect(current_scene._settings.visible and current_scene._settings._tabs.get_tab_count() == 7,
		"Main menu opens full-screen settings with all seven sections")
	current_scene._settings.close()
	await process_frame
	_expect(not current_scene._settings.visible and current_scene._buttons.get_child(0).has_focus(),
		"Closing settings returns keyboard focus to the main menu")
	var harvest_button: Button = null
	for button: Button in current_scene._buttons.get_children():
		if button.text == "Harvest Lab (minage)":
			harvest_button = button
			break
	if _expect(harvest_button != null, "Harvest Lab has a dedicated menu action"):
		harvest_button.pressed.emit()
		await process_frame
		await process_frame
		_expect(current_scene != null and current_scene.scene_file_path == MainMenuScenes.HARVEST,
			"Harvest Lab button opens the mining scene")
		if current_scene != null and current_scene.scene_file_path == MainMenuScenes.HARVEST:
			_expect(current_scene._ready_for_input, "Mining scene initializes its deposits and inventory")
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


func _check_pause_navigation() -> void:
	var pause_nodes := current_scene.find_children("*", "PauseMenu", true, false)
	var pause: PauseMenu = pause_nodes[0] as PauseMenu if not pause_nodes.is_empty() else null
	if not _expect(pause != null, "Movement Lab exposes its live pause menu"):
		return
	pause.open()
	await process_frame
	_expect(pause.is_open() and pause._dimmer.visible and pause._panel.visible,
		"Pausing preserves the game scene beneath a dimmed left panel")
	pause._show_settings()
	await process_frame
	_expect(pause._settings.visible and not pause._panel.visible,
		"Pause opens the shared full-screen settings screen")
	pause._settings.close()
	await process_frame
	_expect(pause._panel.visible and pause._resume_button.has_focus(),
		"Closing pause settings restores the resume button focus")
	pause.resume()
	_expect(not pause.is_open() and not pause._dimmer.visible,
		"Resuming hides the left panel and dim overlay")


## The asymmetrical main navigation must remain visible and keyboard accessible.
func _check_main_menu_layout() -> void:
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
		var column := current_scene.find_child("MainActions", true, false) as Control
		if not _expect(column != null, "Main menu has a named, addressable action column"):
			continue
		var rect := column.get_global_rect()
		_expect(rect.position.x < float(viewport_size.x) * 0.2
			and rect.get_center().x < float(viewport_size.x) * 0.5,
			"Main navigation is left anchored in %s" % viewport_size)
		_expect(root.get_visible_rect().encloses(rect), "Main navigation stays inside %s" % viewport_size)
		var header := current_scene.find_child("MainMenuHeader", true, false) as Control
		var traces := header.get_node_or_null("CopperTraces") as Control if header else null
		_expect(traces != null and is_equal_approx(header.get_global_rect().end.x, float(viewport_size.x))
			and is_equal_approx(traces.get_global_rect().end.x, float(viewport_size.x)),
			"The header and copper traces reach the exact right viewport edge in %s" % viewport_size)
		var headline := current_scene.find_child("MainHeadline", true, false) as Label
		_expect(headline != null and headline.get_theme_font_size("font_size") >= 60
			and rect.encloses(headline.get_global_rect()),
			"Responsive headline remains prominent and inside the action column in %s" % viewport_size)
		for button in current_scene._buttons.get_children():
			_expect(root.get_visible_rect().encloses(button.get_global_rect()),
				"Main action « %s » stays inside %s" % [button.text, viewport_size])
			var marker := button.get_node_or_null("ActionMarker") as Label
			_expect(marker != null and marker.text.ends_with("›")
				and button.get_global_rect().encloses(marker.get_global_rect()),
				"Main action « %s » keeps a contained navigation marker (button %s, marker %s)" % [
					button.text, button.get_global_rect(), marker.get_global_rect() if marker else "missing"])


func _check_settings_fills_viewport() -> void:
	var menu := SettingsMenu.new()
	root.add_child(menu)
	await process_frame
	await process_frame
	for viewport_size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720),
			Vector2i(1366, 768), Vector2i(1152, 648), Vector2i(960, 540), Vector2i(800, 600)]:
		root.content_scale_size = viewport_size
		root.size = viewport_size
		await process_frame
		await process_frame
		await process_frame
		var rect := menu.get_global_rect()
		_expect(rect.position.is_equal_approx(Vector2.ZERO)
			and rect.size.is_equal_approx(Vector2(viewport_size)),
			"Settings fills viewport %s (got %s)" % [viewport_size, rect])
		var shared_header := menu.find_child("SettingsMenuHeader", true, false) as Control
		_expect(shared_header != null and shared_header.get_parent() == menu._rail
			and is_equal_approx(shared_header.size.y, 66.0)
			and is_equal_approx(shared_header.size.x, menu._rail.size.x)
			and menu._rail.get_global_rect().encloses(shared_header.get_global_rect()),
			"Settings brand header is restricted to the left navigation at %s" % viewport_size)
		if shared_header != null:
			var brand := shared_header.get_node("Brand") as Label
			var traces := shared_header.get_node("CopperTraces") as Control
			_expect(shared_header.get_global_rect().encloses(brand.get_global_rect())
				and brand.size.x >= brand.get_theme_font("font").get_string_size(brand.text,
					HORIZONTAL_ALIGNMENT_LEFT, -1, brand.get_theme_font_size("font_size")).x
				and is_equal_approx(traces.get_global_rect().end.x, shared_header.get_global_rect().end.x),
				"Brand fits and copper reaches the rail header edge at %s" % viewport_size)
		var has_context := float(viewport_size.x) >= 1220.0
		_expect(menu._context_panel.visible == has_context,
			"Informational panel visibility follows viewport %s" % viewport_size)
		_expect(menu._main_column.size.x <= 720.5 and viewport_size.x >= menu._main_column.get_global_rect().end.x,
			"Controls keep a balanced bounded width in %s" % viewport_size)
		_expect(is_equal_approx(menu._tabs.global_position.y, menu._main_column.global_position.y)
			and menu._tabs.size.y >= viewport_size.y - 52.0
			and is_equal_approx(menu._tabs.global_position.y, menu._rail.global_position.y),
			"Settings reclaim the entire header height at %s" % viewport_size)
		if has_context:
			_expect(is_equal_approx(menu._context_panel.get_node("ContextCard").global_position.y,
				menu._tabs.global_position.y), "Context card aligns with settings at %s" % viewport_size)
			_expect(menu._main_column.get_global_rect().end.x < menu._context_panel.get_global_rect().position.x
				and menu._context_panel.get_global_rect().end.x <= float(viewport_size.x),
				"Context card fits beside controls within %s" % viewport_size)
	var viewport := root.get_visible_rect()
	var tabs := menu._tabs as TabContainer
	_expect(is_equal_approx(tabs.global_position.y, menu._main_column.global_position.y),
		"The settings content starts directly at the body top without a redundant heading")
	var rail := menu._rail as Control
	_expect(viewport.encloses(rail.get_global_rect()) and rail.get_global_rect().end.x < tabs.global_position.x,
		"Settings rail is fully inside viewport and left of the content")
	_expect(tabs.get_tab_count() == menu._navigation_buttons.size() and not tabs.tabs_visible,
		"Every tab remains mapped to exactly one visible side navigation button")
	# TabContainer only lays out the current page, so each tab is opened in turn.
	for page_index: int in range(tabs.get_tab_count()):
		tabs.current_tab = page_index
		await process_frame
		await process_frame
		_expect(menu._navigation_buttons[page_index].button_pressed
			and menu._navigation_buttons[page_index].text == tabs.get_tab_title(page_index),
			"Side navigation follows page %s" % tabs.get_tab_title(page_index))
		var page := tabs.get_tab_control(page_index)
		if page is CrosshairSettingsTab:
			var layout := page.get_child(0) as Control
			_expect(page.get_global_rect().encloses(layout.get_global_rect()),
				"The crosshair editor and preview fit their tab: %s in %s" % [
					layout.get_global_rect(), page.get_global_rect()])
			_expect(page._layout.vertical and layout.get_global_rect().encloses(page._editor.get_global_rect())
				and layout.get_global_rect().encloses(page._preview_sidebar.get_global_rect()),
				"Narrow crosshair page stacks its editor and preview without clipping either panel")
			continue
		if page.name == "ATH":
			_expect(page.get_global_rect().encloses(page._layout.get_global_rect()),
				"HUD editor layout fits the page")
			_expect(page.get_global_rect().encloses(page._preview_column.get_global_rect())
				and page._editor.size.y > 0.0 and page._editor.size.x > 0.0,
				"Narrow HUD editor keeps preview visible beside a usable scroll area")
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
	root.content_scale_size = Vector2i(1280, 720)
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	menu._select_tab(1)
	await process_frame
	_expect(menu._navigation_buttons[1].has_focus() and menu._context_panel.visible
		and menu._navigation_buttons[1].button_pressed,
		"Selecting Gameplay moves keyboard focus and updates the active navigation")
	menu._select_tab(2)
	await process_frame
	_expect(menu._context_panel.visible and menu._context_title.text.contains("AUDIO"),
		"Audio keeps the factual context panel")
	menu._select_tab(4)
	await process_frame
	_expect(not menu._context_panel.visible and menu._navigation_buttons[4].has_focus(),
		"Controls use the full content width and receive keyboard focus")
	menu._select_tab(5)
	await process_frame
	_expect(not menu._context_panel.visible and menu._navigation_buttons[5].has_focus(),
		"Crosshair uses the full content width and receives keyboard focus")
	menu.queue_free()
	await process_frame


## The crosshair page must be editable with a pad, not only with a pointer:
## raw D-pad steps the focused SpinBox and the hex field accepts any RRGGBB
## value through the same on-screen keyboard as the profile fields.
func _check_crosshair_pad_edit() -> void:
	root.content_scale_size = Vector2i(1280, 720)
	root.size = Vector2i(1280, 720)
	MenuFocus.install_gamepad_ui_actions()
	var menu := SettingsMenu.new()
	root.add_child(menu)
	await process_frame
	await process_frame
	menu._select_tab(5)
	await process_frame
	await process_frame
	var cross := menu._tabs.get_tab_control(5) as CrosshairSettingsTab
	if not _expect(cross != null, "Crosshair tab is ready for pad editing"):
		menu.queue_free()
		return
	var spins := cross.find_children("*", "SpinBox", true, false)
	if not _expect(not spins.is_empty(), "Crosshair exposes numeric SpinBoxes"):
		menu.queue_free()
		return
	var spin := spins[0] as SpinBox
	var line := spin.get_line_edit()
	line.grab_focus()
	await process_frame
	var before := spin.value
	_push_pad(JOY_BUTTON_DPAD_RIGHT)
	await process_frame
	_expect(is_equal_approx(spin.value, clampf(before + spin.step, spin.min_value, spin.max_value)),
		"A raw D-pad right steps the focused crosshair SpinBox")
	_expect(root.gui_get_focus_owner() == line,
		"The numeric step keeps the field focused")
	_push_pad(JOY_BUTTON_DPAD_LEFT)
	await process_frame
	_expect(is_equal_approx(spin.value, before), "A raw D-pad left steps it back")
	spin.value = spin.max_value
	line.grab_focus()
	await process_frame
	_push_pad(JOY_BUTTON_DPAD_RIGHT)
	await process_frame
	_expect(is_equal_approx(spin.value, spin.max_value) and root.gui_get_focus_owner() == line,
		"The numeric step is consumed at max so the pad cannot escape the field")

	if not _expect(cross._color_fields.size() > 0, "Crosshair exposes hex colour fields"):
		menu.queue_free()
		return
	var hex: LineEdit = cross._color_fields[0]
	var pickers := cross.find_children("*", "ColorPickerButton", true, false)
	if not _expect(not pickers.is_empty(), "Crosshair exposes colour pickers"):
		menu.queue_free()
		return
	var picker := pickers[0] as ColorPickerButton
	hex.text = ""
	hex.grab_focus()
	await process_frame
	_push_pad(JOY_BUTTON_A)
	await process_frame
	await process_frame
	_expect(cross._keyboard.is_open(), "Pad A on the hex field opens the on-screen keyboard")
	for key in ["0", "0", "F", "F", "0", "0"]:
		await _activate_osk_key(cross._keyboard, key)
	await _activate_osk_key(cross._keyboard, OnScreenKeyboard.CONFIRM_KEY)
	_expect(not cross._keyboard.is_open(), "Terminer closes the colour keyboard")
	_expect(picker.color.r < 0.01 and picker.color.g > 0.99 and picker.color.b < 0.01,
		"Typing 00FF00 through the pad keyboard sets an arbitrary green colour")
	menu.queue_free()
	await process_frame


## Rebuilding the gamepad page after a reset frees the focused button. The
## screen must give the pad a new focus owner inside the page, otherwise
## D-pad/A stop working until it is closed and reopened.
func _check_gamepad_reset_focus() -> void:
	root.content_scale_size = Vector2i(1280, 720)
	root.size = Vector2i(1280, 720)
	var menu := SettingsMenu.new()
	root.add_child(menu)
	await process_frame
	await process_frame
	menu._select_tab(3)
	await process_frame
	await process_frame
	var page := menu._tabs.get_tab_control(3)
	var reset: Button = null
	for node in page.find_children("*", "Button", true, false):
		var button := node as Button
		if button != null and button.text.begins_with("Rétablir"):
			reset = button
			break
	if not _expect(reset != null, "Gamepad reset button exists"):
		menu.queue_free()
		return
	reset.grab_focus()
	await process_frame
	menu._reset_device(InputBindings.Device.GAMEPAD)
	await process_frame
	await process_frame
	var focus := root.gui_get_focus_owner()
	_expect(focus != null and page.is_ancestor_of(focus) and MenuFocus.is_focusable(focus),
		"Resetting the gamepad restores pad focus inside the settings page")
	menu.queue_free()
	await process_frame


func _push_pad(button: JoyButton) -> void:
	var press := InputEventJoypadButton.new()
	press.device = 0
	press.button_index = button
	press.pressed = true
	root.push_input(press)
	var release := press.duplicate() as InputEventJoypadButton
	release.pressed = false
	root.push_input(release)


func _activate_osk_key(keyboard: OnScreenKeyboard, label: String) -> void:
	var target: Button = null
	for node in keyboard.find_children("*", "Button", true, false):
		var button := node as Button
		if button != null and button.text == label:
			target = button
			break
	if not _expect(target != null, "On-screen keyboard exposes %s" % label):
		return
	target.grab_focus()
	await process_frame
	_push_pad(JOY_BUTTON_A)
	await process_frame


class MainMenuScenes:
	const MOVEMENT := "res://labs/movement_lab/movement_lab.tscn"
	const ARENA := "res://labs/arena_lab/arena_training_lab.tscn"
	const HARVEST := "res://labs/harvesting_lab/mining_lab.tscn"
	const MULTIPLAYER := "res://network/multiplayer_lab.tscn"


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: %s" % label)
	else:
		_failures += 1
		print("FAIL: %s" % label)
	return condition
