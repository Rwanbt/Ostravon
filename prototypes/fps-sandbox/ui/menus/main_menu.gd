extends Control

## Entry point of the exported sandbox: every lab, the multiplayer session and
## the settings are reachable without the Godot editor.

const MOVEMENT_LAB := "res://labs/movement_lab/movement_lab.tscn"
const ARENA_LAB := "res://labs/arena_lab/arena_training_lab.tscn"
const HARVEST_LAB := "res://labs/harvesting_lab/mining_lab.tscn"
const FIRST_PLAYABLE := "res://labs/world_lab_v02/world_lab_v02_first_playable.tscn"
const VALLEY_FIRST_PLAYABLE := "res://world/valley/valley_expedition.tscn"
const VALLEY_SUITE_PREFIX := "expedition_"
const MULTIPLAYER_LAB := "res://network/multiplayer_lab.tscn"
const MATERIAL_LAB := "res://labs/material_lab/material_lab.tscn"
const SHADER_WEATHER_LAB := "res://labs/shader_light_weather_lab/shader_light_weather_lab.tscn"

const CHARACTER_WORKSHOP := "res://labs/character_lab/character_workshop.tscn"
const ACOUSTIC_LAB := "res://labs/acoustic_lab/acoustic_lab.tscn"
const HEADER_SCENE := "res://ui/design_system/menu_header.tscn"
const INDUSTRIAL_SCENE := "res://ui/design_system/assets/industrial_scene.svg"
const MENU_THEME := "res://ui/design_system/ostravon_theme.tres"
const TITLE_SIZE_LARGE := 74
const TITLE_SIZE_COMPACT := 62
const COMPACT_HEIGHT := 800.0
const ACTION_MARKER := Color("a0a9ad")

var _buttons: VBoxContainer
var _settings: SettingsMenu
var _status: Label
var _menu_column: VBoxContainer
var _headline: Label
var _settings_opener: Control
var _suspended_focus: Dictionary[Control, int] = {}


func _ready() -> void:
	MenuFocus.install_gamepad_ui_actions()
	if _wants_multiplayer(OS.get_cmdline_user_args()):
		# Release builds refuse a scene path argument: forward the session flags.
		_open.call_deferred(MULTIPLAYER_LAB)
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	theme = load(MENU_THEME) as Theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color("111417")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	if ResourceLoader.exists(INDUSTRIAL_SCENE):
		var illustration := TextureRect.new()
		illustration.name = "IndustrialIllustration"
		illustration.texture = load(INDUSTRIAL_SCENE) as Texture2D
		illustration.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		illustration.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
		illustration.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(illustration)
	_menu_column = VBoxContainer.new()
	_menu_column.name = "MainActions"
	_menu_column.anchor_bottom = 1.0
	_menu_column.offset_left = 62.0
	_menu_column.offset_right = 474.0
	_menu_column.offset_top = 132.0
	_menu_column.offset_bottom = -18.0
	_menu_column.add_theme_constant_override("separation", 7)
	add_child(_menu_column)
	var eyebrow := Label.new()
	eyebrow.text = "EXPÉRIENCE  /  PROTOTYPE"
	eyebrow.theme_type_variation = &"AccentLabel"
	_menu_column.add_child(eyebrow)
	_headline = Label.new()
	_headline.name = "MainHeadline"
	_headline.text = "OSTRAVON"
	_headline.theme_type_variation = &"HeadingLabel"
	_menu_column.add_child(_headline)
	_update_title_size()
	var subtitle := Label.new()
	subtitle.text = "FPS Sandbox   ·   %s" % version_label()
	subtitle.theme_type_variation = &"MutedLabel"
	_menu_column.add_child(subtitle)
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	_menu_column.add_child(gap)
	var actions_scroll := ScrollContainer.new()
	actions_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	actions_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	actions_scroll.follow_focus = true
	_menu_column.add_child(actions_scroll)
	_buttons = VBoxContainer.new()
	_buttons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buttons.add_theme_constant_override("separation", 8)
	actions_scroll.add_child(_buttons)
	_button("Movement Lab et Gunplay Lab", func(): _open(MOVEMENT_LAB))
	_button("Arena Lab (solo)", func(): _open(ARENA_LAB))
	if not OS.has_feature("dedicated_server") and ResourceLoader.exists(FIRST_PLAYABLE):
		_button("First Playable (survie primitive)", func(): _open(first_playable_scene(OS.get_cmdline_user_args())))
	if not OS.has_feature("dedicated_server") and ResourceLoader.exists(HARVEST_LAB):
		_button("Harvest Lab (minage)", func(): _open(HARVEST_LAB))
	if not OS.has_feature("dedicated_server") and ResourceLoader.exists(CHARACTER_WORKSHOP):
		_button("Character Lab", func(): _open(CHARACTER_WORKSHOP))
	_button("Laboratoire acoustique", func(): _open(ACOUSTIC_LAB))
	if not OS.has_feature("dedicated_server") and ResourceLoader.exists(MATERIAL_LAB):
		_button("Material & Shader Lab", func(): _open(MATERIAL_LAB))
	if not OS.has_feature("dedicated_server") and ResourceLoader.exists(SHADER_WEATHER_LAB):
		_button("Shader, Light & Météo", _open_shader_weather_lab)
	_button("Multijoueur", func(): _open(MULTIPLAYER_LAB))
	_button("Paramètres", _show_settings)
	_button("Quitter", func(): get_tree().quit())
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.modulate = Color(1, 0.6, 0.5)
	_status.hide()
	_menu_column.add_child(_status)
	var help := Label.new()
	var prompt := BindingPrompt.new()
	prompt.template = "{pause} : pause · {toggle_settings} : calibration · {toggle_character_view} : caméra · {toggle_fullscreen} : plein écran"
	help.add_child(prompt)
	help.theme_type_variation = &"MutedLabel"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_menu_column.add_child(help)
	if ResourceLoader.exists(HEADER_SCENE):
		var header := (load(HEADER_SCENE) as PackedScene).instantiate() as Control
		header.name = "MainMenuHeader"
		header.set("brand_text", "OSTRAVON")
		header.set("context_text", "PROTOCOLE / ACCUEIL")
		header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		header.offset_bottom = 66.0
		add_child(header)
	_update_title_size()
	_settings = SettingsMenu.new()
	_settings.hide()
	_settings.closed.connect(_close_settings)
	add_child(_settings)
	_buttons.get_child(0).grab_focus()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _headline != null:
		_update_title_size()


