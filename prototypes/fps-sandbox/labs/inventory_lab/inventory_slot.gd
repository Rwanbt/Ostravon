extends Button

var _lab: Control
var _quick: bool
var _index: int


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
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_lab.call("open_slot_context", _quick, _index)
		accept_event()
