class_name PauseMenu
extends CanvasLayer

## Escape menu of the solo labs. Opening it suspends the local controls and
## frees the mouse; resuming recaptures it without firing, because the click
## that presses "Reprendre" is consumed by the button.

const MAIN_MENU := "res://ui/menus/main_menu.tscn"
const MENU_THEME := "res://ui/design_system/ostravon_theme.tres"

## Release owed by the back press that just changed state. The pause panel
## resumes on that release, never on the press: B is also the gameplay crouch
## button, so handing control back while it is held fed crouch to the player.
## A press that closed a modal or the training screen owes a swallowed release.
enum BackRelease { NONE, SWALLOW, RESUME }

var _controls: LocalFpsInput
var _calibration: FpsSettingsPanel
var _panel: PanelContainer
var _dimmer: ColorRect
var _resume_button: Button
var _settings: SettingsMenu
var _training: ArenaTrainingPanel
var _training_session: ArenaTrainingSession
var _training_config: ArenaTrainingConfig
var _column: VBoxContainer
var _settings_opener: Control
var _training_opener: Control
var _back_release_intent := BackRelease.NONE


func setup(local_input: LocalFpsInput, calibration: FpsSettingsPanel) -> void:
	_controls = local_input
	_calibration = calibration


func _ready() -> void:
	MenuFocus.install_gamepad_ui_actions()
	layer = 20
	_dimmer = ColorRect.new()
	_dimmer.color = Color(0.035, 0.045, 0.05, 0.66)
	_dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dimmer)
	_panel = PanelContainer.new()
	_panel.theme = load(MENU_THEME) as Theme
	_panel.anchor_bottom = 1.0
	_panel.offset_right = 410.0
	_panel.name = "PausePanel"
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("191e21")
	panel_style.border_color = Color("41484b")
	panel_style.border_width_right = 1
	panel_style.set_content_margin_all(30.0)
	_panel.add_theme_stylebox_override("panel", panel_style)
	add_child(_panel)
	var column := VBoxContainer.new()
	_column = column
	column.add_theme_constant_override("separation", 12)
	_panel.add_child(column)
	var brand := Label.new()
	brand.text = "O S T R A V O N    /    SESSION"
	brand.theme_type_variation = &"AccentLabel"
	column.add_child(brand)
	var gap := Control.new()
	gap.custom_minimum_size.y = 36
	column.add_child(gap)
	var title := Label.new()
	title.text = "PAUSE"
	title.theme_type_variation = &"HeadingLabel"
	title.add_theme_font_size_override("font_size", 38)
	column.add_child(title)
	var context := Label.new()
	context.text = "SESSION SUSPENDUE"
	context.theme_type_variation = &"MutedLabel"
	column.add_child(context)
	var separator := HSeparator.new()
	column.add_child(separator)
	for entry: Array in [["Reprendre", resume], ["Paramètres", _show_settings],
			["Menu principal", _to_main_menu], ["Quitter", func(): get_tree().quit()]]:
		var button := Button.new()
		button.text = entry[0]
		button.theme_type_variation = &"PrimaryButton" if entry[0] == "Reprendre" else &"GhostButton"
		button.custom_minimum_size.y = 48
		button.pressed.connect(entry[1])
		column.add_child(button)
		if entry[0] == "Reprendre":
			_resume_button = button
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(fill)
	_settings = SettingsMenu.new()
	_settings.hide()
	_settings.closed.connect(_close_settings)
	add_child(_settings)
	_panel.hide()
	_dimmer.hide()


func is_open() -> bool:
	return _panel.visible or _settings.visible or (is_instance_valid(_training) and _training.visible)


func _input(event: InputEvent) -> void:
	# Escape and the gamepad Start button are separate actions, so a controller
	# player reaches the menu without a keyboard.
	var toggled := event.is_action_pressed(&"release_mouse") \
		or event.is_action_pressed(&"pause")
	if not toggled or _settings.visible:
		return
	if is_instance_valid(_training) and _training.visible:
		_close_training()
		get_viewport().set_input_as_handled()
		return
	if _calibration != null and _calibration.is_open():
		return
	if _panel.visible:
		resume()
	elif _controls != null and _controls.is_captured():
		open()
		if event.is_action_pressed(&"ui_cancel"):
			# Escape opened the panel; its release must not toggle it back.
			_back_release_intent = BackRelease.SWALLOW
	else:
		return
	get_viewport().set_input_as_handled()


## B (or Escape) closes the modal, the training screen, then the pause panel.
## The panel resumes on the release edge: B is also the gameplay crouch button,
## so resuming on the press handed control back while the button was still held
## and the player crouched on the next physics tick. Escape is already consumed
## by _input while the panel is open, so this path mainly takes over the gamepad
## back button (and B inside the training screen).
func _unhandled_input(event: InputEvent) -> void:
	if _calibration != null and _calibration.is_open():
		return
	if event.is_action_pressed(&"ui_cancel"):
		if _settings.visible:
			return
		if is_instance_valid(_training) and _training.visible:
			_close_training()
		elif _panel.visible:
			# Arm the resume on the matching release.
			_back_release_intent = BackRelease.RESUME
		else:
			_back_release_intent = BackRelease.NONE
			return
		get_viewport().set_input_as_handled()
		return
	if not event.is_action_released(&"ui_cancel"):
		return
	var intent := _back_release_intent
	_back_release_intent = BackRelease.NONE
	if intent == BackRelease.SWALLOW:
		get_viewport().set_input_as_handled()
		return
	if intent != BackRelease.RESUME:
		return
	if not _settings.visible and _panel.visible:
		resume()
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	# Alt+Tab or a focus loss pauses, so returning never fires or moves by itself.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _controls != null and not is_open():
		open()


func open() -> void:
	_back_release_intent = BackRelease.NONE
	_resume_button.disabled = is_instance_valid(_training_session) and not _training_session.can_resume()
	_controls.set_suspended(true)
	_controls.set_capture(false)
	_dimmer.show()
	_panel.show()
	_focus_pause_button()


func resume() -> void:
	_back_release_intent = BackRelease.NONE
	if is_instance_valid(_training_session) and not _training_session.can_resume():
		open_training()
		return
	_resume_button.disabled = false
	_panel.hide()
	_dimmer.hide()
	_settings.hide()
	if is_instance_valid(_training):
		_training.hide()
	_controls.set_suspended(false)
	_controls.set_capture(true)


func _show_settings() -> void:
	_back_release_intent = BackRelease.NONE
	_settings_opener = get_viewport().gui_get_focus_owner()
	_panel.hide()
	_settings.show()


func _close_settings() -> void:
	_panel.show()
	MenuFocus.restore(_settings_opener, _column)
	_settings_opener = null
	# The modal may have been closed by the back press: swallow its release so
	# it cannot also resume the panel behind it.
	_back_release_intent = BackRelease.SWALLOW


func _to_main_menu() -> void:
	get_tree().change_scene_to_file(MAIN_MENU)


func configure_training(session: ArenaTrainingSession, config: ArenaTrainingConfig) -> void:
	_training_session = session
	_training_config = config
	_training = ArenaTrainingPanel.new()
	_training.name = "ArenaTrainingPanel"
	_training.applied.connect(_apply_training)
	_training.cancelled.connect(_close_training)
	add_child(_training)
	var button := Button.new()
	button.text = "Entraînement / résultats"
	button.theme_type_variation = &"GhostButton"
	button.custom_minimum_size.y = 48
	button.pressed.connect(open_training)
	_column.add_child(button)
	_column.move_child(button, _resume_button.get_index() + 1)


func open_training() -> void:
	if _panel.visible:
		_training_opener = get_viewport().gui_get_focus_owner()
	open()
	_panel.hide()
	var current := _training_session.config if is_instance_valid(_training_session.player_state) else _training_config
	_training.open(current, _training_session.report(), _training_session.results_snapshot())


func _apply_training(config: ArenaTrainingConfig) -> void:
	_training_config = config
	var error := config.save()
	if error != OK:
		push_warning("Arena training preferences could not be saved: %d" % error)
	_training_session.request_config(config)
	resume()


func _close_training() -> void:
	_training.hide()
	_panel.show()
	MenuFocus.restore(_training_opener, _column)
	_training_opener = null
	# Leaving training returns to the pause panel, not to the game: the release
	# of the back press that closed it must not also resume.
	_back_release_intent = BackRelease.SWALLOW


func _focus_pause_button() -> void:
	if _resume_button.disabled:
		for child: Node in _column.get_children():
			if child is Button and not child.disabled:
				child.grab_focus()
				return
	else:
		_resume_button.grab_focus()
