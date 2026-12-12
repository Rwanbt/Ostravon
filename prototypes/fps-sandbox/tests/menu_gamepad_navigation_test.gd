extends SceneTree

## Headless recipe for the player menu gamepad contract: initial and restored
## focus, D-pad reachability, the modal focus trap and the read-only results
## scroll. The screens are the real scenes/scripts; only the pause controls are
## stubbed so the suite does not need a full lab.

const MAIN_MENU := "res://ui/menus/main_menu.tscn"
const MULTIPLAYER := "res://network/multiplayer_lab.tscn"
const ACOUSTIC := "res://labs/acoustic_lab/acoustic_lab.tscn"
const VIEWPORT := Vector2i(1280, 720)
const TRAINING_VIEWPORT := Vector2i(960, 540)

var _checks := 0
var _failures := 0


class StubInput:
	extends LocalFpsInput

	var suspended := false
	var captured := true
	## Mirrors the real poll that leaked crouch when the back press resumed.
	var crouch_polls := 0

	func _ready() -> void:
		pass

	func _physics_process(_delta: float) -> void:
		if suspended or not captured:
			return
		if Input.is_action_pressed(&"crouch"):
			crouch_polls += 1

	func set_suspended(value: bool) -> void:
		suspended = value
		if value:
			captured = false

	func set_capture(value: bool) -> void:
		captured = value

	func is_captured() -> bool:
		return captured


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_set_viewport(VIEWPORT)
	await _check_main_menu()
	await _check_gesture_pad_navigation()
	await _check_pause_menu()
	await _check_pause_back_hold()
	await _check_training_panel()
	await _check_multiplayer()
	await _check_acoustic_lab()
	print("Menu gamepad navigation: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_main_menu() -> void:
	_expect(change_scene_to_file(MAIN_MENU) == OK, "Main menu loads")
	await scene_changed
	await _settle()
	var menu = current_scene
	_expect(menu != null and menu.has_method("_show_settings"), "Main menu scene is ready")
	_expect(_count_pad(&"ui_accept", JOY_BUTTON_A) == 1 and _count_pad(&"ui_cancel", JOY_BUTTON_B) == 1,
		"One gamepad A/B event per UI action after repeated installs")
	var buttons: Array[Node] = menu._buttons.get_children()
	var settings_button: Button = null
	for node: Node in buttons:
		if (node as Button).text == "Paramètres":
			settings_button = node
	if not _expect(settings_button != null, "Main menu exposes the settings action"):
		return
	_expect(root.gui_get_focus_owner() == buttons[0], "Main menu seeds the first action")
	for index in range(1, buttons.size()):
		_press(&"ui_down")
		await _settle(2)
		_expect(root.gui_get_focus_owner() == buttons[index],
			"D-pad down reaches main action %d" % index)
	_press(&"ui_up")
	await _settle(2)
	_expect(root.gui_get_focus_owner() == settings_button, "D-pad up returns to the settings action")
	_push_pad(JOY_BUTTON_A)
	await _settle(3)
	_expect(menu._settings.visible, "Pad A opens the settings overlay")
	_expect(MenuFocus.owns_focus(menu._settings, root.gui_get_focus_owner()),
		"Settings overlay owns the focus")
	var suspended := true
	for button: Node in buttons:
		if (button as Control).focus_mode != Control.FOCUS_NONE:
			suspended = false
	_expect(suspended and menu._suspended_focus.size() == buttons.size(),
		"Background actions leave the focus graph while settings is open")
	for step in 12:
		_press(&"ui_down" if step % 2 == 0 else &"ui_up")
		await _settle(1)
	_expect(MenuFocus.owns_focus(menu._settings, root.gui_get_focus_owner()),
		"D-pad cannot escape the settings modal")
	_push_pad(JOY_BUTTON_B)
	await _settle(3)
	_expect(not menu._settings.visible, "Pad B closes the settings overlay")
	_expect(root.gui_get_focus_owner() == settings_button, "Closing settings restores the opener action")
	var restored := true
	for button: Node in buttons:
		if (button as Control).focus_mode == Control.FOCUS_NONE:
			restored = false
	_expect(restored, "Background actions return to the focus graph")
	_push_pad(JOY_BUTTON_A)
	await _settle(3)
	_expect(menu._settings.visible, "Pad A reopens the settings overlay")
	_push_key(KEY_ESCAPE)
	await _settle(3)
	_expect(not menu._settings.visible and root.gui_get_focus_owner() == settings_button,
		"Escape still closes settings and restores the opener")


## The gesture chooser is drivable with the pad alone and never moves the page
## under it: A opens the chooser on Combo, the D-pad reaches Appui long, A starts
## that capture, B cancels it, and the focus returns to the row button without
## touching the Manette page scroll.
func _check_gesture_pad_navigation() -> void:
	var menu = current_scene
	_push_pad(JOY_BUTTON_A)
	await _settle(3)
	var settings: SettingsMenu = menu._settings
	_expect(settings.visible, "Pad A reopens the settings overlay for the gesture check")
	settings._select_tab(3)
	await _settle(2)
	var page := settings._tabs.get_tab_control(3)
	var scroll := page.get_child(0) as ScrollContainer
	var gamepad := InputBindings.Device.GAMEPAD
	var jump_gesture: Button = settings._gesture_buttons[gamepad].get(&"jump")
	if not _expect(scroll != null and jump_gesture != null,
			"The Manette page exposes the jump gesture button"):
		return
	jump_gesture.grab_focus()
	await _settle(2)
	var row_offset := jump_gesture.get_global_rect().position.y - scroll.get_global_rect().position.y
	scroll.scroll_vertical = maxi(0, scroll.scroll_vertical + int(row_offset) - 40)
	await _settle(2)
	var scroll_before := scroll.scroll_vertical
	var capture := settings._gesture_capture as GamepadGestureCapture
	_push_pad(JOY_BUTTON_A)
	await _settle(3)
	_expect(capture.is_open() and capture.gui_get_focus_owner()
		== capture._mode_buttons[PlayerPreferences.GESTURE_KIND_COMBO],
		"Pad A opens the chooser and focuses the Combo command")
	_push_pad(JOY_BUTTON_DPAD_DOWN)
	await _settle(1)
	_expect(capture.gui_get_focus_owner()
		== capture._mode_buttons[PlayerPreferences.GESTURE_KIND_LONG],
		"D-pad down reaches the long press command")
	_push_pad(JOY_BUTTON_A)
	await _settle(2)
	_expect(capture.is_capturing() and capture._mode == PlayerPreferences.GESTURE_KIND_LONG,
		"Pad A starts the long press capture")
	_push_pad(JOY_BUTTON_B)
	await _settle(3)
	_expect(not capture.is_open() and root.gui_get_focus_owner() == jump_gesture,
		"Pad B cancels the capture and returns the focus to the row button")
	_expect((root.get_node("Preferences") as PlayerPreferences).gesture_for(&"jump").is_empty(),
		"Cancelling the capture writes no gesture")
	_expect(scroll.scroll_vertical == scroll_before,
		"Opening and cancelling the chooser never moves the page scroll")


func _check_pause_menu() -> void:
	var stub := StubInput.new()
	root.add_child(stub)
	var pause := PauseMenu.new()
	pause.setup(stub, null)
	root.add_child(pause)
	await _settle()
	pause.open()
	await _settle()
	_expect(pause.is_open() and pause._panel.visible and pause._resume_button.has_focus(),
		"Pause seeds the resume action")
	_press(&"ui_down")
	await _settle(2)
	_expect(root.gui_get_focus_owner() is Button
		and (root.gui_get_focus_owner() as Button).text == "Paramètres",
		"D-pad reaches the pause settings action")
	_push_pad(JOY_BUTTON_A)
	await _settle(3)
	_expect(pause._settings.visible and not pause._panel.visible, "Pad A opens pause settings")
	_push_pad(JOY_BUTTON_B)
	await _settle(3)
	_expect(pause._panel.visible and root.gui_get_focus_owner() is Button
		and (root.gui_get_focus_owner() as Button).text == "Paramètres",
		"Pad B closes pause settings and restores its opener")
	_push_key(KEY_ESCAPE)
	await _settle(2)
	_expect(not pause.is_open() and stub.captured, "Escape resumes the game")
	_push_pad(JOY_BUTTON_START)
	await _settle(2)
	_expect(pause.is_open() and pause._panel.visible, "Start reopens the pause panel")
	var training := ArenaTrainingPanel.new()
	pause.add_child(training)
	pause._training = training
	training.open(ArenaTrainingConfig.new(), "", {})
	await _settle(2)
	_expect(pause.is_open() and training.visible
		and root.gui_get_focus_owner() == training._fields["exercise"],
		"Training seeds the exercise field")
	_push_pad(JOY_BUTTON_B)
	await _settle(3)
	_expect(not training.visible and pause._panel.visible,
		"Pad B returns from training to the pause panel")
	_expect(root.gui_get_focus_owner() == pause._resume_button,
		"Training close restores the pause focus")
	_push_pad(JOY_BUTTON_B)
	await _settle(2)
	_expect(not pause.is_open() and stub.captured, "Pad B resumes the game")
	pause.queue_free()
	stub.queue_free()
	await _settle()


## Escape opens the panel and B closes it. B is also the gameplay crouch button,
## so the panel must resume on its release, never on the press, and the release
## that follows a modal close must be swallowed.
func _check_pause_back_hold() -> void:
	var stub := StubInput.new()
	root.add_child(stub)
	var pause := PauseMenu.new()
	pause.setup(stub, null)
	root.add_child(pause)
	await _settle()
	_expect(stub.is_captured(), "Pause back test starts with the mouse captured")
	_push_key(KEY_ESCAPE)
	await _settle(2)
	_expect(pause.is_open() and pause._panel.visible,
		"Escape opens the pause panel and its release keeps it open")
	_push_pad_press(JOY_BUTTON_B)
	await _settle(2)
	await _physics(3)
	_expect(pause.is_open() and pause._panel.visible,
		"Holding pad B keeps the pause panel open until release")
	_expect(stub.crouch_polls == 0,
		"Holding pad B does not leak crouch into the player")
	_push_pad_release(JOY_BUTTON_B)
	await _settle(2)
	await _physics(3)
	_expect(not pause.is_open() and stub.captured,
		"Releasing pad B resumes the game")
	_expect(stub.crouch_polls == 0,
		"Resuming on the pad B release does not leak crouch")
	pause.queue_free()
	stub.queue_free()
	await _settle()


func _check_training_panel() -> void:
	_set_viewport(TRAINING_VIEWPORT)
	var panel := ArenaTrainingPanel.new()
	root.add_child(panel)
	await _settle()
	var config := ArenaTrainingConfig.new()
	config.normalize()
	panel.open(config, "Rapport")
	await _settle(2)
	_expect(root.gui_get_focus_owner() == panel._fields["exercise"],
		"Training config seeds the exercise field")
	var reached_config := false
	for step in 4:
		_press(&"ui_down")
		await _settle(1)
		var config_focus := root.gui_get_focus_owner()
		if config_focus is SpinBox or config_focus is LineEdit or config_focus is OptionButton:
			reached_config = true
			break
	_expect(reached_config, "D-pad reaches the training configuration fields")
	var stats := ArenaTrainingStats.new()
	stats.elapsed = 60.0
	stats.shots = 20
	stats.hits = 10
	stats.kills = 3
	stats.deaths = 1
	stats.melee_hits = 2
	stats.weapon_stats[0] = {"shots": 20, "hits": 10, "damage": 100.0, "kills": 3, "head_hits": 1}
	var results := {"metrics": stats.snapshot(), "completed": true,
		"comparison": "Session comparable précédente : précision +2.0 points",
		"wins": 0, "losses": 0}
	panel.open(config, "Rapport", results)
	await _settle(3)
	_expect(root.gui_get_focus_owner() == panel._results_tab,
		"Completed training focuses the results tab")
	_press(&"ui_down")
	await _settle(2)
	_expect(root.gui_get_focus_owner() == panel._results_scroll,
		"D-pad reaches the results view")
	var before := panel._results_scroll.scroll_vertical
	for step in 4:
		_press(&"ui_down")
		await _settle(1)
	_expect(panel._results_scroll.scroll_vertical > before,
		"D-pad scrolls the results view")
	_expect(root.gui_get_focus_owner() == panel._results_scroll,
		"Results view keeps the focus while scrolling")
	var scroll := panel._results_scroll
	var bar := scroll.get_v_scroll_bar()
	var limit := int(maxf(0.0, bar.max_value - bar.page))
	_expect(limit > 0, "Results content is taller than the results view")
	var guard := 0
	while scroll.scroll_vertical < limit and guard < 40:
		_press(&"ui_down")
		await _settle(1)
		guard += 1
	_expect(scroll.scroll_vertical == limit and root.gui_get_focus_owner() == scroll,
		"Results view keeps the focus while it reaches the bottom edge")
	_press(&"ui_down")
	await _settle(1)
	_expect(root.gui_get_focus_owner() == panel._results_tab,
		"Down at the bottom edge returns the focus to the results tab")
	scroll.grab_focus()
	scroll.scroll_vertical = 0
	await _settle(2)
	_press(&"ui_up")
	await _settle(1)
	_expect(root.gui_get_focus_owner() == panel._results_tab,
		"Up at the top edge returns the focus to the results tab")
	panel._config_tab.grab_focus()
	await _settle(1)
	_push_pad(JOY_BUTTON_A)
	await _settle(2)
	_expect(not panel._results_active and panel._config_scroll.visible,
		"Pad A on the configuration tab shows the configuration form")
	_expect(root.gui_get_focus_owner() == panel._config_tab,
		"Entering configuration keeps the tab focus")
	_press(&"ui_down")
	await _settle(1)
	_expect(root.gui_get_focus_owner() == panel._fields["exercise"],
		"Down from the configuration tab enters the first field")
	var locked := panel._fields["duration_seconds"] as SpinBox
	_expect(not locked.editable, "Free exercise keeps the duration read-only")
	locked.get_line_edit().grab_focus()
	await _settle(1)
	var locked_value := locked.value
	_push_pad(JOY_BUTTON_DPAD_RIGHT)
	await _settle(1)
	_expect(is_equal_approx(locked.value, locked_value),
		"Pad right does not edit a read-only numeric field")
	var timed := ArenaTrainingConfig.new()
	timed.exercise = ArenaTrainingConfig.Exercise.AIM
	timed.normalize()
	panel.open(timed, "Rapport")
	await _settle(2)
	var duration := panel._fields["duration_seconds"] as SpinBox
	_expect(duration.editable, "A timed exercise unlocks the duration field")
	_push_pad(JOY_BUTTON_DPAD_DOWN)
	await _settle(2)
	_expect(root.gui_get_focus_owner() == duration.get_line_edit(),
		"Pad down reaches the duration numeric editor")
	var duration_before := duration.value
	_push_pad(JOY_BUTTON_DPAD_RIGHT)
	await _settle(1)
	_expect(is_equal_approx(duration.value, duration_before + duration.step),
		"Pad right increases the duration value")
	_expect(root.gui_get_focus_owner() == duration.get_line_edit(),
		"Numeric stepping keeps the duration focus")
	_push_pad(JOY_BUTTON_DPAD_LEFT)
	await _settle(1)
	_expect(is_equal_approx(duration.value, duration_before),
		"Pad left restores the duration value")
	duration.value = duration.max_value
	await _settle(1)
	_push_pad(JOY_BUTTON_DPAD_RIGHT)
	await _settle(1)
	_expect(is_equal_approx(duration.value, duration.max_value),
		"Numeric stepping clamps at the duration maximum")
	_expect(root.gui_get_focus_owner() == duration.get_line_edit(),
		"Clamped numeric stepping keeps the duration focus")
	_push_pad(JOY_BUTTON_DPAD_DOWN)
	await _settle(2)
	_expect(root.gui_get_focus_owner() != duration.get_line_edit(),
		"Pad down still leaves the numeric editor")
	var delay := panel._fields["respawn_delay"] as SpinBox
	delay.get_line_edit().grab_focus()
	await _settle(1)
	var delay_before := delay.value
	_push_pad(JOY_BUTTON_DPAD_LEFT)
	await _settle(1)
	_expect(is_equal_approx(delay.value, delay_before - delay.step),
		"Pad left decreases another numeric field")
	_expect(root.gui_get_focus_owner() == delay.get_line_edit(),
		"Numeric stepping keeps the delay focus")
	var submitted: Array[ArenaTrainingConfig] = []
	panel.applied.connect(func(config: ArenaTrainingConfig): submitted.append(config))
	panel._submit()
	_expect(submitted.size() == 1 and is_equal_approx(submitted[0].respawn_delay, delay.value),
		"The stepped numeric value reaches the applied configuration")
	panel.queue_free()
	await _settle()
	_set_viewport(VIEWPORT)


func _check_multiplayer() -> void:
	_expect(change_scene_to_file(MULTIPLAYER) == OK, "Multiplayer lobby loads")
	await scene_changed
	await _settle(3)
	var lab = current_scene
	_expect(root.gui_get_focus_owner() == lab._join_button, "Multiplayer seeds the Join action")
	var reached := false
	for step in 8:
		_press(&"ui_up")
		await _settle(1)
		if root.gui_get_focus_owner() is LineEdit:
			reached = true
			break
	_expect(reached, "D-pad reaches a multiplayer text field")
	lab._restore_menu()
	await _settle(1)
	_expect(root.gui_get_focus_owner() is LineEdit,
		"A status refresh keeps the text field focus")
	_push_pad(JOY_BUTTON_B)
	await _settle(2)
	_expect(current_scene == lab, "First B leaves text entry without leaving the lobby")
	_expect(root.gui_get_focus_owner() == lab._join_button,
		"Leaving text entry returns to the Join action")
	var settings_button: Button = null
	for node in lab._panel.find_children("*", "Button", true, false):
		if node is Button and (node as Button).text == "Paramètres":
			settings_button = node
			break
	_expect(settings_button != null, "Multiplayer lobby exposes its settings action")
	settings_button.grab_focus()
	await _settle(1)
	_push_pad(JOY_BUTTON_A)
	await _settle(3)
	_expect(lab._settings.visible and not lab._panel.visible,
		"Pad A opens the multiplayer settings overlay")
	_push_pad(JOY_BUTTON_B)
	await _settle(3)
	_expect(lab._panel.visible and root.gui_get_focus_owner() == settings_button,
		"Pad B closes multiplayer settings and restores its opener")
	_push_pad(JOY_BUTTON_B)
	await scene_changed
	await _settle(2)
	_expect(current_scene != null and current_scene.scene_file_path == MAIN_MENU,
		"Pad B leaves the lobby for the main menu")


func _check_acoustic_lab() -> void:
	_expect(change_scene_to_file(ACOUSTIC) == OK, "Acoustic lab loads")
	await scene_changed
	await _settle(4)
	var lab = current_scene
	_expect(lab != null and lab is AcousticLab, "Acoustic lab scene is ready")
	_expect(root.gui_get_focus_owner() == lab._scenario,
		"Acoustic lab seeds the scenario selector")
	var scroll := lab.get_node("Interface/Panel/Margin/Scroll") as ScrollContainer
	_expect(scroll != null and scroll.follow_focus,
		"Acoustic controls scroll into view when focused")
	var reached := false
	for step in 6:
		_press(&"ui_down")
		await _settle(1)
		var focus := root.gui_get_focus_owner()
		if focus is OptionButton or focus is CheckButton or focus is Button:
			reached = true
			break
	_expect(reached, "D-pad reaches the acoustic controls")
	lab._fire.grab_focus()
	await _settle(2)
	_expect(scroll.scroll_vertical > 0,
		"Acoustic scroll follows the focused control")
	_push_pad(JOY_BUTTON_B)
	await scene_changed
	await _settle(2)
	_expect(current_scene != null and current_scene.scene_file_path == MAIN_MENU,
		"Pad B leaves the acoustic lab for the main menu")


func _set_viewport(size: Vector2i) -> void:
	root.content_scale_size = size
	root.size = size


func _count_pad(action: StringName, button: JoyButton) -> int:
	var count := 0
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button:
			count += 1
	return count


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	root.push_input(release)


## Pad events go through Input like a real device: the singleton action state
## is what the game input polls once the menu gives the controls back.
func _push_pad(button: JoyButton) -> void:
	_push_pad_press(button)
	_push_pad_release(button)


func _push_pad_press(button: JoyButton) -> void:
	_push_pad_event(button, true)


func _push_pad_release(button: JoyButton) -> void:
	_push_pad_event(button, false)


func _push_pad_event(button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 0
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## Keyboard events go through Input so the project's physical key mappings are
## exercised exactly like the real keyboard path.
func _push_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	var release := InputEventKey.new()
	release.keycode = key
	release.physical_keycode = key
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()


func _settle(frames: int = 4) -> void:
	for frame in frames:
		await process_frame


func _physics(frames: int = 1) -> void:
	for frame in frames:
		await physics_frame


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: %s" % label)
	else:
		_failures += 1
		push_error(label)
	return condition
