class_name GamepadChordEditor
extends VBoxContainer

## Gamepad chord capture for the Manette page of the settings menu.
##
## A chord is an ordered sequence of held modifiers followed by one final
## trigger, always performed on the same physical pad. The controller owns the
## capture UX only: primitives are read with GamepadChords, glyphs come from
## GamepadGlyphs, and persistence stays behind the PlayerPreferences contract
## (chord_for/set_chord/clear_chord and the capture gate). Simple bindings are
## never touched here, so a chord is an alternate activation, not a replacement.
##
## Session flow: Capturer -> presses append -> Start saves, Select or Échap
## cancels without writing. A trigger that already activates another action
## produces a conflict that the player must either resolve or accept explicitly.

signal changed

const ACTION_LABEL_WIDTH := 150
const CHIP_GLYPH_SIZE := 20
const MAX_STEPS := 4
const MAX_MODIFIERS := MAX_STEPS - 1
const CAPTURE_BUTTON_TEXT := "Capturer un combo"
const CANCEL_BUTTON_TEXT := "Annuler la capture"
const INSTRUCTIONS := "Composez le combo sur une seule manette : maintenez les modificateurs, puis appuyez sur le déclencheur final. Start enregistre · Select ou Échap annule."

var _preferences: PlayerPreferences
var _glyphs: GamepadGlyphs
var _action_label: Callable
var _actions: Array[StringName] = []
var _action_choice: OptionButton
var _combo_row: HBoxContainer
var _capture_row: HBoxContainer
var _capture_button: Button
var _clear_button: Button
var _retry_button: Button
var _status: Label
var _capturing := false
var _capture_device := -1
var _steps: Array[Dictionary] = []
## Captured sequence kept aside while the player decides about a conflict.
var _pending_steps: Array[Dictionary] = []
var _conflict_action: StringName = &""


func setup(preferences: PlayerPreferences, glyphs: GamepadGlyphs,
		action_label: Callable) -> void:
	_preferences = preferences
	_glyphs = glyphs
	_action_label = action_label
	_build()


func _notification(what: int) -> void:
	# A freed menu must not leave the runtime gated on a capture that no longer
	# exists, otherwise gamepad chords would stay inert until the app restarts.
	if what == NOTIFICATION_PREDELETE and _capturing and is_instance_valid(_preferences):
		_preferences.end_chord_capture()


# --- Construction ------------------------------------------------------------

func _build() -> void:
	add_theme_constant_override("separation", 8)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var heading := Label.new()
	heading.text = "Combos manette"
	heading.custom_minimum_size.y = 30
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.theme_type_variation = &"AccentLabel"
	add_child(heading)
	add_child(HSeparator.new())
	_note("Un combo est une activation alternative de la commande choisie : les assignations simples restent actives et ne sont jamais remplacées.")
	_build_action_row()
	_build_combo_row()
	_build_capture_row()
	_build_buttons()
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.theme_type_variation = &"AccentLabel"
	add_child(_status)
	_note("Même manette uniquement pour toutes les entrées. « Effacer le combo » retire le combo de la commande choisie ; les assignations simples ne changent pas.")
	_refresh()


func _build_action_row() -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = "Commande"
	label.custom_minimum_size.x = ACTION_LABEL_WIDTH
	label.theme_type_variation = &"MutedLabel"
	row.add_child(label)
	_action_choice = OptionButton.new()
	_action_choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action_choice.fit_to_longest_item = false
	for entry in InputBindings.REMAPPABLE:
		if not InputBindings.supports(entry, InputBindings.Device.GAMEPAD):
			continue
		_actions.append(entry.action)
		_action_choice.add_item(String(entry.label))
	_action_choice.item_selected.connect(_on_action_selected)
	row.add_child(_action_choice)
	add_child(row)
	var configured: Dictionary = _preferences.chords() if _preferences else {}
	_action_choice.select(_first_configured_index(configured))


func _first_configured_index(configured: Dictionary) -> int:
	for index in _actions.size():
		if configured.has(String(_actions[index])):
			return index
	return 0


func _build_combo_row() -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = "Combo actuel"
	label.custom_minimum_size.x = ACTION_LABEL_WIDTH
	label.theme_type_variation = &"MutedLabel"
	row.add_child(label)
	_combo_row = HBoxContainer.new()
	_combo_row.add_theme_constant_override("separation", 6)
	_combo_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_combo_row)
	add_child(row)


