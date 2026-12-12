class_name GamepadGestureCapture
extends VBoxContainer

## Per-row gesture assignment for the Manette page of the settings menu.
##
## Each gamepad binding row opens this panel for one action. It offers the three
## supported gestures and their removal: a combo captures two presses in order
## and waits for Start to save, while a long or double press saves its single
## source as soon as it is captured. The controller owns the capture UX only:
## primitives are read with GamepadChords, glyphs come from GamepadGlyphs, and
## persistence stays behind the PlayerPreferences gesture contract. The capture
## gate goes through PlayerPreferences.begin_chord_capture, so the chord and
## tilt runtimes never inject while the player composes a gesture.
##
## Session flow: choose a gesture -> press the pad entries -> Start saves a
## combo; B or Échap cancels without writing. Removing a gesture never touches
## the simple binding or the other gesture kinds.

signal changed(action: StringName)
signal closed

const CHIP_GLYPH_SIZE := 20
const COMBO_STEPS := 2
const REMOVE_MODE := "remove"
const COMBO_LABEL := "Combo (2 appuis)"
const LONG_LABEL := "Appui long"
const DOUBLE_LABEL := "Double appui"
const REMOVE_LABEL := "Retirer"
const CLOSE_LABEL := "Fermer"
const INSTRUCTIONS_COMBO := "Appuyez sur deux entrées, dans l'ordre. Start enregistre · B ou Échap annule."
const INSTRUCTIONS_SINGLE := "Appuyez sur l'entrée à utiliser pour ce geste. B ou Échap annule."
const CANCELLED_TEXT := "Capture annulée : aucun geste n'a été écrit."
const REFUSED_TEXT := "Geste refusé : ce geste est déjà utilisé par une autre commande ou n'est pas valide."
const SAVE_FAILED_TEXT := "Enregistrement impossible : le fichier de préférences n'a pas pu être écrit."
const REMOVE_FAILED_TEXT := "Suppression impossible : le fichier de préférences n'a pas pu être écrit."
const IDLE_TEXT := "Aucun geste assigné. Choisissez Combo, Appui long ou Double appui."

var _preferences: PlayerPreferences
var _glyphs: GamepadGlyphs
var _action_label: Callable
var _action: StringName = &""
var _origin: Control
var _heading: Label
var _status: Label
var _chips: HBoxContainer
var _mode_buttons: Dictionary[String, Button] = {}
var _capturing := false
var _mode: String = ""
var _capture_device := -1
var _steps: Array[Dictionary] = []


func setup(preferences: PlayerPreferences, glyphs: GamepadGlyphs,
		action_label: Callable) -> void:
	_preferences = preferences
	_glyphs = glyphs
	_action_label = action_label
	_build()
	hide()


func _notification(what: int) -> void:
	# A freed menu must not leave the runtime gated on a capture that no longer
	# exists, otherwise the chord and tilt runtimes would stay inert.
	if what == NOTIFICATION_PREDELETE and _capturing and is_instance_valid(_preferences):
		_preferences.end_chord_capture()


# --- Construction ------------------------------------------------------------

func _build() -> void:
	add_theme_constant_override("separation", 8)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heading = Label.new()
	_heading.custom_minimum_size.y = 30
	_heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_heading.theme_type_variation = &"AccentLabel"
	add_child(_heading)
	add_child(HSeparator.new())
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.theme_type_variation = &"AccentLabel"
	add_child(_status)
	_chips = HBoxContainer.new()
	_chips.name = "GestureChips"
	_chips.add_theme_constant_override("separation", 6)
	add_child(_chips)
	var options := HBoxContainer.new()
	options.name = "GestureModes"
	options.add_theme_constant_override("separation", 8)
	for entry: Array in [
		[PlayerPreferences.GESTURE_KIND_COMBO, COMBO_LABEL],
		[PlayerPreferences.GESTURE_KIND_LONG, LONG_LABEL],
		[PlayerPreferences.GESTURE_KIND_DOUBLE, DOUBLE_LABEL],
		[REMOVE_MODE, REMOVE_LABEL],
	]:
		var button := Button.new()
		button.name = "Mode_%s" % String(entry[0])
		button.text = String(entry[1])
		button.theme_type_variation = &"CompactButton"
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_mode_pressed.bind(String(entry[0])))
		options.add_child(button)
		_mode_buttons[String(entry[0])] = button
	add_child(options)
	var close_row := HBoxContainer.new()
	close_row.alignment = BoxContainer.ALIGNMENT_END
	var close_button := Button.new()
	close_button.name = "CloseGestureCapture"
	close_button.text = CLOSE_LABEL
	close_button.theme_type_variation = &"GhostButton"
	close_button.pressed.connect(close)
	close_row.add_child(close_button)
	add_child(close_row)


