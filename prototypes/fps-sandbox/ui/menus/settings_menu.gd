class_name SettingsMenu
extends PanelContainer

## Player settings screen, shared by the main menu, the pause menu and the
## multiplayer lab. It only edits values through their owners: display, audio
## and controls through PlayerPreferences, sensitivity and field of view through
## the movement settings of the F1 panel, so each value keeps a single source.

signal closed

const SURFACE := Color("111417")
const WELL := Color("191e21")
const BORDER := Color("41484b")
const RAIL_WIDTH := 232.0
const RAIL_NARROW_WIDTH := 184.0
const COMPACT_THRESHOLD := 1000.0
const SMALL_ROW_WIDTH := 125.0
const SMALL_READOUT_WIDTH := 92.0
const MENU_THEME := "res://ui/design_system/ostravon_theme.tres"
const HEADER_SCENE := "res://ui/design_system/menu_header.tscn"
const INDUSTRIAL_SCENE := "res://ui/design_system/assets/industrial_scene.svg"
const CONTEXT_MIN_VIEWPORT_WIDTH := 1220.0
const CONTEXT_WIDTH := 250.0
const CONTENT_MAX_WIDTH := 720.0
const CONTENT_WITH_CARD_GAP := 20.0
const BODY_HORIZONTAL_MARGIN := 26.0
const BODY_COLUMN_GAP := 28.0
const DISPLAY_TAB := "Affichage"
const GAMEPAD_TAB := "Manette"
const LABEL_COLUMN_WIDTH := 220
const READOUT_MINIMUM_WIDTH := 150

const DISPLAY_CONFIRM_SECONDS: float = 12.0
const WINDOW_MODE_LABELS := {&"windowed": "Fenêtré", &"borderless": "Plein écran fenêtré",
	&"fullscreen": "Plein écran exclusif"}
const VSYNC_LABELS := {&"on": "Activée", &"adaptive": "Adaptative", &"off": "Désactivée"}
const BUS_LABELS := {&"Master": "Volume général", &"Effects": "Effets"}

var _preferences: PlayerPreferences
## True while a slider applies its value, so the write is debounced.
var _slider_editing := false
var _tabs: TabContainer
var _navigation: VBoxContainer
var _rail: VBoxContainer
var _navigation_buttons: Array[Button] = []
var _row_labels: Array[Label] = []
var _readouts: Array[Label] = []
var _main_column: VBoxContainer
var _context_panel: VBoxContainer
var _context_title: Label
var _context_description: Label
var _binding_buttons: Dictionary[InputBindings.Device, Dictionary] = {}
var _binding_status: Dictionary[InputBindings.Device, Label] = {}
var _waiting_device: InputBindings.Device
var _invert_mouse: CheckButton
var _waiting_action: StringName = &""
var _confirm_bar: HBoxContainer
var _confirm_label: Label
var _confirm_timer: Timer


