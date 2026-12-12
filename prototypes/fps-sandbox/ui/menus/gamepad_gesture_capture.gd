class_name GamepadGestureCapture
extends PopupPanel

## Hover panel that assigns the single gamepad activation of one action.
##
## A gesture is THE assignment of its action: choosing Combo, Appui long or
## Double appui writes the gesture and clears the action's simple gamepad
## binding through PlayerPreferences, while "Non assignée" clears both. The
## panel is a PopupPanel anchored next to the row gesture button, so opening it
## never reflows the settings page, never moves its scroll position and never
## steals the keyboard focus. Hovering the gesture button opens it; leaving it
## closes the idle panel only, so a running capture survives a stray mouse move.
##
## Capture: the chosen mode starts at once. A combo saves itself once the two
## entries are captured, a long or double press saves its single source; B or
## Échap cancels without writing. Primitives and their glyphs stay owned by
## GamepadChords and GamepadGlyphs.

signal changed(action: StringName)
signal closed


## Forwards pad and keyboard events when the popup owns the input focus (some
## platforms still focus an embedded popup). The settings screen forwards the
## same events while the main window keeps the focus.
class InputRelay extends Control:
	var panel: GamepadGestureCapture

	func _input(event: InputEvent) -> void:
		if panel != null and panel.is_open() and panel.handle_input(event):
			get_viewport().set_input_as_handled()

const GESTURE_PANEL_WIDTH := 520
const GESTURE_PANEL_GAP := 6
const GESTURE_PANEL_MARGIN := 8
const HOVER_CLOSE_SECONDS := 0.12
const CHIP_GLYPH_SIZE := 20
const COMBO_STEPS := 2
const REMOVE_MODE := "remove"
const COMBO_LABEL := "Combo (2 appuis)"
const LONG_LABEL := "Appui long"
const DOUBLE_LABEL := "Double appui"
const REMOVE_LABEL := "Non assignée"
const CLOSE_LABEL := "Fermer"
const INSTRUCTIONS_COMBO := "Appuyez sur deux entrées, dans l'ordre. B ou Échap annule."
const INSTRUCTIONS_SINGLE := "Appuyez sur l'entrée à utiliser pour ce geste. B ou Échap annule."
const CANCELLED_TEXT := "Capture annulée : aucun geste n'a été écrit."
const REFUSED_TEXT := "Geste refusé : ce geste est déjà utilisé par une autre commande ou n'est pas valide."
const SAVE_FAILED_TEXT := "Enregistrement impossible : le fichier de préférences n'a pas pu être écrit."
const REMOVE_FAILED_TEXT := "Suppression impossible : le fichier de préférences n'a pas pu être écrit."
const IDLE_TEXT := "Aucun geste assigné. Choisissez Combo, Appui long ou Double appui."
const NO_GESTURE_TOOLTIP := "Geste : aucun. Combo, Appui long ou Double appui."