# --- Opening and closing -----------------------------------------------------

func is_open() -> bool:
	return visible


func is_capturing() -> bool:
	return _capturing


func action() -> StringName:
	return _action


## Shows the panel for one action and gives the pad a focus owner inside it.
func open(action: StringName, origin: Control) -> void:
	if _preferences == null:
		return
	_action = action
	_origin = origin
	_heading.text = "Geste · %s" % _label(action)
	show()
	_refresh()
	_status.text = _idle_text()
	_mode_buttons[PlayerPreferences.GESTURE_KIND_COMBO].grab_focus()


## Hides the panel and returns the focus to the row button that opened it.
func close() -> void:
	if _capturing:
		_finish_capture()
	_steps.clear()
	_mode = ""
	_action = &""
	_status.text = ""
	hide()
	_refresh()
	closed.emit()
	if is_instance_valid(_origin) and _origin.is_visible_in_tree():
		_origin.grab_focus()
	_origin = null


func refresh_glyphs() -> void:
	_refresh()


# --- Capture -----------------------------------------------------------------

func _on_mode_pressed(mode: String) -> void:
	if _capturing or _preferences == null:
		return
	if mode == REMOVE_MODE:
		_remove_gesture()
		return
	begin_capture(mode)


func begin_capture(mode: String) -> void:
	if _capturing or _preferences == null or _action == &"":
		return
	if not _mode_buttons.has(mode) or mode == REMOVE_MODE:
		return
	_mode = mode
	_steps.clear()
	_capture_device = -1
	_capturing = true
	_preferences.begin_chord_capture()
	_status.text = INSTRUCTIONS_COMBO if mode == PlayerPreferences.GESTURE_KIND_COMBO \
		else INSTRUCTIONS_SINGLE
	_refresh()


## Called by the settings screen for every event while the panel is open.
## Returns true when the panel consumed the event: while a capture runs it owns
## every pad entry, otherwise only Escape and pad B close it, so D-pad and A
## keep navigating the panel buttons.
func handle_input(event: InputEvent) -> bool:
	if not visible:
		return false
	if event is InputEventKey:
		if event.pressed and not event.echo and _is_escape(event):
			_cancel_or_close()
			return true
		return false
	if event is InputEventJoypadButton:
		if not event.pressed:
			return false
		if event.button_index == JOY_BUTTON_B:
			_cancel_or_close()
			return true
		if not _capturing:
			return false
		if event.button_index == JOY_BUTTON_START:
			_confirm_combo()
		else:
			_append_event(event)
		return true
	if event is InputEventJoypadMotion:
		if not _capturing:
			return false
		_append_event(event)
		return true
	return false


func _cancel_or_close() -> void:
	if _capturing:
		cancel_capture()
	else:
		close()


## Ends an in-progress capture without writing. Called on cancel, tab change,
## hide and close, so reopening the panel never exposes a stale sequence.
func cancel_capture() -> void:
	_finish_capture()
	_status.text = CANCELLED_TEXT
	_refresh()
	_mode_buttons[PlayerPreferences.GESTURE_KIND_COMBO].grab_focus()


