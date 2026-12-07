extends Node

const ACTIONS: Array[StringName] = [&"inventory_select_toggle", &"inventory_select_range",
	&"inventory_select_all", &"inventory_clear_selection", &"inventory_context",
	&"inventory_split", &"inventory_move_here"]
const LABELS: Array[String] = ["Sélection multiple", "Sélection par série", "Tout sélectionner",
	"Annuler la sélection", "Menu contextuel", "Diviser la pile", "Déplacer vers le focus"]

var _lab: Control
var _choices: OptionButton
var _message: Label
var _capture: StringName = &""


func configure(lab: Control, parent: VBoxContainer) -> void:
	_lab = lab
	_install_defaults()
	var row := HBoxContainer.new()
	parent.add_child(row)
	_choices = OptionButton.new()
	for label: String in LABELS:
		_choices.add_item(label)
	row.add_child(_choices)
	_choices.item_selected.connect(_show_binding)
	var rebind := Button.new()
	rebind.text = "Modifier la commande"
	rebind.pressed.connect(_start_capture)
	row.add_child(rebind)
	var restore := Button.new()
	restore.text = "Commandes par défaut"
	restore.pressed.connect(_restore)
	row.add_child(restore)
	_message = Label.new()
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(_message)
	_show_binding(0)


func _install_defaults() -> void:
	for action: StringName in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for event: InputEvent in _defaults(action):
			InputMap.action_add_event(action, event)


func _defaults(action: StringName) -> Array[InputEvent]:
	match action:
		&"inventory_select_toggle":
			return [_mouse(MOUSE_BUTTON_LEFT, true, false), _joy(JOY_BUTTON_X)]
		&"inventory_select_range":
			return [_mouse(MOUSE_BUTTON_LEFT, false, true)]
		&"inventory_select_all":
			return [_key(KEY_A, true)]
		&"inventory_clear_selection":
			return [_key(KEY_ESCAPE), _joy(JOY_BUTTON_B)]
		&"inventory_context":
			return [_mouse(MOUSE_BUTTON_RIGHT, false, false), _joy(JOY_BUTTON_Y)]
		&"inventory_split":
			return [_key(KEY_S), _joy(JOY_BUTTON_LEFT_SHOULDER)]
		&"inventory_move_here":
			return [_key(KEY_M), _joy(JOY_BUTTON_RIGHT_SHOULDER)]
	return []


func _key(code: Key, ctrl: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.ctrl_pressed = ctrl
	return event


func _mouse(code: MouseButton, ctrl: bool, shift: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = code
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	return event


func _joy(code: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = code
	event.device = -1
	return event


func _show_binding(index: int) -> void:
	var names: PackedStringArray = []
	for event: InputEvent in InputMap.action_get_events(ACTIONS[index]):
		names.append(event.as_text())
	_message.text = LABELS[index] + " : " + " / ".join(names)


func _start_capture() -> void:
	_capture = ACTIONS[_choices.selected]
	_message.text = "Appuyez sur une touche, une combinaison, un bouton souris ou manette."


func _restore() -> void:
	_capture = &""
	for action: StringName in ACTIONS:
		InputMap.action_erase_events(action)
		for event: InputEvent in _defaults(action):
			InputMap.action_add_event(action, event)
	_show_binding(_choices.selected)


# Preserve the binding for the other device family and reject inventory-local conflicts.
func rebind_action(action: StringName, event: InputEvent) -> bool:
	if not ACTIONS.has(action):
		return false
	if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
		return false
	# Plain left click is reserved for ordinary button activation and dragging.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.ctrl_pressed and not event.shift_pressed and not event.alt_pressed and not event.meta_pressed:
		return false
	# Built-in navigation and activation are not replaceable in this isolated lab.
	for reserved: StringName in [&"ui_accept", &"ui_focus_next", &"ui_focus_prev",
			&"ui_up", &"ui_down", &"ui_left", &"ui_right"]:
		if InputMap.has_action(reserved):
			for existing: InputEvent in InputMap.action_get_events(reserved):
				if event.is_match(existing, true):
					return false
	for other: StringName in ACTIONS:
		if other == action:
			continue
		for existing: InputEvent in InputMap.action_get_events(other):
			if event.is_match(existing, true):
				return false
	var is_joy := event is InputEventJoypadButton
	for previous: InputEvent in InputMap.action_get_events(action):
		if (previous is InputEventJoypadButton) == is_joy:
			InputMap.action_erase_event(action, previous)
	var binding: InputEvent = event.duplicate()
	binding.device = -1
	InputMap.action_add_event(action, binding)
	return true


func _input(event: InputEvent) -> void:
	if _capture == &"":
		return
	if not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey and event.keycode in [KEY_CTRL, KEY_SHIFT, KEY_ALT, KEY_META]:
		return
	if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()
	if rebind_action(_capture, event):
		_capture = &""
		_show_binding(_choices.selected)
	else:
		_message.text = "Commande réservée ou en conflit. Essayez une autre combinaison."


func _unhandled_input(event: InputEvent) -> void:
	if _capture != &"" or event is InputEventMouseButton:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	for action: StringName in ACTIONS:
		if event.is_action_pressed(action, false, true):
			_lab.call("action_on_focus", action)
			get_viewport().set_input_as_handled()
			return