func _ready() -> void:
	_preferences = get_node_or_null("/root/Preferences") as PlayerPreferences
	theme = load(MENU_THEME) as Theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	custom_minimum_size = Vector2.ZERO
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _surface(SURFACE, 0))
	var body_margin := MarginContainer.new()
	body_margin.name = "SettingsShell"
	_set_margins(body_margin, 26, 22, 26, 26)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body_margin)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 28)
	body_margin.add_child(body)
	_rail = VBoxContainer.new()
	_rail.name = "NavigationRail"
	_rail.custom_minimum_size.x = RAIL_WIDTH
	_rail.add_theme_constant_override("separation", 10)
	body.add_child(_rail)
	_build_rail_header()
	var rail_label := Label.new()
	rail_label.text = "PARAMÈTRES"
	rail_label.theme_type_variation = &"MutedLabel"
	_rail.add_child(rail_label)
	_navigation = VBoxContainer.new()
	_navigation.add_theme_constant_override("separation", 6)
	_rail.add_child(_navigation)
	var rail_spacer := Control.new()
	rail_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rail.add_child(rail_spacer)
	var back_button := Button.new()
	back_button.text = "←  Retour"
	back_button.theme_type_variation = &"GhostButton"
	back_button.custom_minimum_size.y = 46
	back_button.pressed.connect(close)
	_rail.add_child(back_button)
	var content_row := HBoxContainer.new()
	content_row.name = "SettingsContent"
	content_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_row.add_theme_constant_override("separation", CONTENT_WITH_CARD_GAP)
	body.add_child(content_row)
	_main_column = VBoxContainer.new()
	_main_column.name = "SettingsControls"
	_main_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main_column.add_theme_constant_override("separation", 16)
	content_row.add_child(_main_column)
	_tabs = TabContainer.new()
	_tabs.name = "SettingsPages"
	_tabs.tabs_visible = false
	_tabs.add_theme_stylebox_override("panel", _surface(WELL, 16))
	_tabs.tab_changed.connect(_on_tab_changed)
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_column.add_child(_tabs)
	_build_display_tab()
	_build_gameplay_tab()
	_build_audio_tab()
	_build_gamepad_tab()
	_build_controls_tab()
	var crosshair_tab := CrosshairSettingsTab.new()
	crosshair_tab.name = "Réticules et viseurs"
	crosshair_tab.preferences = _preferences
	_tabs.add_child(crosshair_tab)
	var hud_tab := preload("res://ui/menus/hud_settings_tab.gd").new()
	hud_tab.name = "ATH"
	hud_tab.preferences = _preferences
	_tabs.add_child(hud_tab)
	_build_confirm_bar(_main_column)
	_build_context_card(content_row)
	_build_navigation()
	visibility_changed.connect(func():
		if is_visible_in_tree():
			_navigation_buttons[_tabs.current_tab].grab_focus()
		else:
			_cancel_capture())
	_update_responsive_layout()


func _build_rail_header() -> void:
	# Keep the visual identity within the navigation column, leaving the
	# complete height of the right-hand content available to settings.
	var header := (load(HEADER_SCENE) as PackedScene).instantiate() as Control
	header.name = "SettingsMenuHeader"
	header.set("brand_text", "OSTRAVON")
	header.set("context_text", "")
	var mark := header.get_node("Mark") as TextureRect
	mark.offset_left = 4.0
	mark.offset_right = 32.0
	var brand := header.get_node("Brand") as Label
	brand.anchor_right = 1.0
	brand.offset_left = 40.0
	brand.offset_right = -4.0
	brand.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_rail.add_child(header)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _rail != null:
		_update_responsive_layout()
	# The parent may free this node while a display change is being confirmed.
	if what == NOTIFICATION_PREDELETE and _confirm_timer != null \
			and _confirm_timer.timeout.is_connected(_revert_display):
		_confirm_timer.timeout.disconnect(_revert_display)


func _update_responsive_layout() -> void:
	var viewport_width := get_viewport().get_visible_rect().size.x
	var compact_height := get_viewport().get_visible_rect().size.y < 620.0
	for button in _navigation_buttons:
		button.custom_minimum_size.y = 36.0 if compact_height else 45.0
	_navigation.add_theme_constant_override("separation", 4 if compact_height else 6)
	_rail.custom_minimum_size.x = RAIL_NARROW_WIDTH if viewport_width < COMPACT_THRESHOLD else RAIL_WIDTH
	if _context_panel == null:
		return
	var selected: int = _tabs.current_tab if _tabs != null else 0
	var has_context := viewport_width >= CONTEXT_MIN_VIEWPORT_WIDTH and selected < 3
	_context_panel.visible = has_context
	var available := viewport_width - BODY_HORIZONTAL_MARGIN * 2.0 - _rail.custom_minimum_size.x - BODY_COLUMN_GAP
	if has_context:
		available -= CONTEXT_WIDTH + CONTENT_WITH_CARD_GAP
	_main_column.custom_minimum_size.x = minf(CONTENT_MAX_WIDTH, maxf(0.0, available))
	_main_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL if selected >= 3 else Control.SIZE_SHRINK_BEGIN
	var column_width: float = SMALL_ROW_WIDTH if viewport_width < COMPACT_THRESHOLD else LABEL_COLUMN_WIDTH
	var readout_width: float = SMALL_READOUT_WIDTH if viewport_width < COMPACT_THRESHOLD else READOUT_MINIMUM_WIDTH
	for label in _row_labels:
		if is_instance_valid(label):
			label.custom_minimum_size.x = column_width
	for readout in _readouts:
		if is_instance_valid(readout):
			readout.custom_minimum_size.x = readout_width


