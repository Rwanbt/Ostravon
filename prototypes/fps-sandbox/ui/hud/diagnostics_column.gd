extends VBoxContainer
## Shared left-hand F4 column. The entire column scales together only when
## needed to keep the panels clear of the default compass and bottom HUD.

const WIDTH := 288.0
const EDGE := 12.0
const BOTTOM_RESERVE := 112.0
const NARROW_WIDTH := 940.0
const NARROW_TOP := 84.0

var _layout_pending := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.x = WIDTH
	add_theme_constant_override(&"separation", 8)
	minimum_size_changed.connect(request_fit)
	get_viewport().size_changed.connect(request_fit)
	request_fit()


func request_fit() -> void:
	if not _layout_pending:
		_layout_pending = true
		_fit.call_deferred()


func _fit() -> void:
	_layout_pending = false
	if not is_inside_tree():
		return
	var viewport := get_viewport_rect().size
	var top := NARROW_TOP if viewport.x < NARROW_WIDTH else EDGE
	var available := maxf(1.0, viewport.y - top - BOTTOM_RESERVE)
	var minimum := get_combined_minimum_size()
	size = Vector2(WIDTH, minimum.y)
	position = Vector2(EDGE, top)
	var factor := minf(1.0, available / maxf(size.y, 1.0))
	factor = minf(factor, maxf(1.0, viewport.x - EDGE * 2.0) / WIDTH)
	scale = Vector2.ONE * factor
