extends Control

## Entry point of the exported sandbox: every lab, the multiplayer session and
## the settings are reachable without the Godot editor.

const MOVEMENT_LAB := "res://labs/movement_lab/movement_lab.tscn"
const ARENA_LAB := "res://labs/arena_lab/arena_lab.tscn"
const MULTIPLAYER_LAB := "res://network/multiplayer_lab.tscn"
const ACOUSTIC_LAB := "res://labs/acoustic_lab/acoustic_lab.tscn"

var _buttons: VBoxContainer
var _settings: SettingsMenu
var _status: Label


func _ready() -> void:
	if _wants_multiplayer(OS.get_cmdline_user_args()):
		# Release builds refuse a scene path argument: forward the session flags.
		_open.call_deferred(MULTIPLAYER_LAB)
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.045, 0.06, 0.075)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var column := VBoxContainer.new()
	# A centred preset pins the node to the top-left corner unless it grows both
	# ways, which is what keeps the whole menu block centred at any window size.
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	column.custom_minimum_size.x = 320
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	var title := Label.new()
	title.text = "O S T R A V O N"
	title.add_theme_font_size_override("font_size", 44)
	column.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "FPS Sandbox · %s" % version_label()
	subtitle.modulate = Color(0.55, 0.82, 0.95)
	column.add_child(subtitle)
	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 8)
	_buttons.custom_minimum_size.x = 320
	column.add_child(_buttons)
	_button("Movement Lab et Gunplay Lab", func(): _open(MOVEMENT_LAB))
	_button("Arena Lab (solo)", func(): _open(ARENA_LAB))
	_button("Laboratoire acoustique", func(): _open(ACOUSTIC_LAB))
	_button("Multijoueur", func(): _open(MULTIPLAYER_LAB))
	_button("Paramètres", _show_settings)
	_button("Quitter", func(): get_tree().quit())
	_status = Label.new()
	_status.modulate = Color(1, 0.6, 0.5)
	column.add_child(_status)
	var help := Label.new()
	var prompt := BindingPrompt.new()
	prompt.template = "{pause} : pause · {toggle_settings} : calibration · {toggle_character_view} : caméra · {toggle_fullscreen} : plein écran"
	help.add_child(prompt)
	help.modulate = Color(1, 1, 1, 0.55)
	column.add_child(help)
	_settings = SettingsMenu.new()
	_settings.hide()
	_settings.closed.connect(func(): _buttons.get_child(0).grab_focus())
	add_child(_settings)
	_buttons.get_child(0).grab_focus()


static func _wants_multiplayer(arguments: PackedStringArray) -> bool:
	for argument in arguments:
		if argument == "--server" or argument.begins_with("--join=") \
				or ServerLaunchConfig.is_probe_argument(argument):
			return true
	return false


static func version_label() -> String:
	return "v%s" % ProjectSettings.get_setting("application/config/version", "?")


func _button(title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 40
	button.pressed.connect(action)
	_buttons.add_child(button)


func _show_settings() -> void:
	_settings.show()


func _open(scene: String) -> void:
	var result := get_tree().change_scene_to_file(scene)
	if result != OK:
		push_error("Cannot open %s (%s)." % [scene, error_string(result)])
		if _status != null:
			_status.text = "Impossible d'ouvrir la scène (%s)." % error_string(result)