func _build_navigation() -> void:
	for index in _tabs.get_tab_count():
		var button := Button.new()
		button.name = "Navigation%02d" % index
		button.text = _tabs.get_tab_title(index)
		button.theme_type_variation = &"NavigationButton"
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.custom_minimum_size.y = 45
		button.pressed.connect(_select_tab.bind(index))
		_navigation.add_child(button)
		_navigation_buttons.append(button)
	_on_tab_changed(_tabs.current_tab)


func _select_tab(index: int) -> void:
	_tabs.current_tab = index
	_on_tab_changed(index)


func _on_tab_changed(index: int) -> void:
	_cancel_capture()
	if index < 0 or index >= _tabs.get_tab_count():
		return
	_update_context_copy(index)
	_update_responsive_layout()
	for button_index in _navigation_buttons.size():
		_navigation_buttons[button_index].set_pressed_no_signal(button_index == index)
	if index < _navigation_buttons.size() and is_visible_in_tree():
		_navigation_buttons[index].grab_focus()


func _build_context_card(parent: HBoxContainer) -> void:
	_context_panel = VBoxContainer.new()
	_context_panel.name = "ContextColumn"
	_context_panel.custom_minimum_size.x = CONTEXT_WIDTH
	_context_panel.add_theme_constant_override("separation", 0)
	parent.add_child(_context_panel)
	var card := PanelContainer.new()
	card.name = "ContextCard"
	card.add_theme_stylebox_override("panel", _surface(WELL, 18))
	_context_panel.add_child(card)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 14)
	card.add_child(details)
	_context_title = Label.new()
	_context_title.theme_type_variation = &"AccentLabel"
	details.add_child(_context_title)
	var illustration := TextureRect.new()
	illustration.name = "ContextIllustration"
	illustration.texture = load(INDUSTRIAL_SCENE) as Texture2D
	illustration.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	illustration.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	illustration.custom_minimum_size.y = 136.0
	illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details.add_child(illustration)
	var illustration_label := Label.new()
	illustration_label.text = "ILLUSTRATION  /  ENVIRONNEMENT OSTRAVON"
	illustration_label.theme_type_variation = &"MutedLabel"
	illustration_label.add_theme_font_size_override("font_size", 9)
	details.add_child(illustration_label)
	details.add_child(HSeparator.new())
	_context_description = Label.new()
	_context_description.theme_type_variation = &"MutedLabel"
	_context_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_context_description)
	_update_context_copy(_tabs.current_tab)


func _update_context_copy(index: int) -> void:
	if _context_title == null:
		return
	match index:
		0:
			_context_title.text = "01  /  AFFICHAGE"
			_context_description.text = "Les changements de mode et de résolution se prévisualisent pendant 12 secondes. Confirmez-les pour les enregistrer."
		1:
			_context_title.text = "02  /  JOUABILITÉ"
			_context_description.text = "La sensibilité, le champ de vision et les réglages de caméra sont appliqués directement à votre personnage."
		2:
			_context_title.text = "03  /  AUDIO"
			_context_description.text = "Réglez le volume général et les effets séparément. Ces commandes agissent sur les bus audio réellement utilisés."


static func _set_margins(container: MarginContainer, left: int, top: int, right: int, bottom: int) -> void:
	container.add_theme_constant_override("margin_left", left)
	container.add_theme_constant_override("margin_top", top)
	container.add_theme_constant_override("margin_right", right)
	container.add_theme_constant_override("margin_bottom", bottom)


func close() -> void:
	_cancel_capture()
	hide()
	closed.emit()


func is_capturing() -> bool:
	return _waiting_action != &""


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if is_capturing():
		_capture_binding(event)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"release_mouse") or event.is_action_pressed(&"pause"):
		close()
		get_viewport().set_input_as_handled()


# --- Display -----------------------------------------------------------------

func _build_display_tab() -> void:
	var rows := _tab(DISPLAY_TAB)
	_heading(rows, "Écran et rendu")
	var modes := _choice(rows, "Mode d'affichage", PlayerPreferences.WINDOW_MODES.map(
		func(mode: StringName) -> String: return WINDOW_MODE_LABELS[mode]),
		PlayerPreferences.WINDOW_MODES.find(_pref(&"display", &"window_mode")))
	modes.item_selected.connect(func(index: int):
		_set_display_with_confirmation(&"window_mode", PlayerPreferences.WINDOW_MODES[index]))
	var sizes: Array[Vector2i] = _preferences.available_resolutions() if _preferences else PlayerPreferences.RESOLUTIONS
	var current_size: Vector2i = _pref(&"display", &"resolution")
	var resolution := _choice(rows, "Résolution (fenêtré)", sizes.map(
		func(size: Vector2i) -> String: return "%d × %d" % [size.x, size.y]), maxi(0, sizes.find(current_size)))
	resolution.item_selected.connect(func(index: int):
		_set_display_with_confirmation(&"resolution", sizes[index]))
	var vsync := _choice(rows, "Synchronisation verticale", PlayerPreferences.VSYNC_MODES.map(
		func(mode: StringName) -> String: return VSYNC_LABELS[mode]),
		PlayerPreferences.VSYNC_MODES.find(_pref(&"display", &"vsync")))
	vsync.item_selected.connect(func(index: int): _store_pref(&"display", &"vsync", PlayerPreferences.VSYNC_MODES[index]))
	var limits := _choice(rows, "Images par seconde max.", PlayerPreferences.FRAME_LIMITS.map(
		func(limit: int) -> String: return "Illimité" if limit == 0 else str(limit)),
		PlayerPreferences.FRAME_LIMITS.find(_pref(&"display", &"max_fps")))
	limits.item_selected.connect(func(index: int): _store_pref(&"display", &"max_fps", PlayerPreferences.FRAME_LIMITS[index]))
	_slider(rows, "Échelle de rendu 3D", 0.5, 1.0, 0.05, _pref(&"display", &"render_scale"),
		func(value: float) -> String: return "%d %%" % roundi(value * 100.0),
		func(value: float): _store_pref(&"display", &"render_scale", value))
	var msaa := _choice(rows, "Anticrénelage (MSAA)", PlayerPreferences.MSAA_LEVELS.map(
		func(level: int) -> String: return "Désactivé" if level == 0 else "%d×" % level),
		PlayerPreferences.MSAA_LEVELS.find(_pref(&"display", &"msaa")))
	msaa.item_selected.connect(func(index: int): _store_pref(&"display", &"msaa", PlayerPreferences.MSAA_LEVELS[index]))
	_note(rows, "Le raccourci plein écran se règle dans les onglets de commandes.")


func _build_confirm_bar(layout: VBoxContainer) -> void:
	_confirm_bar = HBoxContainer.new()
	_confirm_label = Label.new()
	_confirm_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_bar.add_child(_confirm_label)
	var keep := Button.new()
	keep.text = "Conserver"
	keep.pressed.connect(_keep_display)
	_confirm_bar.add_child(keep)
	var revert := Button.new()
	revert.text = "Annuler"
	revert.pressed.connect(_revert_display)
	_confirm_bar.add_child(revert)
	_confirm_bar.hide()
	layout.add_child(_confirm_bar)
	_confirm_timer = Timer.new()
	_confirm_timer.one_shot = true
	_confirm_timer.timeout.connect(_revert_display)
	add_child(_confirm_timer)


## A display change that leaves the player without a usable screen reverts by
## itself unless it is confirmed within a few seconds.
func _set_display_with_confirmation(key: StringName, value: Variant) -> void:
	if _preferences:
		_preferences.preview_display(key, value)
	_confirm_timer.start(DISPLAY_CONFIRM_SECONDS)
	_confirm_bar.show()


func _keep_display() -> void:
	_confirm_timer.stop()
	if _preferences:
		_preferences.confirm_display()
	_confirm_bar.hide()


