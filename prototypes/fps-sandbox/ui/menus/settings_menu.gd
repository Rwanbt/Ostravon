class_name SettingsMenu
extends PanelContainer

## Player settings screen, shared by the main menu, the pause menu and the
## multiplayer lab. It only edits values through their owners: display, audio
## and controls through PlayerPreferences, sensitivity and field of view through
## the movement settings of the F1 panel, so each value keeps a single source.

signal closed

## A centred panel grows from its middle anchor only if it is told to grow both
## ways: set_anchors_and_offsets_preset() keeps the default grow direction, which
## pins the panel to its top-left corner and drifts it off screen on resize.
const CENTRE_PRESET := Control.PRESET_CENTER
const CENTRE_GROW := Control.GROW_DIRECTION_BOTH
## Room for the widest label and tab title, so the right-hand columns stay on
## screen down to 1280 px.
const PANEL_SIZE := Vector2(800, 560)
const SURFACE := Color("151d28")
const WELL := Color("101722")
const BORDER := Color("3a4b60")
const ACCENT := Color("9edbf4")
const MUTED := Color("b0bfd1")
const DISPLAY_TAB := "Affichage"
const GAMEPAD_TAB := "Manette"
const LABEL_COLUMN_WIDTH := 220
const READOUT_MINIMUM_WIDTH := 150

const DISPLAY_CONFIRM_SECONDS: float = 12.0
const SENSITIVITY_KEY: StringName = &"mouse_sensitivity"
const FOV_KEY: StringName = &"base_fov"
const DEFAULT_SENSITIVITY: float = 0.12
const DEFAULT_FOV: float = 75.0
const WINDOW_MODE_LABELS := {&"windowed": "Fenêtré", &"borderless": "Plein écran fenêtré",
	&"fullscreen": "Plein écran exclusif"}
const VSYNC_LABELS := {&"on": "Activée", &"adaptive": "Adaptative", &"off": "Désactivée"}
const BUS_LABELS := {&"Master": "Volume général", &"Effects": "Effets", &"Interface": "Interface",
	&"Music": "Musique"}

var _preferences: PlayerPreferences
var _tabs: TabContainer
var _binding_buttons: Dictionary[InputBindings.Device, Dictionary] = {}
var _binding_status: Dictionary[InputBindings.Device, Label] = {}
var _waiting_device: InputBindings.Device
var _invert_mouse: CheckButton
var _waiting_action: StringName = &""
var _confirm_bar: HBoxContainer
var _confirm_label: Label
var _confirm_timer: Timer
var _confirm_restore := {}


func _ready() -> void:
	_preferences = get_node_or_null("/root/Preferences") as PlayerPreferences
	set_anchors_and_offsets_preset(CENTRE_PRESET)
	grow_horizontal = CENTRE_GROW
	grow_vertical = CENTRE_GROW
	custom_minimum_size = PANEL_SIZE
	add_theme_stylebox_override("panel", _surface(SURFACE, 20))
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	add_child(layout)
	var title := Label.new()
	title.text = "Paramètres"
	title.add_theme_color_override("font_color", ACCENT)
	title.add_theme_font_size_override("font_size", 26)
	layout.add_child(title)
	_tabs = TabContainer.new()
	_tabs.add_theme_stylebox_override("panel", _surface(WELL, 14))
	_tabs.add_theme_stylebox_override("tab_selected", _surface(Color("25374a"), 9))
	_tabs.tab_changed.connect(func(_index: int): _cancel_capture())
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_tabs)
	_build_display_tab()
	_build_gameplay_tab()
	_build_audio_tab()
	_build_gamepad_tab()
	_build_controls_tab()
	_build_confirm_bar(layout)
	var back := Button.new()
	back.text = "Retour"
	back.custom_minimum_size.y = 34
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	back.pressed.connect(close)
	layout.add_child(back)
	visibility_changed.connect(func():
		if is_visible_in_tree():
			back.grab_focus()
		else:
			_cancel_capture())


func close() -> void:
	_cancel_capture()
	hide()
	closed.emit()


func _notification(what: int) -> void:
	# The parent may free this node while a display change is being confirmed.
	if what == NOTIFICATION_PREDELETE and _confirm_timer != null \
			and _confirm_timer.timeout.is_connected(_revert_display):
		_confirm_timer.timeout.disconnect(_revert_display)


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
	if not _confirm_restore.has(key):
		_confirm_restore[key] = _pref(&"display", key)
	_store_pref(&"display", key, value)
	_confirm_timer.start(DISPLAY_CONFIRM_SECONDS)
	_confirm_bar.show()


func _keep_display() -> void:
	_confirm_timer.stop()
	_confirm_restore.clear()
	_confirm_bar.hide()


func _revert_display() -> void:
	_confirm_timer.stop()
	for key: StringName in _confirm_restore:
		_store_pref(&"display", key, _confirm_restore[key])
	_confirm_restore.clear()
	_confirm_bar.hide()
	_build_display_tab()


func _process(_delta: float) -> void:
	if _confirm_bar != null and _confirm_bar.visible:
		_confirm_label.text = "Conserver ce mode d'affichage ? Retour automatique dans %d s." % ceili(_confirm_timer.time_left)


# --- Gameplay ----------------------------------------------------------------

