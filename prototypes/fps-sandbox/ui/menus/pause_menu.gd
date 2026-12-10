class_name PauseMenu
extends CanvasLayer

## Escape menu of the solo labs. Opening it suspends the local controls and
## frees the mouse; resuming recaptures it without firing, because the click
## that presses "Reprendre" is consumed by the button.

const MAIN_MENU := "res://ui/menus/main_menu.tscn"
const MENU_THEME := "res://ui/design_system/ostravon_theme.tres"

var _controls: LocalFpsInput
var _calibration: FpsSettingsPanel
var _panel: PanelContainer
var _dimmer: ColorRect
var _resume_button: Button
var _settings: SettingsMenu


func setup(local_input: LocalFpsInput, calibration: FpsSettingsPanel) -> void:
	_controls = local_input
	_calibration = calibration


func _ready() -> void:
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
	_settings.closed.connect(func():
		_panel.show()
		_resume_button.grab_focus())
	add_child(_settings)
	_panel.hide()
	_dimmer.hide()


func is_open() -> bool:
	return _panel.visible or _settings.visible


func _input(event: InputEvent) -> void:
	# Escape and the gamepad Start button are separate actions, so a controller
	# player reaches the menu without a keyboard.
	var toggled := event.is_action_pressed(&"release_mouse") \
		or event.is_action_pressed(&"pause")
	if not toggled or _settings.visible:
		return
	if _calibration != null and _calibration.is_open():
		return
	if _panel.visible:
		resume()
	elif _controls != null and _controls.is_captured():
		open()
	else:
		return
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	# Alt+Tab or a focus loss pauses, so returning never fires or moves by itself.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _controls != null and not is_open():
		open()


func open() -> void:
	_controls.set_suspended(true)
	_controls.set_capture(false)
	_dimmer.show()
	_panel.show()
	_resume_button.grab_focus()


func resume() -> void:
	_panel.hide()
	_dimmer.hide()
	_settings.hide()
	_controls.set_suspended(false)
	_controls.set_capture(true)


func _show_settings() -> void:
	_panel.hide()
	_settings.show()


func _to_main_menu() -> void:
	get_tree().change_scene_to_file(MAIN_MENU)