var _preferences: PlayerPreferences
var _glyphs: GamepadGlyphs
var _action_label: Callable
var _action: StringName = &""
var _origin: Control
var _content: MarginContainer
var _heading: Label
var _status: Label
var _chips: HBoxContainer
var _mode_buttons: Dictionary[String, Button] = {}
var _hover_timer: Timer
var _capturing := false
## True once the pad owns the chooser: focus lives on the command buttons.
var _focus_owned := false
var _focus_index := 0
## The press that opens the chooser is also dispatched to the popup viewport one
## frame later; commands stay inert until that duplicate has been consumed.
var _accept_frame := 0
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
	# Unfocusable keeps the pad, keyboard and page focus exactly where they are:
	# the panel is a pointer surface, not a modal.
	unfocusable = true
	exclusive = false
	transient = true
	add_theme_stylebox_override("panel", _panel_style())
	var relay := InputRelay.new()
	relay.name = "GestureInputRelay"
	relay.panel = self
	relay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	relay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(relay)
	_content = MarginContainer.new()
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		_content.add_theme_constant_override("margin_%s" % _side_name(side), 12)
	add_child(_content)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_content.add_child(box)
	_heading = Label.new()
	_heading.custom_minimum_size.y = 26
	_heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_heading.theme_type_variation = &"AccentLabel"
	box.add_child(_heading)
	box.add_child(HSeparator.new())
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# A fixed text width makes the panel height independent of the container
	# layout it is measured in: an autowrap label measured at width 0 reports an
	# absurd minimum height and would place the popup off screen.
	_status.custom_minimum_size.x = GESTURE_PANEL_WIDTH - 40
	_status.theme_type_variation = &"AccentLabel"
	box.add_child(_status)
	_chips = HBoxContainer.new()
	_chips.name = "GestureChips"
	_chips.add_theme_constant_override("separation", 6)
	box.add_child(_chips)
	var options := HBoxContainer.new()
	options.name = "GestureModes"
	options.add_theme_constant_override("separation", 6)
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
		button.focus_entered.connect(_on_command_focused.bind(String(entry[0])))
		options.add_child(button)
		_mode_buttons[String(entry[0])] = button
	box.add_child(options)
	var close_row := HBoxContainer.new()
	close_row.alignment = BoxContainer.ALIGNMENT_END
	var close_button := Button.new()
	close_button.name = "CloseGestureCapture"
	close_button.text = CLOSE_LABEL
	close_button.theme_type_variation = &"GhostButton"
	close_button.pressed.connect(close)
	close_row.add_child(close_button)
	box.add_child(close_row)
	_hover_timer = Timer.new()
	_hover_timer.one_shot = true
	_hover_timer.wait_time = HOVER_CLOSE_SECONDS
	_hover_timer.timeout.connect(_on_hover_timeout)
	add_child(_hover_timer)
	mouse_entered.connect(hover_enter)
	mouse_exited.connect(hover_leave)


static func _side_name(side: int) -> String:
	match side:
		SIDE_LEFT: return "left"
		SIDE_TOP: return "top"
		SIDE_RIGHT: return "right"
	return "bottom"


static func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("191e21")
	style.border_color = Color("41484b")
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	return style


# --- Opening and closing -----------------------------------------------------

func is_open() -> bool:
	return visible


func is_capturing() -> bool:
	return _capturing


func action() -> StringName:
	return _action


## Hovering the row gesture button opens the panel without touching its focus.
## Once the pad owns the chooser, hovering another row never steals it.
func hover_open(action: StringName, origin: Control) -> void:
	if _capturing or _focus_owned:
		return
	open(action, origin)


func hover_enter() -> void:
	if _hover_timer != null:
		_hover_timer.stop()


## Leaving the button or the panel closes an idle, pointer-owned panel; a
## running capture or a pad-owned chooser is never closed by a mouse move.
func hover_leave() -> void:
	if _capturing or _focus_owned or _hover_timer == null:
		return
	_hover_timer.start()


func _on_hover_timeout() -> void:
	if not _capturing and not _focus_owned:
		close()


## Pressing the row gesture button (Enter or pad A) opens the chooser and gives
## it the focus on its first command. Hover opens it without taking focus.
func open(action: StringName, origin: Control, take_focus := false) -> void:
	if _preferences == null:
		return
	if visible and _action == action:
		_refresh()
		if take_focus and not _focus_owned:
			_accept_frame = maxi(_accept_frame, Engine.get_process_frames() + 2)
			_take_focus_deferred()
		return
	if _capturing:
		_finish_capture()
	_focus_owned = false
	_focus_index = 0
	_accept_frame = maxi(_accept_frame,
		Engine.get_process_frames() + (2 if take_focus else 0))
	unfocusable = true
	_action = action
	_origin = origin
	_steps.clear()
	_mode = ""
	_capture_device = -1
	_heading.text = "Geste · %s" % _label(action)
	_status.text = _idle_text()
	_refresh()
	_hover_timer.stop()
	_place(origin)
	show()
	if take_focus:
		_take_focus_deferred()


## The press that opens the chooser is also dispatched to the popup viewport one
## frame later, so the focus moves in once that duplicate has been consumed.
func _take_focus_deferred() -> void:
	unfocusable = false
	await get_tree().process_frame
	if visible and _action != &"":
		_take_focus()