func _build_gameplay_tab() -> void:
	var rows := _tab("Jouabilité")
	_heading(rows, "Caméra et souris")
	_slider(rows, "Sensibilité de la souris", 0.02, 0.5, 0.005,
		_movement_value(SENSITIVITY_KEY, DEFAULT_SENSITIVITY),
		func(value: float) -> String: return "%.3f °/px" % value,
		func(value: float): _write_movement_value(SENSITIVITY_KEY, value))
	_slider(rows, "Champ de vision vertical", 55.0, 100.0, 1.0, _movement_value(FOV_KEY, DEFAULT_FOV),
		func(value: float) -> String: return "%d° (≈ %d° horizontal en 16:9)" % [roundi(value), roundi(_horizontal_fov(value))],
		func(value: float): _write_movement_value(FOV_KEY, value))
	var invert := CheckButton.new()
	invert.text = "Inverser l'axe vertical"
	invert.button_pressed = _pref(&"controls", &"invert_y")
	invert.toggled.connect(func(enabled: bool): _store_pref(&"controls", &"invert_y", enabled))
	rows.add_child(invert)
	_invert_mouse = invert
	_note(rows, "La sensibilité en visée se règle par arme dans le panneau de calibration F1.")


static func _horizontal_fov(vertical_degrees: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(vertical_degrees) * 0.5) * 16.0 / 9.0))


func _movement_panel() -> FpsSettingsPanel:
	var scene := get_tree().current_scene
	return scene.find_child("FpsSettingsPanel", true, false) as FpsSettingsPanel if scene else null


func _movement_value(key: StringName, fallback: float) -> float:
	var panel := _movement_panel()
	if panel != null:
		return panel.get_parameter(key)
	var saved := MovementSettingsStore.new().load_settings()
	return float(saved.get("values", {}).get(key, fallback))


## Writes through the F1 panel when a player is loaded, otherwise into the same
## saved file, so the menu and the panel never disagree about a value.
func _write_movement_value(key: StringName, value: float) -> void:
	var panel := _movement_panel()
	if panel != null:
		panel.set_parameter(key, value)
		return
	var store := MovementSettingsStore.new()
	var saved := store.load_settings()
	var values: Dictionary = saved.get("values", {})
	values[key] = value
	store.save_settings(values, saved.get("custom", {}), saved.get("last_profile", &""), saved.get("smg", {}))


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
	_heading(rows, "Réglages de visée et vibration")
	_choice(rows, "Aide au ciblage", GamepadSettings.AIM_ASSIST_MODES.map(
		func(mode: StringName) -> String: return _AIM_ASSIST_LABELS.get(mode, String(mode))),
		GamepadSettings.AIM_ASSIST_MODES.find(_gamepad_value(&"aim_assist"))
	).item_selected.connect(func(index: int):
		_store_gamepad(&"aim_assist", GamepadSettings.AIM_ASSIST_MODES[index]))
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
	_slider(rows, "Vibration", 0.0, 1.0, 0.05, _gamepad_value(&"vibration"),
		func(value: float) -> String: return "%d %%" % roundi(value * 100.0),
		func(value: float): _store_gamepad(&"vibration", value))
	for axis in [&"invert_x", &"invert_y"]:
		var toggle := CheckButton.new()
		toggle.text = "Inverser l'axe horizontal" if axis == &"invert_x" else "Inverser l'axe vertical"
		toggle.button_pressed = bool(_gamepad_value(axis))
		toggle.toggled.connect(func(enabled: bool): _store_gamepad(axis, enabled))
		rows.add_child(toggle)
	_note(rows, "L'aide au ciblage reste hors de la parité classée tant qu'elle n'a pas été validée en test.")
	_build_bindings(rows, device)


const _AIM_ASSIST_LABELS: Dictionary[StringName, String] = {
	&"off": "Désactivée", &"standard": "Standard", &"assisted": "Renforcée"}
const _STAGE_LABELS: Dictionary[StringName, String] = {
	&"hip": "hanche", &"ads": "visée", &"scope": "lunette"}


func _gamepad_value(key: StringName) -> Variant:
	return _preferences.gamepad.get_value(key) if _preferences else GamepadSettings.DEFAULTS[key]


func _store_gamepad(key: StringName, value: Variant) -> void:
	if _preferences:
		_preferences.set_gamepad_value(key, value)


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
	status.add_theme_color_override("font_color", ACCENT)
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
		button.custom_minimum_size.y = 32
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
		_preferences.set_value(section, key, value)


func _tab(title: String) -> VBoxContainer:
	var page := _tabs.get_node_or_null(NodePath(title.replace("/", "·"))) as VBoxContainer
	if page == null:
		page = VBoxContainer.new()
		page.name = title.replace("/", "·")
		_tabs.add_child(page)
		_tabs.set_tab_title(_tabs.get_tab_idx_from_control(page), title)
	else:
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
	style.set_corner_radius_all(7)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, padding)
	return style


static func _heading(rows: VBoxContainer, title: String) -> void:
	var heading := Label.new()
	heading.text = title
	heading.custom_minimum_size.y = 30
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_theme_color_override("font_color", ACCENT)
	rows.add_child(heading)
	rows.add_child(HSeparator.new())


func _row(rows: VBoxContainer, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = LABEL_COLUMN_WIDTH
	row.add_child(label)
	rows.add_child(row)
	return row


func _choice(rows: VBoxContainer, title: String, labels: Array, selected: int) -> OptionButton:
	var option := OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	readout.custom_minimum_size.x = READOUT_MINIMUM_WIDTH
	readout.text = format.call(value)
	slider.value_changed.connect(func(changed: float):
		readout.text = format.call(changed)
		apply.call(changed))
	row.add_child(slider)
	row.add_child(readout)
	return slider


func _note(rows: VBoxContainer, text: String) -> void:
	var note := Label.new()
	note.text = text
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", MUTED)
	rows.add_child(note)
