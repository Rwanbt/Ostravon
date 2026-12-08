extends ColorRect

# Full-screen backdrop that accepts bag drags. It sits under the centered
# panel, so "outside the panel" is exactly the area it covers.

var _accept: Callable
var _drop: Callable


func configure(accept: Callable, drop: Callable) -> void:
	_accept = accept
	_drop = drop
	mouse_filter = Control.MOUSE_FILTER_STOP


func _can_drop_data(_position: Vector2, data: Variant) -> bool:
	return _accept.call(data)


func _drop_data(_position: Vector2, data: Variant) -> void:
	_drop.call(data)