func _revert_display() -> void:
	_confirm_timer.stop()
	if _preferences:
		_preferences.revert_display()
	_confirm_bar.hide()
	_build_display_tab()


func _process(_delta: float) -> void:
	if _confirm_bar != null and _confirm_bar.visible:
		_confirm_label.text = "Conserver ce mode d'affichage ? Retour automatique dans %d s." % ceili(_confirm_timer.time_left)


# --- Gameplay ----------------------------------------------------------------

func _build_gameplay_tab() -> void:
	var rows := _tab("Jouabilité")
	_heading(rows, "Caméra et souris")
	_slider(rows, "Sensibilité de la souris", 0.02, 0.5, 0.005, _pref(&"view", &"mouse_sensitivity"),
		func(value: float) -> String: return "%.3f °/px" % value,
		func(value: float): _store_pref(&"view", &"mouse_sensitivity", value))
	_slider(rows, "Sensibilité en visée (ADS)", 0.1, 2.0, 0.05, _pref(&"view", &"ads_sensitivity"),
		func(value: float) -> String: return "× %.2f" % value,
		func(value: float): _store_pref(&"view", &"ads_sensitivity", value))
	_slider(rows, "Champ de vision vertical", 55.0, 100.0, 1.0, _pref(&"view", &"base_fov"),
		func(value: float) -> String: return "%d° (≈ %d° horizontal en 16:9)" % [roundi(value), roundi(_horizontal_fov(value))],
		func(value: float): _store_pref(&"view", &"base_fov", value))
	var views := _choice(rows, "Caméra au lancement", ["Première personne", "Troisième personne"],
		PlayerPreferences.CAMERA_VIEWS.find(_pref(&"view", &"camera_view")))
	views.item_selected.connect(func(index: int):
		_store_pref(&"view", &"camera_view", PlayerPreferences.CAMERA_VIEWS[index]))
	var invert := CheckButton.new()
	invert.text = "Inverser l'axe vertical"
	invert.button_pressed = _pref(&"controls", &"invert_y")
	invert.toggled.connect(func(enabled: bool): _store_pref(&"controls", &"invert_y", enabled))
	rows.add_child(invert)
	_invert_mouse = invert
	var blocked := CheckButton.new()
	blocked.text = "Indicateur de tir bloqué"
	blocked.button_pressed = bool(_pref(&"view", &"cover_indicator"))
	blocked.toggled.connect(func(enabled: bool): _store_pref(&"view", &"cover_indicator", enabled))
	rows.add_child(blocked)
	_note(rows, "Le repère de couverture reste fixe au centre et ne s'allume que si un obstacle bloque réellement le tir.")
	_note(rows, InputBindings.format_prompt("La sensibilité en visée multiplie celle calibrée pour chaque arme ({toggle_settings})."))


	_heading(rows, "Roulade et inclinaison")
	var immersive := CheckButton.new()
	immersive.text = "Rotation immersive en roulade"
	immersive.button_pressed = bool(_pref(&"view", &"immersive_roll"))
	immersive.toggled.connect(func(enabled: bool): _store_pref(&"view", &"immersive_roll", enabled))
	rows.add_child(immersive)
	_note(rows, "Désactivée : horizon stable, suivi vertical de la tête conservé.")
	var mode := _choice(rows, "Commande d’inclinaison", ["Manuelle", "Épaule active", "Appui long épaule"], PlayerPreferences.LEAN_MODES.find(_pref(&"view", &"lean_mode")))
	var activation := _choice(rows, "Activation", ["Maintenir", "Basculer"], PlayerPreferences.LEAN_ACTIVATIONS.find(_pref(&"view", &"lean_activation")))
	activation.item_selected.connect(func(index: int): _store_pref(&"view", &"lean_activation", PlayerPreferences.LEAN_ACTIVATIONS[index]))
	var duration := _slider(rows, "Durée de l’appui long", 0.15, 0.60, 0.01, _pref(&"view", &"lean_long_press"),
		func(value: float) -> String: return "%d ms" % roundi(value * 1000.0),
		func(value: float): _store_pref(&"view", &"lean_long_press", value))
	var duration_row := duration.get_parent() as Control
	duration_row.visible = mode.selected == 2
	mode.item_selected.connect(func(index: int):
		_store_pref(&"view", &"lean_mode", PlayerPreferences.LEAN_MODES[index])
		duration_row.visible = index == 2)
	var automatic := CheckButton.new()
	automatic.text = "Inclinaison automatique près des obstacles"
	automatic.button_pressed = bool(_pref(&"view", &"lean_auto_enabled"))
	rows.add_child(automatic)
	var auto_rows := VBoxContainer.new()
	rows.add_child(auto_rows)
	auto_rows.visible = automatic.button_pressed
	automatic.toggled.connect(func(enabled: bool):
		_store_pref(&"view", &"lean_auto_enabled", enabled)
		auto_rows.visible = enabled)
	var condition := _choice(auto_rows, "Déclenchement", ["En visée", "Arme équipée", "Toujours"], PlayerPreferences.LEAN_AUTO_CONDITIONS.find(_pref(&"view", &"lean_auto_condition")))
	condition.item_selected.connect(func(index: int): _store_pref(&"view", &"lean_auto_condition", PlayerPreferences.LEAN_AUTO_CONDITIONS[index]))
	var direction := _choice(auto_rows, "Direction", ["Épaule active", "Déplacement", "Bord libre"], PlayerPreferences.LEAN_AUTO_DIRECTIONS.find(_pref(&"view", &"lean_auto_direction")))
	direction.item_selected.connect(func(index: int): _store_pref(&"view", &"lean_auto_direction", PlayerPreferences.LEAN_AUTO_DIRECTIONS[index]))
	_slider(auto_rows, "Distance de détection", 0.25, 1.20, 0.05, _pref(&"view", &"lean_auto_distance"),
		func(value: float) -> String: return "%.2f m" % value,
		func(value: float): _store_pref(&"view", &"lean_auto_distance", value))
	_slider(auto_rows, "Délai automatique", 0.0, 0.50, 0.01, _pref(&"view", &"lean_auto_delay"),
		func(value: float) -> String: return "%d ms" % roundi(value * 1000.0),
		func(value: float): _store_pref(&"view", &"lean_auto_delay", value))