## Hands the focus to the first command: a pad press while the hover chooser is
## open moves into it instead of being ignored.
func _take_focus() -> void:
	_focus_owned = true
	_accept_frame = maxi(_accept_frame, Engine.get_process_frames())
	_grab_command(_focus_index)
	_focus_index = clampi(_focus_index, 0, _commands().size() - 1)
	_grab_command(_focus_index)


func _commands() -> Array[String]:
	return [PlayerPreferences.GESTURE_KIND_COMBO, PlayerPreferences.GESTURE_KIND_LONG,
		PlayerPreferences.GESTURE_KIND_DOUBLE, REMOVE_MODE]


func _grab_command(index: int) -> void:
	var commands := _commands()
	var button: Button = _mode_buttons.get(commands[clampi(index, 0, commands.size() - 1)])
	if button != null:
		button.grab_focus()


func _on_command_focused(mode: String) -> void:
	var index := _commands().find(mode)
	if index >= 0:
		_focus_index = index
		_focus_owned = true


## Left/up moves to the previous command, right/down to the next one; the ends
## clamp like the rest of the settings focus graph.
func _move_focus(direction: int) -> void:
	if not _focus_owned:
		_take_focus()
		return
	_focus_index = clampi(_focus_index + direction, 0, _commands().size() - 1)
	_grab_command(_focus_index)


func _activate_focused() -> void:
	# A pointer or a test may have moved the focus without going through
	# _move_focus, so the real focus owner wins over the cached index.
	var focus := gui_get_focus_owner()
	for mode in _commands():
		if _mode_buttons[mode] == focus:
			_on_mode_pressed(mode)
			return
	_on_mode_pressed(_commands()[clampi(_focus_index, 0, _commands().size() - 1)])


## Hides the panel without writing anything. Focus returns to the row gesture
## button only when the pad owned the chooser; a hover close leaves it alone.
func close() -> void:
	_close(_focus_owned)


func _close(restore_focus: bool) -> void:
	if _capturing:
		_finish_capture()
	var origin := _origin
	_steps.clear()
	_mode = ""
	_action = &""
	_status.text = ""
	_focus_owned = false
	_focus_index = 0
	unfocusable = true
	_origin = null
	if _hover_timer != null:
		_hover_timer.stop()
	hide()
	closed.emit()
	if restore_focus and is_instance_valid(origin) and origin.is_visible_in_tree():
		origin.grab_focus()


func refresh_glyphs() -> void:
	_refresh()


func _place(origin: Control) -> void:
	if origin == null or not is_instance_valid(origin):
		return
	var minimum := _content.get_combined_minimum_size()
	var screen := get_tree().root.get_visible_rect()
	var maximum_width := maxi(int(screen.size.x) - GESTURE_PANEL_MARGIN * 2, 1)
	var panel_size := Vector2i(
		clampi(maxi(GESTURE_PANEL_WIDTH, ceili(minimum.x)), 1, maximum_width),
		maxi(ceili(minimum.y), 1))
	var origin_position := origin.get_screen_position()
	var target := Vector2(origin_position.x,
		origin_position.y + origin.size.y + GESTURE_PANEL_GAP)
	target.x = clampf(target.x, screen.position.x + GESTURE_PANEL_MARGIN,
		maxf(screen.position.x + GESTURE_PANEL_MARGIN,
			screen.end.x - panel_size.x - GESTURE_PANEL_MARGIN))
	if target.y + panel_size.y > screen.end.y - GESTURE_PANEL_MARGIN:
		target.y = origin_position.y - panel_size.y - GESTURE_PANEL_GAP
	target.y = clampf(target.y, screen.position.y + GESTURE_PANEL_MARGIN,
		maxf(screen.position.y + GESTURE_PANEL_MARGIN,
			screen.end.y - panel_size.y - GESTURE_PANEL_MARGIN))
	size = panel_size
	position = Vector2i(target)


# --- Capture -----------------------------------------------------------------

func _on_mode_pressed(mode: String) -> void:
	if _capturing or _preferences == null or Engine.get_process_frames() < _accept_frame:
		return
	if mode == REMOVE_MODE:
		_unassign_action()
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
	_hover_timer.stop()
	_preferences.begin_chord_capture()
	_status.text = INSTRUCTIONS_COMBO if mode == PlayerPreferences.GESTURE_KIND_COMBO \
		else INSTRUCTIONS_SINGLE
	_refresh()


