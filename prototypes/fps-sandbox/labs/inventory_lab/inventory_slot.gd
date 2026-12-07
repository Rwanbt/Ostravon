extends Button

var _lab: Control
var _quick: bool
var _index: int
var _consumed_button: int = 0


func configure(lab: Control, quick: bool, index: int) -> void:
	_lab = lab
	_quick = quick
	_index = index


func _get_drag_data(_position: Vector2) -> Variant:
	var data: Dictionary = _lab.call("drag_payload", _quick, _index)
	if data.is_empty():
		return null
	var preview := Label.new()
	preview.text = "%d pile(s)" % data["ids"].size() if data["ids"].size() > 1 else text
	set_drag_preview(preview)
	return data


func _can_drop_data(_position: Vector2, data: Variant) -> bool:
	return _lab.call("can_drop_slot", _quick, _index, data)


func _drop_data(_position: Vector2, data: Variant) -> void:
	_lab.call("drop_slot", _quick, _index, data)


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton:
		return
	if not event.pressed and event.button_index == _consumed_button:
		_consumed_button = 0
		accept_event()
		return
	if not event.pressed:
		return
	if event.is_action_pressed(&"inventory_context", false, true):
		_lab.call("open_slot_context", _quick, _index)
	elif not _quick and event.is_action_pressed(&"inventory_select_range", false, true):
		_lab.call("select_modified", _index, true)
	elif not _quick and event.is_action_pressed(&"inventory_select_toggle", false, true):
		_lab.call("select_modified", _index, false)
	else:
		var action_found := false
		for action: StringName in [&"inventory_select_all", &"inventory_clear_selection",
				&"inventory_split", &"inventory_move_here"]:
			if event.is_action_pressed(action, false, true):
				grab_focus()
				_lab.call("action_on_focus", action)
				action_found = true
				break
		if not action_found:
			return
	_consumed_button = event.button_index
	accept_event()
