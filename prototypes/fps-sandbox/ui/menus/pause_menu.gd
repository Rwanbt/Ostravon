class_name PauseMenu
extends CanvasLayer

## Escape menu of the solo labs. Opening it suspends the local controls and
## frees the mouse; resuming recaptures it without firing, because the click
## that presses "Reprendre" is consumed by the button.

const MAIN_MENU := "res://ui/menus/main_menu.tscn"

var _controls: LocalFpsInput
var _calibration: FpsSettingsPanel
var _panel: PanelContainer
var _settings: SettingsMenu


func setup(local_input: LocalFpsInput, calibration: FpsSettingsPanel) -> void:
	_controls = local_input
	_calibration = calibration


func _ready() -> void:
	layer = 20
	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	# Without these, the centred preset pins the panel to the top-left corner.
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size = Vector2(320, 0)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	var title := Label.new()
	title.text = "Pause"
	title.add_theme_font_size_override("font_size", 26)
	column.add_child(title)
	for entry: Array in [["Reprendre", resume], ["Paramètres", _show_settings],
			["Menu principal", _to_main_menu], ["Quitter", func(): get_tree().quit()]]:
		var button := Button.new()
		button.text = entry[0]
		button.custom_minimum_size.y = 36
		button.pressed.connect(entry[1])
		column.add_child(button)
	_settings = SettingsMenu.new()
	_settings.hide()
	_settings.closed.connect(func(): _panel.show())
	add_child(_settings)
	_panel.hide()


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
	_panel.show()
	(_panel.get_child(0).get_child(1) as Button).grab_focus()


func resume() -> void:
	_panel.hide()
	_settings.hide()
	_controls.set_suspended(false)
	_controls.set_capture(true)


func _show_settings() -> void:
	_panel.hide()
	_settings.show()


func _to_main_menu() -> void:
	get_tree().change_scene_to_file(MAIN_MENU)