static func _horizontal_fov(vertical_degrees: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(vertical_degrees) * 0.5) * 16.0 / 9.0))


# --- Audio -------------------------------------------------------------------

func _build_audio_tab() -> void:
	var rows := _tab("Audio")
	_heading(rows, "Mixage des volumes")
	for bus in PlayerPreferences.AUDIO_BUSES:
		_slider(rows, BUS_LABELS[bus], 0.0, 1.0, 0.05, _pref(&"audio", bus),
			func(value: float) -> String: return "%d %%" % roundi(value * 100.0),
			func(value: float): _store_pref(&"audio", bus, value))


# --- Gamepad ---------------------------------------------------------------

func _build_gamepad_tab() -> void:
	var rows := _tab(GAMEPAD_TAB)
	var device := InputBindings.Device.GAMEPAD
	_reset_button(rows, "Rétablir les réglages et commandes manette", device)
	_heading(rows, "Réglages de visée")
	_slider(rows, "Zone morte du stick", 0.0, 0.6, 0.02, _gamepad_value(&"deadzone_inner"),
		func(value: float) -> String: return "%d %%" % roundi(value * 100.0),
		func(value: float): _store_gamepad(&"deadzone_inner", value))
	_slider(rows, "Zone morte externe", 0.4, 1.0, 0.02, _gamepad_value(&"deadzone_outer"),
		func(value: float) -> String: return "%d %%" % roundi(value * 100.0),
		func(value: float): _store_gamepad(&"deadzone_outer", value))
	_slider(rows, "Courbe de réponse", 1.0, 3.0, 0.05, _gamepad_value(&"curve"),
		func(value: float) -> String: return "%.2f" % value,
		func(value: float): _store_gamepad(&"curve", value))
	for stage in GamepadSettings.AIM_STAGES:
		_slider(rows, "Vitesse de visée · %s" % _STAGE_LABELS[stage], 20.0, 500.0, 5.0,
			_gamepad_value(StringName("look_speed_%s" % stage)),
			func(value: float) -> String: return "%d °/s" % roundi(value),
			func(value: float): _store_gamepad(StringName("look_speed_%s" % stage), value))
	for axis in [&"invert_x", &"invert_y"]:
		var toggle := CheckButton.new()
		toggle.text = "Inverser l'axe horizontal" if axis == &"invert_x" else "Inverser l'axe vertical"
		toggle.button_pressed = bool(_gamepad_value(axis))
		toggle.toggled.connect(func(enabled: bool): _store_gamepad(axis, enabled))
		rows.add_child(toggle)
	_build_bindings(rows, device)