func _update_title_size() -> void:
	var compact := size.y < COMPACT_HEIGHT
	_menu_column.offset_top = 82.0 if compact else 132.0
	var font_size := TITLE_SIZE_COMPACT if compact else TITLE_SIZE_LARGE
	_headline.add_theme_font_size_override("font_size", font_size)
	# An additional lab action must remain visible on small client windows.
	_menu_column.offset_top = 72.0 if compact else 132.0
	_menu_column.add_theme_constant_override("separation", 3 if compact else 7)
	if _buttons != null:
		_buttons.add_theme_constant_override("separation", 2 if compact else 8)
		for button: Button in _buttons.get_children():
			button.custom_minimum_size.y = 38 if compact else 44


## Jalon A routing: the real First Playable button opens the valley expedition
## by default in this copy. `--vs01-map`, the historical opening modes and every
## pre-valley test suite keep the reference VS01 scene; `--valley-map` forces
## the valley for tools. Sandbox and multiplayer are untouched.
static func first_playable_scene(arguments: PackedStringArray) -> String:
	if not ResourceLoader.exists(VALLEY_FIRST_PLAYABLE):
		return FIRST_PLAYABLE
	if arguments.has("--vs01-map") or arguments.has("--v05-opening") \
			or arguments.has("--legacy-opening"):
		return FIRST_PLAYABLE
	if arguments.has("--valley-map"):
		return VALLEY_FIRST_PLAYABLE
	var script_path := _running_script_path(OS.get_cmdline_args())
	if not script_path.is_empty():
		var suite_name := script_path.get_file().get_basename()
		if not suite_name.begins_with(VALLEY_SUITE_PREFIX):
			return FIRST_PLAYABLE
	return VALLEY_FIRST_PLAYABLE


static func _running_script_path(arguments: PackedStringArray) -> String:
	for index in range(arguments.size()):
		var argument := arguments[index]
		if argument == "--script" and index + 1 < arguments.size():
			return arguments[index + 1]
		if argument.begins_with("--script="):
			return argument.trim_prefix("--script=")
	return ""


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
	var order := _buttons.get_child_count() + 1
	if _buttons.get_child_count() == 0:
		button.theme_type_variation = &"PrimaryButton"
	elif title == "Quitter":
		button.theme_type_variation = &"GhostButton"
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 44
	button.pressed.connect(action)
	_buttons.add_child(button)
	var marker := Label.new()
	marker.name = "ActionMarker"
	marker.text = "%02d  ›" % order
	marker.theme_type_variation = &"MetricLabel"
	marker.add_theme_color_override("font_color", Color("252b2e") if order == 1 else ACTION_MARKER)
	marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.anchor_left = 1.0
	marker.anchor_right = 1.0
	marker.anchor_bottom = 1.0
	marker.offset_left = -116.0
	marker.offset_right = -14.0
	button.add_child(marker)


func _show_settings() -> void:
	if _settings.visible:
		return
	# The settings overlay keeps its own focus graph; the actions behind it
	# leave the focus graph so D-pad and Tab cannot reach them.
	_settings_opener = get_viewport().gui_get_focus_owner()
	_suspended_focus = MenuFocus.suspend_focus(_buttons)
	_settings.show()


func _open_shader_weather_lab() -> void:
	if not OS.has_feature("editor") or not FileAccess.file_exists("res://runtime_manifest.json"):
		_status.text = "Shader, Light & Météo : ressources du lab local requises."
		_status.show()
		return
	if RenderingServer.get_current_rendering_method() not in ["forward_plus","mobile","gl_compatibility"]:
		_status.text = "Shader, Light & Météo : moteur non pris en charge."
		_status.show()
		return
	_open(SHADER_WEATHER_LAB)

func _close_settings() -> void:
	MenuFocus.restore_focus_modes(_suspended_focus)
	_suspended_focus.clear()
	MenuFocus.restore(_settings_opener, _buttons)
	_settings_opener = null


func _open(scene: String) -> void:
	var result := get_tree().change_scene_to_file(scene)
	if result != OK:
		push_error("Cannot open %s (%s)." % [scene, error_string(result)])
		if _status != null:
			_status.text = "Impossible d'ouvrir la scène (%s)." % error_string(result)
			_status.show()
