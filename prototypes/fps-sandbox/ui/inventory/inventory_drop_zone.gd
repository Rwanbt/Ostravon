extends ColorRect

# Full-screen backdrop behind the panel. It is both the "outside the panel"
# drop target and the drag feedback surface: a subtle tint and a hint tell the
# player whether the aimed placement is valid before releasing the mouse.

const Palette = preload("res://ui/inventory/inventory_theme.gd")
const HINT_TOP := 16.0
const HINT_HEIGHT := 24.0

enum State { IDLE, POSSIBLE, IMPOSSIBLE }

var _accept: Callable
var _drop: Callable
var _probe: Callable
var _hint: Label
var _state := State.IDLE


func configure(accept: Callable, drop: Callable, probe: Callable) -> void:
	_accept = accept
	_drop = drop
	_probe = probe
	mouse_filter = Control.MOUSE_FILTER_STOP
	color = Palette.BACKDROP
	_hint = Label.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.visible = false
	add_child(_hint)
	# Full-width band: a bare label would stay at zero size and never paint.
	_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_hint.offset_top = HINT_TOP
	_hint.offset_bottom = HINT_TOP + HINT_HEIGHT


func _process(_delta: float) -> void:
	if _state == State.IDLE:
		return
	if not get_viewport().gui_is_dragging():
		_reset()
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered != self and (hovered == null or not is_ancestor_of(hovered)):
		_reset()


func _can_drop_data(_position: Vector2, data: Variant) -> bool:
	if _accept.call(data) and _probe.call(data):
		_show(State.POSSIBLE, "DÉPOSER AU SOL")
		return true
	_show(State.IMPOSSIBLE, "DÉPÔT IMPOSSIBLE — viser un sol libre")
	return false


func _drop_data(_position: Vector2, data: Variant) -> void:
	_reset()
	_drop.call(data)


func _show(state: State, text: String) -> void:
	_state = state
	_hint.text = text
	_hint.visible = true
	var ok := state == State.POSSIBLE
	color = Palette.DROP_OK if ok else Palette.DROP_BLOCKED
	_hint.add_theme_color_override("font_color", Palette.ACCENT if ok else Palette.WARN)


func _reset() -> void:
	_state = State.IDLE
	color = Palette.BACKDROP
	_hint.text = ""
	_hint.visible = false