## Called by the settings screen (or the popup relay while it owns the focus)
## for every event when the panel is open. Returns true when the panel consumed
## the event. While a capture runs every pad entry is the primitive, so the
## navigation never eats it; B still cancels.
func handle_input(event: InputEvent) -> bool:
	if not visible:
		return false
	if event is InputEventKey:
		if event.pressed and not event.echo and _is_escape(event):
			cancel_capture()
			return true
		if _focus_owned and event.pressed and not event.echo \
				and event.is_action_pressed(&"ui_accept"):
			_activate_focused()
			return true
		return false
	if event is InputEventJoypadButton:
		if not event.pressed:
			return false
		if event.button_index == JOY_BUTTON_B:
			cancel_capture()
			return true
		if _capturing:
			_append_event(event)
			return true
		if _focus_owned and event.is_action_pressed(&"ui_accept"):
			_activate_focused()
			return true
		var direction := _direction(event)
		if direction != 0:
			_move_focus(direction)
			return true
		return false
	if event is InputEventJoypadMotion:
		if _capturing:
			_append_event(event)
			return true
		var direction := _direction(event)
		if direction != 0:
			_move_focus(direction)
			return true
		return false
	return false


## Left/up is previous, right/down is next, matching the four commands in order.
static func _direction(event: InputEvent) -> int:
	if event.is_action_pressed(&"ui_left") or event.is_action_pressed(&"ui_up"):
		return -1
	if event.is_action_pressed(&"ui_right") or event.is_action_pressed(&"ui_down"):
		return 1
	return 0


## Cancel closes the panel and writes nothing; it is also the way out of an idle
## panel for the pad and the keyboard.
func cancel_capture() -> void:
	if _capturing:
		_finish_capture()
	close()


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
		_status.text = "Ce geste a déjà son entrée. B ou Échap annule."
		return
	_steps.append(primitive)
	if _mode == PlayerPreferences.GESTURE_KIND_COMBO:
		if _steps.size() >= COMBO_STEPS:
			_save_gesture(_gesture_from_steps())
		else:
			_status.text = "Première entrée : %s. Appuyez sur le déclencheur." % _steps_text()
			_refresh()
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
	_refresh()


func _unassign_action() -> void:
	if _preferences == null:
		return
	var result := _preferences.unassign(_action)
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


## The assignment text of the row: "LB → A", "Y · appui long", "Y · double".
static func row_text(gesture: Dictionary) -> String:
	match String(gesture.get("kind", "")):
		PlayerPreferences.GESTURE_KIND_COMBO:
			var sequence: Array = gesture.get("sequence", [])
			var parts := PackedStringArray()
			for primitive in sequence:
				parts.append(row_label(primitive))
			return " → ".join(parts)
		PlayerPreferences.GESTURE_KIND_LONG:
			return "%s · appui long" % row_label(gesture.get("source", {}))
		PlayerPreferences.GESTURE_KIND_DOUBLE:
			return "%s · double" % row_label(gesture.get("source", {}))
	return ""


## Primitive text without the keyboard-layout alias, so a row stays compact.
static func row_label(primitive: Variant) -> String:
	var event := InputBindings.from_data(primitive)
	if event == null:
		return GamepadChords.format_primitive(primitive)
	return InputBindings.describe(event).get_slice(" / ", 0)


## First primitive that the assignment glyph should show.
static func source_primitive(gesture: Dictionary) -> Dictionary:
	match String(gesture.get("kind", "")):
		PlayerPreferences.GESTURE_KIND_COMBO:
			var sequence: Array = gesture.get("sequence", [])
			return (sequence[0] as Dictionary).duplicate(true) if not sequence.is_empty() else {}
		PlayerPreferences.GESTURE_KIND_LONG, PlayerPreferences.GESTURE_KIND_DOUBLE:
			var source: Variant = gesture.get("source", {})
			return (source as Dictionary).duplicate(true) if source is Dictionary else {}
	return {}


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