func _build_capture_row() -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = "Saisie"
	label.custom_minimum_size.x = ACTION_LABEL_WIDTH
	label.theme_type_variation = &"MutedLabel"
	row.add_child(label)
	_capture_row = HBoxContainer.new()
	_capture_row.add_theme_constant_override("separation", 6)
	_capture_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_capture_row.hide()
	row.add_child(_capture_row)
	add_child(row)


func _build_buttons() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_capture_button = Button.new()
	_capture_button.text = CAPTURE_BUTTON_TEXT
	_capture_button.theme_type_variation = &"CompactButton"
	_capture_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_capture_button.disabled = _preferences == null
	_capture_button.pressed.connect(_on_capture_pressed)
	row.add_child(_capture_button)
	_clear_button = Button.new()
	_clear_button.text = "Effacer le combo"
	_clear_button.theme_type_variation = &"CompactButton"
	_clear_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clear_button.disabled = _preferences == null
	_clear_button.pressed.connect(_on_clear_pressed)
	row.add_child(_clear_button)
	_retry_button = Button.new()
	_retry_button.text = "Conserver le chevauchement"
	_retry_button.theme_type_variation = &"CompactButton"
	_retry_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_retry_button.hide()
	_retry_button.pressed.connect(_on_retry_pressed)
	row.add_child(_retry_button)
	add_child(row)


func _note(text: String) -> void:
	var note := Label.new()
	note.text = text
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.theme_type_variation = &"MutedLabel"
	add_child(note)


# --- Selection and feedback --------------------------------------------------

func _on_action_selected(_index: int) -> void:
	if _capturing:
		return
	_conflict_action = &""
	_pending_steps.clear()
	_retry_button.hide()
	_status.text = ""
	_refresh()


func _selected_action() -> StringName:
	if _action_choice == null or _actions.is_empty():
		return &""
	return _actions[clampi(_action_choice.selected, 0, _actions.size() - 1)]


func _refresh() -> void:
	if _combo_row == null or _preferences == null:
		return
	var action := _selected_action()
	_clear_button.disabled = _preferences == null or _preferences.chord_for(action).is_empty()
	_build_chips(_combo_row, _preferences.chord_for(action), CHIP_GLYPH_SIZE)
	_build_chips(_capture_row, _steps, CHIP_GLYPH_SIZE)


func refresh_glyphs() -> void:
	if _combo_row == null:
		return
	_refresh()


func _build_chips(box: HBoxContainer, primitives: Array, size: int) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	if primitives.is_empty():
		var empty := Label.new()
		empty.text = "Aucun combo" if box == _combo_row else "En attente de la première entrée…"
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


# --- Capture -----------------------------------------------------------------

func is_capturing() -> bool:
	return _capturing


func _on_capture_pressed() -> void:
	if _capturing:
		cancel_capture()
	else:
		begin_capture()


func begin_capture() -> void:
	if _capturing or _preferences == null:
		return
	_conflict_action = &""
	_pending_steps.clear()
	_retry_button.hide()
	_steps.clear()
	_capture_device = -1
	_capturing = true
	_preferences.begin_chord_capture()
	_capture_button.text = CANCEL_BUTTON_TEXT
	_action_choice.disabled = true
	_clear_button.disabled = true
	_capture_row.show()
	_update_capture_prompt()
	_refresh()


## Called by the settings screen while a capture is in progress.
func handle_input(event: InputEvent) -> void:
	if not _capturing:
		return
	if event is InputEventKey:
		if event.pressed and not event.echo and _is_escape(event):
			cancel_capture()
		return
	if event is InputEventJoypadButton:
		if not event.pressed:
			return
		if event.button_index == JOY_BUTTON_BACK:
			cancel_capture()
		elif event.button_index == JOY_BUTTON_START:
			_confirm_capture()
		else:
			_append_event(event)
		return
	if event is InputEventJoypadMotion:
		_append_event(event)