func _append_event(event: InputEvent) -> void:
	var primitive := GamepadChords.primitive_from_event(event)
	if primitive.is_empty():
		return
	if _capture_device < 0:
		_capture_device = int(event.device)
	elif int(event.device) != _capture_device:
		_status.text = "Même manette uniquement : ignorez l'autre manette."
		return
	for existing: Dictionary in _steps:
		if GamepadChords.primitive_equal(existing, primitive):
			_status.text = "Cette entrée est déjà dans le geste."
			return
	var limit := COMBO_STEPS if _mode == PlayerPreferences.GESTURE_KIND_COMBO else 1
	if _steps.size() >= limit:
		_status.text = "Deux appuis maximum pour un combo : Start enregistre le geste." \
			if _mode == PlayerPreferences.GESTURE_KIND_COMBO else "Une seule entrée suffit pour ce geste."
		return
	_steps.append(primitive)
	if _mode == PlayerPreferences.GESTURE_KIND_COMBO:
		if _steps.size() == COMBO_STEPS:
			_status.text = "Combo : %s. Start enregistre · B ou Échap annule." % _steps_text()
		else:
			_status.text = "Première entrée : %s. Appuyez sur le déclencheur." % _steps_text()
		_refresh()
		return
	_save_gesture(_gesture_from_steps())


func _confirm_combo() -> void:
	if _mode != PlayerPreferences.GESTURE_KIND_COMBO or _steps.size() < COMBO_STEPS:
		_status.text = "Un combo demande deux appuis distincts avant Start."
		return
	_save_gesture(_gesture_from_steps())


func _gesture_from_steps() -> Dictionary:
	if _steps.is_empty():
		return {}
	match _mode:
		PlayerPreferences.GESTURE_KIND_COMBO:
			if _steps.size() < COMBO_STEPS:
				return {}
			return {"kind": PlayerPreferences.GESTURE_KIND_COMBO,
				"sequence": [_steps[0].duplicate(true), _steps[1].duplicate(true)]}
		PlayerPreferences.GESTURE_KIND_LONG:
			return {"kind": PlayerPreferences.GESTURE_KIND_LONG,
				"source": _steps[0].duplicate(true),
				"hold": PlayerPreferences.GESTURE_LONG_HOLD}
		PlayerPreferences.GESTURE_KIND_DOUBLE:
			return {"kind": PlayerPreferences.GESTURE_KIND_DOUBLE,
				"source": _steps[0].duplicate(true),
				"window": PlayerPreferences.GESTURE_DOUBLE_WINDOW}
	return {}


func _save_gesture(gesture: Dictionary) -> void:
	if _preferences == null or gesture.is_empty():
		return
	var result := _preferences.set_gesture(_action, gesture)
	if bool(result.get("ok", false)):
		_finish_capture()
		changed.emit(_action)
		close()
		return
	_finish_capture()
	_status.text = REFUSED_TEXT
	for error: String in result.get("errors", []):
		if error.begins_with("Cannot save"):
			_status.text = SAVE_FAILED_TEXT
			break
	_mode_buttons[PlayerPreferences.GESTURE_KIND_COMBO].grab_focus()
	_refresh()


func _remove_gesture() -> void:
	if _preferences == null:
		return
	var result := _preferences.clear_gesture(_action)
	if bool(result.get("ok", false)):
		changed.emit(_action)
		close()
		return
	_status.text = REMOVE_FAILED_TEXT
	_refresh()


func _finish_capture() -> void:
	if _capturing and _preferences != null:
		_preferences.end_chord_capture()
	_capturing = false
	_capture_device = -1
	_mode = ""
	_steps.clear()
	_refresh()


# --- Presentation ------------------------------------------------------------

