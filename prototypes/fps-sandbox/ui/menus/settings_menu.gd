class_name SettingsMenu
extends PanelContainer

## Player settings screen, shared by the main menu, the pause menu and the
## multiplayer lab. It only edits values through their owners: display, audio
## and controls through PlayerPreferences, sensitivity and field of view through
## the movement settings of the F1 panel, so each value keeps a single source.

signal closed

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
var _binding_buttons: Dictionary[StringName, Button] = {}
var _waiting_action: StringName = &""
var _controls_status: Label
var _confirm_bar: HBoxContainer
var _confirm_label: Label
var _confirm_timer: Timer
var _confirm_restore := {}


func _ready() -> void:
	_preferences = get_node_or_null("/root/Preferences") as PlayerPreferences
	custom_minimum_size = Vector2(720, 520)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	add_child(layout)
	var title := Label.new()
	title.text = "Paramètres"
	title.add_theme_font_size_override("font_size", 26)
	layout.add_child(title)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_tabs)
	_build_display_tab()
	_build_gameplay_tab()
	_build_audio_tab()
	_build_controls_tab()
	_build_confirm_bar(layout)
	var back := Button.new()
	back.text = "Retour"
	back.pressed.connect(close)
	layout.add_child(back)
	visibility_changed.connect(func(): if visible: back.grab_focus())


func close() -> void:
	_cancel_capture()
	hide()
	closed.emit()


func is_capturing() -> bool:
	return _waiting_action != &""


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if is_capturing():
		_capture_binding(event)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"release_mouse"):
		close()
		get_viewport().set_input_as_handled()


# --- Display -----------------------------------------------------------------

func _build_display_tab() -> void:
	var rows := _tab("Affichage")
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
	_note(rows, "F11 bascule le plein écran à tout moment.")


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
	_rebuild_tab(0, _build_display_tab)


func _process(_delta: float) -> void:
	if _confirm_bar != null and _confirm_bar.visible:
		_confirm_label.text = "Conserver ce mode d'affichage ? Retour automatique dans %d s." % ceili(_confirm_timer.time_left)


# --- Gameplay ----------------------------------------------------------------

func _build_gameplay_tab() -> void:
	var rows := _tab("Jouabilité")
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
	for bus in PlayerPreferences.AUDIO_BUSES:
		_slider(rows, BUS_LABELS[bus], 0.0, 1.0, 0.05, _pref(&"audio", bus),
			func(value: float) -> String: return "%d %%" % roundi(value * 100.0),
			func(value: float): _store_pref(&"audio", bus, value))


# --- Controls ----------------------------------------------------------------

func _build_controls_tab() -> void:
	var rows := _tab("Commandes")
	_binding_buttons.clear()
	var group := ""
	for entry in InputBindings.REMAPPABLE:
		if entry.group != group:
			group = entry.group
			var heading := Label.new()
			heading.text = group
			heading.add_theme_color_override("font_color", Color(0.55, 0.82, 0.95))
			rows.add_child(heading)
		var button := Button.new()
		button.custom_minimum_size.x = 200
		button.pressed.connect(_begin_capture.bind(entry.action))
		_row(rows, entry.label).add_child(button)
		_binding_buttons[entry.action] = button
	_controls_status = Label.new()
	_controls_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_controls_status)
	var reset := Button.new()
	reset.text = "Rétablir les commandes par défaut"
	reset.pressed.connect(func():
		if _preferences:
			_preferences.reset_controls()
		_refresh_bindings()
		_controls_status.text = "Commandes par défaut rétablies.")
	rows.add_child(reset)
	_note(rows, "Les touches suivent leur position physique : ZQSD en AZERTY, WASD en QWERTY.")
	_refresh_bindings()


func _refresh_bindings() -> void:
	for action in _binding_buttons:
		var event := InputBindings.primary_event(action)
		_binding_buttons[action].text = InputBindings.describe(event) if event else "Non assignée"


func _begin_capture(action: StringName) -> void:
	_refresh_bindings()
	_waiting_action = action
	_binding_buttons[action].text = "Appuyer sur une touche…"
	_controls_status.text = "Échap annule."


func _capture_binding(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and InputBindings.same_input(event, _escape()):
		_cancel_capture()
		return
	if not InputBindings.is_bindable(event):
		return
	var action := _waiting_action
	_waiting_action = &""
	var displaced := _preferences.rebind(action, event) if _preferences else InputBindings.rebind(action, event)
	_controls_status.text = "" if displaced == &"" else "%s reçoit l'ancienne touche de %s." % [
		_label_for(displaced), _label_for(action)]
	_refresh_bindings()


func _cancel_capture() -> void:
	_waiting_action = &""
	if _controls_status != null:
		_controls_status.text = ""
	_refresh_bindings()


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
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)
	return rows


func _rebuild_tab(index: int, builder: Callable) -> void:
	var old := _tabs.get_child(index)
	var position := old.get_index()
	_tabs.remove_child(old)
	old.queue_free()
	builder.call()
	_tabs.move_child(_tabs.get_child(_tabs.get_child_count() - 1), position)
	_tabs.current_tab = position


func _row(rows: VBoxContainer, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 260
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
	readout.custom_minimum_size.x = 190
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
	note.modulate = Color(1, 1, 1, 0.65)
	rows.add_child(note)