func _append_event(event: InputEvent) -> void:
	var primitive := GamepadChords.primitive_from_event(event)
	if primitive.is_empty():
		return
	if _capture_device < 0:
		_capture_device = int(event.device)
	elif int(event.device) != _capture_device:
		_status.text = "Même manette uniquement : ignorez l’autre manette."
		return
	for existing: Dictionary in _steps:
		if GamepadChords.primitive_equal(existing, primitive):
			_status.text = "Cette entrée est déjà dans le combo."
			return
	if _steps.size() >= MAX_STEPS:
		_status.text = "Combo limité à %d entrées (%d modificateurs et le déclencheur). Start pour enregistrer." \
			% [MAX_STEPS, MAX_MODIFIERS]
		return
	_steps.append(primitive)
	_update_capture_prompt()
	_refresh()


func _update_capture_prompt() -> void:
	var steps := PackedStringArray()
	for primitive: Dictionary in _steps:
		var event := InputBindings.from_data(primitive)
		steps.append(InputBindings.describe(event) if event != null else "?")
	if steps.is_empty():
		_status.text = INSTRUCTIONS
	else:
		_status.text = "Combo en cours : %s. Start enregistre · Select ou Échap annule." \
			% " → ".join(steps)


func _confirm_capture() -> void:
	if _steps.size() < 2:
		_status.text = "Un combo demande au moins deux entrées : un ou plusieurs modificateurs, puis le déclencheur final."
		return
	_save_capture(false)


func _save_capture(allow_trigger_overlap: bool) -> void:
	if _preferences == null:
		return
	var result := _preferences.set_chord(_selected_action(), _steps, allow_trigger_overlap)
	if bool(result.get("ok", false)):
		_finish_capture()
		_status.text = "Combo enregistré." if bool(result.get("saved", true)) \
			else "Combo appliqué, mais le fichier de préférences n’a pas pu être écrit."
		_conflict_action = &""
		_pending_steps.clear()
		_retry_button.hide()
		_refresh()
		changed.emit()
		return
	var conflicts: Array = result.get("conflicts", [])
	if not allow_trigger_overlap and not conflicts.is_empty():
		_show_conflict(StringName(conflicts[0].get("action", &"")))
		return
	_finish_capture()
	_status.text = "Combo refusé : cette séquence est déjà utilisée par un autre combo ou n’est pas valide."
	print_verbose("Chord rejected for %s: %s" % [_selected_action(), result.get("errors", [])])
	_refresh()


func _show_conflict(action: StringName) -> void:
	_conflict_action = action
	_pending_steps = _steps.duplicate(true)
	_finish_capture()
	_retry_button.show()
	var name := String(_action_label.call(action)) if _action_label.is_valid() else String(action)
	_status.text = "Conflit : « %s » utilise déjà ce déclencheur. Choisissez un autre déclencheur, ou conservez le chevauchement si les deux activations sont voulues." % name


func _on_retry_pressed() -> void:
	if _pending_steps.is_empty():
		return
	_steps = _pending_steps.duplicate(true)
	_save_capture(true)


## Ends an in-progress capture and drops any undecided conflict. Called on tab
## change, hide and close, so reopening the page never exposes a stale decision.
func cancel_capture() -> void:
	var was_capturing := _capturing
	if was_capturing:
		_finish_capture()
	_pending_steps.clear()
	_conflict_action = &""
	if _retry_button != null:
		_retry_button.hide()
	if was_capturing:
		_status.text = "Capture annulée : aucun combo n’a été écrit."
	_refresh()


func _finish_capture() -> void:
	if _capturing and _preferences != null:
		_preferences.end_chord_capture()
	_capturing = false
	_capture_device = -1
	_steps.clear()
	_capture_row.hide()
	_capture_button.text = CAPTURE_BUTTON_TEXT
	_action_choice.disabled = false
	_refresh()


# --- Clearing ----------------------------------------------------------------

func _on_clear_pressed() -> void:
	if _capturing or _preferences == null:
		return
	var action := _selected_action()
	var result := _preferences.clear_chord(action)
	if bool(result.get("ok", false)):
		_status.text = "Combo effacé." if bool(result.get("saved", true)) \
			else "Combo effacé, mais le fichier de préférences n’a pas pu être écrit."
		_conflict_action = &""
		_pending_steps.clear()
		_retry_button.hide()
		_refresh()
		changed.emit()
		return
	_status.text = "Suppression impossible : le fichier de préférences n’a pas pu être écrit."
	_refresh()


static func _is_escape(event: InputEventKey) -> bool:
	return event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE
