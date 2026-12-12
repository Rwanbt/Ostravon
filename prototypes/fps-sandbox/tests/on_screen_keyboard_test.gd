extends SceneTree

## Headless recipe for the gamepad text-entry and controller contracts: a
## pad-only player opens the on-screen keyboard from the multiplayer nickname or
## address field, browses the keys with the D-pad, validates with A, cancels with
## B (or Escape) and gets the focus back on the field. The physical keyboard path
## must stay untouched. The same suite pins the lobby numeric fields (D-pad
## steps, bounds, hidden fields) and the in-game B release edge (resume never on
## the press: B is also the crouch button).

const MULTIPLAYER := "res://network/multiplayer_lab.tscn"
const VIEWPORT := Vector2i(1280, 720)

var _checks := 0
var _failures := 0


class StubControls:
	extends LocalFpsInput

	var suspended := true
	var captured := false

	func _ready() -> void:
		pass

	func _physics_process(_delta: float) -> void:
		pass

	func set_suspended(value: bool) -> void:
		suspended = value

	func set_capture(value: bool) -> void:
		captured = value

	func is_captured() -> bool:
		return captured


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_set_viewport(VIEWPORT)
	await _check_helper_contract()
	await _check_lobby_text_entry()
	await _check_settings_text_fields()
	await _check_controller_gaps()
	await _check_in_game_back_release()
	print("On-screen keyboard: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


## The helper is screen-agnostic: any panel can hand it a LineEdit and get the
## same modal focus trap, cancel and confirm behavior (HUD, crosshair settings).
func _check_helper_contract() -> void:
	MenuFocus.install_gamepad_ui_actions()
	_expect(OnScreenKeyboard.is_gamepad_accept(_pad_event(JOY_BUTTON_A)),
		"Pad A is a text-entry accept")
	_expect(not OnScreenKeyboard.is_gamepad_accept(_pad_event(JOY_BUTTON_A, false)),
		"Releasing A is not a text-entry accept")
	_expect(not OnScreenKeyboard.is_gamepad_accept(_pad_event(JOY_BUTTON_B)),
		"Pad B is not a text-entry accept")
	_expect(not OnScreenKeyboard.is_gamepad_accept(_key_event(KEY_ENTER, "\n")),
		"Keyboard Enter keeps the LineEdit path and never opens the keyboard")

	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(panel)
	var field := LineEdit.new()
	field.text = "Joueur"
	panel.add_child(field)
	var button := Button.new()
	button.text = "Valider"
	panel.add_child(button)
	var keyboard := OnScreenKeyboard.new()
	keyboard.name = "OnScreenKeyboard"
	keyboard.attach_to(field)
	await _settle()
	_expect(keyboard.get_parent() == host,
		"attach_to mounts the keyboard on the screen root")
	_expect(not keyboard.is_open() and not keyboard.visible, "The keyboard starts closed")

	field.grab_focus()
	await _settle()
	keyboard.open_here(field, OnScreenKeyboard.Layout.TEXT, "Pseudo")
	await _settle(2)
	_expect(keyboard.is_open() and keyboard.visible, "open() shows the modal keyboard")
	_expect(MenuFocus.owns_focus(keyboard, root.gui_get_focus_owner()),
		"The keyboard owns the focus while open")
	_expect(_focusable_count(panel) == 0, "Background controls leave the focus graph")
	for step in 16:
		_press(&"ui_down" if step % 2 == 0 else &"ui_right")
		await _settle(1)
	_expect(MenuFocus.owns_focus(keyboard, root.gui_get_focus_owner()),
		"D-pad cannot escape the keyboard modal")

	var original := field.text
	await _activate_key(keyboard, "A")
	_expect(field.text == original + "A", "A activates the focused key into the field")
	await _activate_key(keyboard, OnScreenKeyboard.BACKSPACE_KEY)
	_expect(field.text == original, "Effacer removes the last character")
	await _activate_key(keyboard, OnScreenKeyboard.SPACE_KEY)
	_expect(field.text == original + " ", "Espace inserts a space")
	_push_pad(JOY_BUTTON_B)
	await _settle(2)
	_expect(not keyboard.is_open() and not keyboard.visible,
		"Pad B closes the keyboard modal")
	_expect(field.text == original, "B cancels and restores the original text")
	_expect(root.gui_get_focus_owner() == field and field.is_editing(),
		"Closing returns the focus to the edited field")
	_expect(_focusable_count(panel) == 2, "Background controls return to the focus graph")

	keyboard.open_here(field, OnScreenKeyboard.Layout.TEXT, "Pseudo")
	await _settle(1)
	await _activate_key(keyboard, "Z")
	await _activate_key(keyboard, OnScreenKeyboard.CONFIRM_KEY)
	_expect(not keyboard.is_open() and field.text == original + "Z",
		"Terminer keeps the typed text")
	keyboard.open_here(field, OnScreenKeyboard.Layout.TEXT, "Pseudo")
	await _settle(1)
	await _activate_key(keyboard, "Q")
	_push_key(KEY_ESCAPE, "")
	await _settle(2)
	_expect(not keyboard.is_open() and field.text == original + "Z",
		"Escape cancels the keyboard and restores the text")

	_push_key(KEY_Q, "q")
	await _settle(1)
	_expect(field.text == original + "Zq",
		"The physical keyboard still types into the field afterwards")

	keyboard.open_here(field, OnScreenKeyboard.Layout.TEXT, "Pseudo")
	await _settle(1)
	await _activate_key(keyboard, OnScreenKeyboard.SHIFT_KEY)
	await _activate_key(keyboard, "v")
	await _activate_key(keyboard, "+")
	_expect(field.text == original + "Zqv+",
		"Maj types lowercase letters and Base64 punctuation")
	await _activate_key(keyboard, OnScreenKeyboard.CONFIRM_KEY)
	_expect(not keyboard.is_open() and field.text == original + "Zqv+",
		"The shift state does not leak out of the keyboard")
	keyboard.open_here(field, OnScreenKeyboard.Layout.TEXT, "Pseudo")
	await _settle(1)
	_expect(root.gui_get_focus_owner() == _key_button(keyboard, "A"),
		"Reopening starts again on the uppercase layout")
	_push_pad(JOY_BUTTON_B)
	await _settle(2)
	keyboard.queue_free()
	host.queue_free()
	await _settle()


## Real lobby scene: the nickname opens the text layout, the address opens the
## address layout, and B never leaves the lobby while a field is being edited.
func _check_lobby_text_entry() -> void:
	_expect(change_scene_to_file(MULTIPLAYER) == OK, "Multiplayer lobby loads")
	await scene_changed
	await _settle(3)
	var lab = current_scene
	_expect(lab != null and lab._keyboard is OnScreenKeyboard,
		"The lobby owns an on-screen keyboard")
	var name_field: LineEdit = lab._name_field
	var address_field: LineEdit = lab._address_field
	_expect(name_field.text == "Joueur" and address_field.text == "127.0.0.1",
		"The lobby keeps its nickname and address defaults")

	name_field.grab_focus()
	await _settle(2)
	_expect(lab._menu_status.text.contains("A · Saisir"),
		"A focused text field advertises the pad text entry")
	_push_pad(JOY_BUTTON_A)
	await _settle(3)
	_expect(lab._keyboard.is_open() and lab._keyboard.visible,
		"Pad A on the nickname opens the keyboard")
	_expect(root.gui_get_focus_owner() == _key_button(lab._keyboard, "A"),
		"The text layout starts on the letter A")
	_expect(_focusable_count(lab._panel) == 0,
		"The lobby menu leaves the focus graph under the keyboard")
	_push_pad(JOY_BUTTON_A)
	await _settle(2)
	_expect(name_field.text == "JoueurA", "Pad A types the focused nickname key")
	_press(&"ui_right")
	await _settle(2)
	_expect(root.gui_get_focus_owner() == _key_button(lab._keyboard, "Z"),
		"D-pad right reaches the next letter")
	_push_pad(JOY_BUTTON_A)
	await _settle(2)
	_expect(name_field.text == "JoueurAZ", "The second pad A types Z")
	_push_pad(JOY_BUTTON_B)
	await _settle(2)
	_expect(not lab._keyboard.is_open() and current_scene == lab,
		"B cancels the nickname keyboard without leaving the lobby")
	_expect(name_field.text == "Joueur", "B restores the nickname")
	_expect(root.gui_get_focus_owner() == name_field,
		"B returns the focus to the nickname field")
	_expect(_focusable_count(lab._panel) > 0, "The lobby focus graph is restored")
	_push_pad(JOY_BUTTON_B)
	await _settle(2)
	_expect(root.gui_get_focus_owner() == lab._join_button,
		"The second B still leaves text entry for the Join action")

	address_field.grab_focus()
	await _settle(1)
	_push_pad(JOY_BUTTON_A)
	await _settle(3)
	_expect(lab._keyboard.is_open(), "Pad A on the address opens the keyboard")
	_expect(root.gui_get_focus_owner() == _key_button(lab._keyboard, "1"),
		"The address layout starts on the digit 1")
	_push_pad(JOY_BUTTON_A)
	await _settle(2)
	_expect(address_field.text == "127.0.0.11", "Pad A types a digit into the address")
	await _activate_key(lab._keyboard, ".")
	await _activate_key(lab._keyboard, "5")
	_expect(address_field.text == "127.0.0.11.5", "Digits and dots build an address")
	await _activate_key(lab._keyboard, OnScreenKeyboard.CONFIRM_KEY)
	_expect(not lab._keyboard.is_open() and address_field.text == "127.0.0.11.5",
		"Terminer keeps the address and closes the keyboard")
	_expect(root.gui_get_focus_owner() == address_field,
		"The address field gets the focus back")

	_push_key(KEY_ENTER, "")
	await _settle(2)
	_expect(not lab._keyboard.is_open(),
		"Keyboard Enter never opens the keyboard on the focused field")

	var settings_button := _button_with_text(lab._panel, "Paramètres")
	_expect(settings_button != null, "The lobby exposes its settings action")
	settings_button.grab_focus()
	await _settle(1)
	_push_pad(JOY_BUTTON_A)
	await _settle(3)
	_expect(lab._settings.visible and not lab._keyboard.is_open(),
		"Pad A on a button still activates the button, not the keyboard")
	_push_pad(JOY_BUTTON_B)
	await _settle(3)
	_expect(not lab._settings.visible and not lab._keyboard.is_open(),
		"Pad B closes the settings overlay without opening the keyboard")


## Real settings overlay (opened from the lobby): the crosshair and HUD tabs open
## the same keyboard for their profile name and share code. B and Escape cancel
## the text entry before the settings menu can close, and the focus returns to
## the field that was being edited.
func _check_settings_text_fields() -> void:
	var lab = current_scene
	var settings_button := _button_with_text(lab._panel, "Paramètres")
	settings_button.grab_focus()
	await _settle(1)
	_push_pad(JOY_BUTTON_A)
	await _settle(3)
	_expect(lab._settings.visible, "The settings overlay opens for the tab checks")
	var settings = lab._settings
	settings._select_tab(5)
	await _settle(3)
	var crosshair = settings._tabs.get_child(5)
	_expect(crosshair is CrosshairSettingsTab and crosshair._keyboard is OnScreenKeyboard,
		"The crosshair tab owns an on-screen keyboard")
	_expect(crosshair._keyboard.get_parent() == lab,
		"The tab keyboard is mounted on the screen root, above the menu")
	_push_pad(JOY_BUTTON_A)
	await _settle(2)
	_expect(not crosshair._keyboard.is_open(),
		"Pad A on the settings navigation never opens the keyboard")

	var profile_name: LineEdit = crosshair._profile_name
	var original_name := profile_name.text
	profile_name.grab_focus()
	await _settle(1)
	_push_pad(JOY_BUTTON_A)
	await _settle(3)
	_expect(crosshair._keyboard.is_open() and crosshair._keyboard.visible,
		"Pad A on the crosshair profile name opens the keyboard")
	_expect(MenuFocus.owns_focus(crosshair._keyboard, root.gui_get_focus_owner()),
		"The crosshair keyboard owns the focus")
	_expect(_focusable_count(settings) == 0,
		"Settings controls leave the focus graph under the crosshair keyboard")
	for step in 12:
		_press(&"ui_down" if step % 2 == 0 else &"ui_right")
		await _settle(1)
	_expect(MenuFocus.owns_focus(crosshair._keyboard, root.gui_get_focus_owner()),
		"D-pad cannot escape the crosshair keyboard")
	await _activate_key(crosshair._keyboard, "P")
	_expect(profile_name.text == original_name + "P",
		"Pad typing fills the crosshair profile name")
	_push_pad(JOY_BUTTON_B)
	await _settle(2)
	_expect(settings.visible, "B cancels the keyboard without closing the settings")
	_expect(not crosshair._keyboard.is_open() and profile_name.text == original_name,
		"B restores the crosshair profile name")
	_expect(root.gui_get_focus_owner() == profile_name and profile_name.is_editing(),
		"The crosshair profile name gets the focus back")
	_expect(_focusable_count(settings) > 0, "The settings focus graph is restored")

	_push_pad(JOY_BUTTON_A)
	await _settle(2)
	_expect(crosshair._keyboard.is_open(), "Pad A reopens the crosshair keyboard")
	await _activate_key(crosshair._keyboard, OnScreenKeyboard.SHIFT_KEY)
	await _activate_key(crosshair._keyboard, "p")
	await _activate_key(crosshair._keyboard, "r")
	await _activate_key(crosshair._keyboard, "+")
	_expect(profile_name.text == original_name + "pr+",
		"Maj types a lowercase profile name with Base64 punctuation")
	_push_key(KEY_ESCAPE, "")
	await _settle(2)
	_expect(settings.visible and not crosshair._keyboard.is_open()
		and profile_name.text == original_name,
		"Escape cancels the keyboard without closing the settings")
	_expect(root.gui_get_focus_owner() == profile_name,
		"Escape returns the focus to the crosshair profile name")

	settings._select_tab(6)
	await _settle(3)
	var hud = settings._tabs.get_child(6)
	_expect(hud._keyboard is OnScreenKeyboard,
		"The HUD tab owns an on-screen keyboard")
	var share_code: LineEdit = hud._share_code
	share_code.grab_focus()
	await _settle(1)
	_push_pad(JOY_BUTTON_A)
	await _settle(3)
	_expect(hud._keyboard.is_open(), "Pad A on the HUD share code opens the keyboard")
	for character in ["O", "S", "H", "1", ":"]:
		await _activate_key(hud._keyboard, character)
	_expect(share_code.text == "OSH1:", "The HUD share code prefix can be typed")
	_push_pad(JOY_BUTTON_B)
	await _settle(2)
	_expect(settings.visible and not hud._keyboard.is_open() and share_code.text.is_empty(),
		"B cancels the HUD share code without closing the settings")

	var hud_name: LineEdit = hud._profile_name
	hud_name.grab_focus()
	await _settle(1)
	_push_pad(JOY_BUTTON_A)
	await _settle(3)
	_expect(hud._keyboard.is_open(), "Pad A on the HUD profile name opens the keyboard")
	for character in ["A", "T", "H"]:
		await _activate_key(hud._keyboard, character)
	await _activate_key(hud._keyboard, OnScreenKeyboard.CONFIRM_KEY)
	_expect(not hud._keyboard.is_open() and hud_name.text == "ATH",
		"Terminer keeps the HUD profile name")
	_push_pad(JOY_BUTTON_B)
	await _settle(3)
	_expect(not settings.visible and not lab._keyboard.is_open(),
		"Pad B closes the settings once the keyboard is closed")


## Lobby numeric fields: a focused SpinBox steps with D-pad left/right before
## GUI focus navigation can move away, respects its bounds, and never steps
## while it is not editable.
func _check_controller_gaps() -> void:
	var lab = current_scene
	_expect(lab != null and lab._session.local_id == 0,
		"The lobby is ready for the numeric field checks")
	var port := lab._port_field as SpinBox
	var jitter := lab._jitter_field as SpinBox
	var loss := lab._loss_field as SpinBox
	_expect(port != null and jitter != null and loss != null,
		"The lobby exposes its UDP port and network condition fields")

	_focus_spin(port)
	await _settle(2)
	_expect(_spin_has_focus(port), "The UDP port field takes the focus")
	var port_start := port.value
	_push_pad(JOY_BUTTON_DPAD_RIGHT)
	await _settle(2)
	_expect(port.value == port_start + port.step, "D-pad right increments the UDP port")
	_expect(_spin_has_focus(port), "The UDP port keeps the focus while stepping")
	_push_pad(JOY_BUTTON_DPAD_LEFT)
	await _settle(2)
	_expect(port.value == port_start, "D-pad left decrements the UDP port")
	port.value = port.max_value
	_focus_spin(port)
	await _settle(2)
	_push_pad(JOY_BUTTON_DPAD_RIGHT)
	await _settle(2)
	_expect(port.value == port.max_value, "The UDP port stops at its maximum")
	_expect(_spin_has_focus(port), "The UDP port keeps the focus at its bound")
	port.value = port_start

	_focus_spin(jitter)
	await _settle(2)
	var jitter_start := jitter.value
	_push_pad(JOY_BUTTON_DPAD_RIGHT)
	await _settle(2)
	_expect(jitter.value == jitter_start + jitter.step, "D-pad steps the jitter field")
	_push_pad(JOY_BUTTON_DPAD_LEFT)
	await _settle(2)
	_expect(jitter.value == jitter_start, "D-pad steps the jitter field back")

	loss.value = loss.max_value
	_focus_spin(loss)
	await _settle(2)
	_push_pad(JOY_BUTTON_DPAD_RIGHT)
	await _settle(2)
	_expect(loss.value == loss.max_value, "The packet loss field stops at its maximum")
	loss.value = 0.0

	_focus_spin(port)
	await _settle(2)
	_press(&"ui_down")
	await _settle(2)
	_expect(port.value == port_start, "D-pad up/down does not adjust the value")

	loss.editable = false
	_focus_spin(loss)
	await _settle(2)
	_expect(_spin_has_focus(loss), "The locked field still takes the focus")
	var locked := loss.value
	_push_pad(JOY_BUTTON_DPAD_RIGHT)
	await _settle(2)
	_expect(loss.value == locked, "A locked SpinBox ignores the D-pad")
	loss.editable = true


## In game, B resumes only on the release; the release that follows a text entry
## exit is swallowed, and a field left focused in the hidden menu never eats
## gameplay input.
func _check_in_game_back_release() -> void:
	var lab = current_scene
	var controls := StubControls.new()
	var avatar := ArenaNetworkAvatar.new()
	avatar.nickname = "Test"
	avatar.controls = controls
	lab._session.players[1] = avatar
	lab._session.local_id = 1
	lab._join_button.grab_focus()
	lab._panel.show()
	await _settle(2)

	root.push_input(_pad_event(JOY_BUTTON_B, true))
	await _settle(2)
	_expect(lab._panel.visible and not controls.captured,
		"B press does not resume the in-game session menu")
	root.push_input(_pad_event(JOY_BUTTON_B, false))
	await _settle(2)
	_expect(not lab._panel.visible and controls.captured and not controls.suspended,
		"B release resumes the in-game session")

	lab._restore_menu()
	controls.set_suspended(true)
	controls.set_capture(false)
	await _settle(2)
	lab._name_field.grab_focus()
	await _settle(1)
	root.push_input(_pad_event(JOY_BUTTON_B, true))
	await _settle(2)
	_expect(not lab._name_field.has_focus(), "B press leaves the nickname field")
	root.push_input(_pad_event(JOY_BUTTON_B, false))
	await _settle(2)
	_expect(lab._panel.visible and not controls.captured,
		"The release after text entry does not resume")

	_push_key(KEY_ESCAPE, "")
	await _settle(2)
	_expect(not lab._panel.visible and controls.captured,
		"Escape still resumes immediately")

	lab._restore_menu()
	await _settle(2)
	var port := lab._port_field as SpinBox
	_focus_spin(port)
	await _settle(2)
	var port_value := port.value
	lab._resume()
	await _settle(2)
	_push_pad(JOY_BUTTON_DPAD_RIGHT)
	await _settle(2)
	_expect(port.value == port_value,
		"A hidden menu field ignores the D-pad in game")

	lab._session.players.clear()
	lab._session.local_id = 0
	lab._session.message = "Hors ligne"
	lab._panel.show()
	lab._restore_menu()
	await _settle(2)
	avatar.free()
	controls.free()


func _focus_spin(spin: SpinBox) -> void:
	spin.get_line_edit().grab_focus()


func _spin_has_focus(spin: SpinBox) -> bool:
	var focus := root.gui_get_focus_owner()
	return focus == spin or focus == spin.get_line_edit()


func _key_button(keyboard: OnScreenKeyboard, label: String) -> Button:
	for node in keyboard.find_children("*", "Button", true, false):
		var button := node as Button
		if button != null and button.text == label:
			return button
	return null


func _activate_key(keyboard: OnScreenKeyboard, label: String) -> void:
	var button := _key_button(keyboard, label)
	if button == null:
		_expect(false, "Key %s exists" % label)
		return
	button.grab_focus()
	await _settle(1)
	_push_pad(JOY_BUTTON_A)
	await _settle(2)


func _button_with_text(root_node: Node, label: String) -> Button:
	for node in root_node.find_children("*", "Button", true, false):
		var button := node as Button
		if button != null and button.text == label:
			return button
	return null


func _focusable_count(root_node: Node) -> int:
	var count := 0
	for node in root_node.find_children("*", "Control", true, false):
		var control := node as Control
		if control != null and control.focus_mode != Control.FOCUS_NONE:
			count += 1
	return count


func _set_viewport(size: Vector2i) -> void:
	root.content_scale_size = size
	root.size = size


func _pad_event(button: JoyButton, pressed := true) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = 0
	event.button_index = button
	event.pressed = pressed
	return event


func _key_event(key: Key, unicode: String) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.unicode = unicode.unicode_at(0) if not unicode.is_empty() else 0
	event.pressed = true
	return event


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	root.push_input(release)


func _push_pad(button: JoyButton) -> void:
	root.push_input(_pad_event(button, true))
	var release := _pad_event(button, false)
	root.push_input(release)


func _push_key(key: Key, unicode: String) -> void:
	Input.parse_input_event(_key_event(key, unicode))
	var release := InputEventKey.new()
	release.keycode = key
	release.physical_keycode = key
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()


func _settle(frames: int = 4) -> void:
	for frame in frames:
		await process_frame


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: %s" % label)
	else:
		_failures += 1
		push_error(label)
	return condition