const _STAGE_LABELS: Dictionary[StringName, String] = {
	&"hip": "hanche", &"ads": "visée"}


func _gamepad_value(key: StringName) -> Variant:
	return _preferences.gamepad.get_value(key) if _preferences else GamepadSettings.DEFAULTS[key]


func _store_gamepad(key: StringName, value: Variant) -> void:
	if _preferences:
		_preferences.set_gamepad_value(key, value, _slider_editing)


# --- Controls ----------------------------------------------------------------

func _build_controls_tab() -> void:
	var rows := _tab("Clavier / souris")
	var device := InputBindings.Device.KEYBOARD_MOUSE
	_reset_button(rows, "Rétablir les commandes clavier / souris", device)
	_note(rows, "Les touches suivent leur position physique : ZQSD en AZERTY, WASD en QWERTY.")
	_build_bindings(rows, device)


func _reset_button(rows: VBoxContainer, title: String, device: InputBindings.Device) -> void:
	var reset := Button.new()
	reset.text = title
	reset.disabled = _preferences == null
	reset.pressed.connect(func(): _reset_device(device))
	rows.add_child(reset)


func _reset_device(device: InputBindings.Device) -> void:
	_cancel_capture()
	if device == InputBindings.Device.GAMEPAD:
		_preferences.reset_gamepad()
		_build_gamepad_tab()
	else:
		_preferences.reset_controls()
		_invert_mouse.set_pressed_no_signal(_pref(&"controls", &"invert_y"))
		_refresh_bindings(device)
	_binding_status[device].text = "Valeurs par défaut rétablies."


func _build_bindings(rows: VBoxContainer, device: InputBindings.Device) -> void:
	_binding_buttons[device] = {}
	var status := Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.theme_type_variation = &"AccentLabel"
	_binding_status[device] = status
	rows.add_child(status)
	var group := ""
	for entry in InputBindings.REMAPPABLE:
		if not InputBindings.supports(entry, device):
			continue
		if entry.group != group:
			group = entry.group
			_heading(rows, "Commandes · %s" % group)
		var button := Button.new()
		button.custom_minimum_size.y = 36
		button.theme_type_variation = &"CompactButton"
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_begin_capture.bind(entry.action, device))
		_row(rows, entry.label).add_child(button)
		_binding_buttons[device][entry.action] = button
	_refresh_bindings(device)


func _refresh_bindings(device: InputBindings.Device) -> void:
	for action: StringName in _binding_buttons[device]:
		var events := InputBindings.action_events(action, device)
		var labels := PackedStringArray()
		for event in events:
			labels.append(InputBindings.describe(event))
		var button: Button = _binding_buttons[device][action]
		button.text = labels[0] if not labels.is_empty() else "Non assignée"
		button.tooltip_text = " · ".join(labels)


func _begin_capture(action: StringName, device: InputBindings.Device) -> void:
	_cancel_capture()
	_waiting_device = device
	_waiting_action = action
	var button: Button = _binding_buttons[device][action]
	button.text = "Bouton ou axe…" if device == InputBindings.Device.GAMEPAD else "Touche ou clic…"
	_binding_status[device].text = "Échap ou Retour manette (Select) annule."


func _capture_binding(event: InputEvent) -> void:
	if (event is InputEventKey and event.pressed and InputBindings.same_input(event, _escape())) \
			or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK):
		_cancel_capture()
		return
	if InputBindings.device_of(event) != _waiting_device or not InputBindings.is_bindable(event):
		return
	var action := _waiting_action
	_waiting_action = &""
	var displaced := _preferences.rebind(action, event) if _preferences else InputBindings.rebind(action, event)
	_binding_status[_waiting_device].text = "Commande enregistrée." if displaced == &"" \
		else "Conflit résolu avec « %s »." % _label_for(displaced)
	_refresh_bindings(_waiting_device)


func _cancel_capture() -> void:
	if not is_capturing():
		return
	_waiting_action = &""
	_binding_status[_waiting_device].text = ""
	_refresh_bindings(_waiting_device)


static func _escape() -> InputEventKey:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ESCAPE
	return key


static func _label_for(action: StringName) -> String:
	for entry in InputBindings.REMAPPABLE:
		if entry.action == action:
			return entry.label
	return String(action)


# --- Building blocks ---------------------------------------------------------

func _pref(section: StringName, key: StringName) -> Variant:
	return _preferences.get_value(section, key) if _preferences else PlayerPreferences.DEFAULTS[section][key]


func _store_pref(section: StringName, key: StringName, value: Variant) -> void:
	if _preferences:
		_preferences.set_value(section, key, value, _slider_editing)


func _tab(title: String) -> VBoxContainer:
	var page := _tabs.get_node_or_null(NodePath(title.replace("/", "·"))) as VBoxContainer
	if page == null:
		page = VBoxContainer.new()
		page.name = title.replace("/", "·")
		_tabs.add_child(page)
		_tabs.set_tab_title(_tabs.get_tab_idx_from_control(page), title)
	else:
		for index in range(_row_labels.size() - 1, -1, -1):
			if not is_instance_valid(_row_labels[index]) or page.is_ancestor_of(_row_labels[index]):
				_row_labels.remove_at(index)
		for index in range(_readouts.size() - 1, -1, -1):
			if not is_instance_valid(_readouts[index]) or page.is_ancestor_of(_readouts[index]):
				_readouts.remove_at(index)
		for child in page.get_children():
			page.remove_child(child)
			child.queue_free()
	return _fill(page)

## Adds a scroll area to a tab page and returns its row column. The page must
## stay a plain VBoxContainer: the content scrolls inside it, never inside the
## tab page itself, which would collapse to zero height.
static func _fill(page: VBoxContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	page.add_child(scroll)
	scroll.add_child(rows)
	return rows


static func _surface(color: Color, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, padding)
	return style


static func _heading(rows: VBoxContainer, title: String) -> void:
	var heading := Label.new()
	heading.text = title
	heading.custom_minimum_size.y = 30
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.theme_type_variation = &"AccentLabel"
	rows.add_child(heading)
	rows.add_child(HSeparator.new())


func _row(rows: VBoxContainer, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = SMALL_ROW_WIDTH if size.x < COMPACT_THRESHOLD else LABEL_COLUMN_WIDTH
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_row_labels.append(label)
	row.add_child(label)
	rows.add_child(row)
	return row


func _choice(rows: VBoxContainer, title: String, labels: Array, selected: int) -> OptionButton:
	var option := OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.fit_to_longest_item = false
	for text: String in labels:
		option.add_item(text)
	option.select(maxi(0, selected))
	_row(rows, title).add_child(option)
	return option


func _slider(rows: VBoxContainer, title: String, minimum: float, maximum: float, step: float,
		value: float, format: Callable, apply: Callable) -> HSlider:
	var row := _row(rows, title)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var readout := Label.new()
	readout.custom_minimum_size.x = SMALL_READOUT_WIDTH if size.x < COMPACT_THRESHOLD else READOUT_MINIMUM_WIDTH
	_readouts.append(readout)
	readout.text = format.call(value)
	slider.value_changed.connect(func(changed: float):
		readout.text = format.call(changed)
		_slider_editing = true
		apply.call(changed)
		_slider_editing = false)
	row.add_child(slider)
	row.add_child(readout)
	return slider


func _note(rows: VBoxContainer, text: String) -> void:
	var note := Label.new()
	note.text = text
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.theme_type_variation = &"MutedLabel"
	rows.add_child(note)
