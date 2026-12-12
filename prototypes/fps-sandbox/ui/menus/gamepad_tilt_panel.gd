class_name GamepadTiltPanel
extends VBoxContainer

## Gamepad tilt assignments for the Manette page of the settings menu.
##
## WHY a panel of its own: tilt is neither a stick conditioning value nor a chord
## of raw presses. It reads the pad's accelerometer, so the page must also say
## whether a sensor-capable pad is connected: an Xbox pad has no accelerometer and
## can never answer a tilt, and the player must not blame the assignment for it.
##
## The assignment is a held activation: the action is pressed while the pad stays
## rolled past the threshold and released once it is back at neutral. Simple
## bindings and chords are never replaced.

signal changed

const ACTION_LABEL_WIDTH := 150
const NONE_LABEL := "Aucune"


var _preferences: PlayerPreferences
var _actions: Array[StringName] = []
var _labels: PackedStringArray = []
var _left_choice: OptionButton
var _right_choice: OptionButton
var _forward_choice: OptionButton
var _backward_choice: OptionButton
var _invert_toggle: CheckButton
var _status: Label


func setup(preferences: PlayerPreferences) -> void:
	_preferences = preferences
	_build()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree():
		refresh_status()


# --- Construction ------------------------------------------------------------

func _build() -> void:
	add_theme_constant_override("separation", 8)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var heading := Label.new()
	heading.text = "Inclinaison de la manette"
	heading.custom_minimum_size.y = 30
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.theme_type_variation = &"AccentLabel"
	add_child(heading)
	add_child(HSeparator.new())
	_note("Approchez la manette en la tenant devant vous, puis inclinez-la à gauche, à droite, en avant ou en arrière : l'action assignée reste enfoncée pendant l'inclinaison et se relâche au retour au repos. En avant, le haut de la manette s'éloigne de vous ; en arrière, il se rapproche. Le Point neutre est appris à la prise en main ; les capteurs ne sont activés que lorsqu'une action est assignée.")
	_build_actions()
	_build_invert()
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.theme_type_variation = &"MutedLabel"
	add_child(_status)
	_note("Manettes à capteurs : DualSense, DualShock 4 et manettes Pro. Les manettes Xbox n'ont pas d'accéléromètre. L'inclinaison est une activation alternative : les assignations simples et les combos restent actifs.")
	refresh_status()


func _build_actions() -> void:
	_collect_actions()
	_left_choice = _build_direction_row("Incliner à gauche", GamepadTilt.DIRECTION_LEFT)
	_right_choice = _build_direction_row("Incliner à droite", GamepadTilt.DIRECTION_RIGHT)
	_forward_choice = _build_direction_row("Incliner en avant", GamepadTilt.DIRECTION_FORWARD)
	_backward_choice = _build_direction_row("Incliner en arrière", GamepadTilt.DIRECTION_BACKWARD)


func _collect_actions() -> void:
	for entry in InputBindings.REMAPPABLE:
		if not InputBindings.supports(entry, InputBindings.Device.GAMEPAD):
			continue
		_actions.append(entry.action)
		_labels.append(String(entry.label))


func _build_direction_row(text: String, direction: StringName) -> OptionButton:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = ACTION_LABEL_WIDTH
	label.theme_type_variation = &"MutedLabel"
	row.add_child(label)
	var choice := OptionButton.new()
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice.add_item(NONE_LABEL)
	for item_label: String in _labels:
		choice.add_item(item_label)
	choice.select(_stored_index(direction))
	choice.item_selected.connect(_on_action_selected.bind(direction))
	row.add_child(choice)
	add_child(row)
	return choice


func _build_invert() -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = "Inverser"
	label.custom_minimum_size.x = ACTION_LABEL_WIDTH
	label.theme_type_variation = &"MutedLabel"
	row.add_child(label)
	_invert_toggle = CheckButton.new()
	_invert_toggle.text = "Inverser gauche et droite"
	_invert_toggle.button_pressed = bool(_config().get(GamepadTilt.KEY_INVERT, false))
	_invert_toggle.toggled.connect(_on_invert_toggled)
	row.add_child(_invert_toggle)
	add_child(row)


func _note(text: String) -> void:
	var note := Label.new()
	note.text = text
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.theme_type_variation = &"MutedLabel"
	add_child(note)


# --- Behaviour ---------------------------------------------------------------

func _config() -> Dictionary:
	return _preferences.tilt() if _preferences != null else GamepadTilt.defaults()


func _stored_index(direction: StringName) -> int:
	if _preferences == null:
		return 0
	var action := _preferences.tilt_action(direction)
	return _actions.find(action) + 1 if _actions.has(action) else 0


func _on_action_selected(index: int, direction: StringName) -> void:
	if _preferences == null:
		return
	var action: StringName = _actions[index - 1] if index > 0 and index <= _actions.size() else &""
	var result := _preferences.set_tilt_action(direction, action)
	if not bool(result.get("ok", false)):
		_status.text = "Ce choix est refusé : une action ne peut pas répondre aux deux inclinaisons."
		_refresh_choices()
		return
	_status.text = "Inclinaison enregistrée." if bool(result.get("saved", true)) \
		else "Inclinaison appliquée, mais le fichier de préférences n'a pas pu être écrit."
	changed.emit()
	refresh_status()


func _on_invert_toggled(pressed: bool) -> void:
	if _preferences == null:
		return
	var result := _preferences.set_tilt_invert(pressed)
	if not bool(result.get("ok", false)):
		_invert_toggle.set_pressed_no_signal(not pressed)
		_status.text = "L'inversion n'a pas pu être enregistrée."
		return
	_status.text = "Sens de l'inclinaison inversé." if pressed else "Sens de l'inclinaison rétabli."


func _refresh_choices() -> void:
	if _left_choice != null:
		_left_choice.select(_stored_index(GamepadTilt.DIRECTION_LEFT))
	if _right_choice != null:
		_right_choice.select(_stored_index(GamepadTilt.DIRECTION_RIGHT))
	if _forward_choice != null:
		_forward_choice.select(_stored_index(GamepadTilt.DIRECTION_FORWARD))
	if _backward_choice != null:
		_backward_choice.select(_stored_index(GamepadTilt.DIRECTION_BACKWARD))
	if _invert_toggle != null:
		_invert_toggle.set_pressed_no_signal(bool(_config().get(GamepadTilt.KEY_INVERT, false)))


## Public so the page can refresh after a pad is connected or the tab is shown.
func refresh_status() -> void:
	if _status == null or _preferences == null:
		return
	var pad := _preferences.motion_sensor_pad()
	if pad < 0:
		_status.text = "Aucune manette à capteurs détectée. Branchez une manette compatible (DualSense, DualShock 4, manette Pro) pour utiliser l'inclinaison."
		return
	var state := "actifs" if Input.is_joy_motion_sensors_enabled(pad) else "en veille"
	_status.text = "Manette détectée : %s · capteurs %s." % [Input.get_joy_name(pad), state]