## Short row label for the gesture button: "—", "Combo", "Long" or "Double".
static func summary(gesture: Dictionary) -> String:
	match String(gesture.get("kind", "")):
		PlayerPreferences.GESTURE_KIND_COMBO:
			return "Combo"
		PlayerPreferences.GESTURE_KIND_LONG:
			return "Long"
		PlayerPreferences.GESTURE_KIND_DOUBLE:
			return "Double"
	return "—"


## One-line gesture description shared by the row tooltip and the panel.
static func detail(gesture: Dictionary) -> String:
	match String(gesture.get("kind", "")):
		PlayerPreferences.GESTURE_KIND_COMBO:
			var sequence: Array = gesture.get("sequence", [])
			var parts := PackedStringArray()
			for primitive in sequence:
				parts.append(primitive_label(primitive))
			return "Combo · %s" % " → ".join(parts)
		PlayerPreferences.GESTURE_KIND_LONG:
			return "Appui long · %s (%d ms)" % [
				primitive_label(gesture.get("source", {})),
				roundi(float(gesture.get("hold", PlayerPreferences.GESTURE_LONG_HOLD)) * 1000.0)]
		PlayerPreferences.GESTURE_KIND_DOUBLE:
			return "Double appui · %s (%d ms)" % [
				primitive_label(gesture.get("source", {})),
				roundi(float(gesture.get("window", PlayerPreferences.GESTURE_DOUBLE_WINDOW)) * 1000.0)]
	return ""


## Glyphs stay accessible through their text label, as on the binding rows.
static func primitive_label(primitive: Variant) -> String:
	var event := InputBindings.from_data(primitive)
	return InputBindings.describe(event) if event != null \
		else GamepadChords.format_primitive(primitive)


func _refresh() -> void:
	if _chips == null:
		return
	var primitives: Array = []
	if _capturing:
		primitives = _steps.duplicate(true)
	elif _preferences != null and _action != &"":
		var gesture := _preferences.gesture_for(_action)
		match String(gesture.get("kind", "")):
			PlayerPreferences.GESTURE_KIND_COMBO:
				primitives = (gesture.get("sequence", []) as Array).duplicate(true)
			PlayerPreferences.GESTURE_KIND_LONG, PlayerPreferences.GESTURE_KIND_DOUBLE:
				primitives = [gesture.get("source", {})]
	_build_chips(_chips, primitives, CHIP_GLYPH_SIZE)


func _idle_text() -> String:
	if _preferences == null or _action == &"":
		return IDLE_TEXT
	var gesture := _preferences.gesture_for(_action)
	var description := detail(gesture)
	return "Geste actuel : %s." % description if not description.is_empty() else IDLE_TEXT


func _steps_text() -> String:
	var parts := PackedStringArray()
	for primitive: Dictionary in _steps:
		parts.append(primitive_label(primitive))
	return " → ".join(parts)


func _label(action: StringName) -> String:
	return String(_action_label.call(action)) if _action_label.is_valid() else String(action)


func _build_chips(box: HBoxContainer, primitives: Array, size: int) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	if primitives.is_empty():
		var empty := Label.new()
		empty.text = "En attente de la première entrée…" if _capturing else "Aucun geste"
		empty.theme_type_variation = &"MutedLabel"
		box.add_child(empty)
		return
	for index in primitives.size():
		if index > 0:
			var arrow := Label.new()
			arrow.text = "→"
			arrow.theme_type_variation = &"MutedLabel"
			box.add_child(arrow)
		_add_chip(box, primitives[index], size)


func _add_chip(box: HBoxContainer, primitive: Variant, size: int) -> void:
	var event := InputBindings.from_data(primitive)
	if event != null and _glyphs != null:
		var texture := _glyphs.texture_for_event(event, size)
		if texture != null:
			var icon := TextureRect.new()
			icon.texture = texture
			icon.custom_minimum_size = Vector2(size, size)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(icon)
	var label := Label.new()
	label.text = InputBindings.describe(event) if event != null \
		else GamepadChords.format_primitive(primitive)
	box.add_child(label)


static func _is_escape(event: InputEventKey) -> bool:
	return event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE
