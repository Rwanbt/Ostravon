extends ColorRect

# Drop target with two roles sharing one feedback machinery. The full-screen
# backdrop only reports whether the aimed placement is valid: it never accepts a
# drop, so releasing a drag outside the labelled zone can never move an item.
# The in-panel zone is the single place a drop is actually executed.

const Palette = preload("res://ui/inventory/inventory_theme.gd")
const HINT_TOP := 16.0
const HINT_HEIGHT := 24.0
const TARGET_HINT := "DÉPOSER AU SOL"
const BACKDROP_HINT := "GLISSER VERS LA ZONE DE DÉPÔT"
const BLOCKED_HINT := "DÉPÔT IMPOSSIBLE — viser un sol libre"

enum State { IDLE, POSSIBLE, IMPOSSIBLE, POINTER }
enum Role { BACKDROP, TARGET }

var _accept: Callable
var _drop: Callable
var _probe: Callable
var _hint: Label
var _state := State.IDLE
var _role := Role.BACKDROP


func configure(accept: Callable, drop: Callable, probe: Callable,
		role: Role = Role.BACKDROP) -> void:
	_accept = accept
	_drop = drop
	_probe = probe
	_role = role
	mouse_filter = Control.MOUSE_FILTER_STOP
	color = Palette.BACKDROP
	_hint = Label.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# A target announces itself; the backdrop only speaks while dragging.
	_hint.visible = _role == Role.TARGET
	_hint.add_theme_color_override("font_color", Palette.MUTED)
	if _role == Role.TARGET:
		_hint.text = TARGET_HINT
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
	if _role == Role.BACKDROP:
		# Feedback only: the release itself is refused, so nothing can be lost.
		_show(State.POINTER, BACKDROP_HINT)
		return false
	if _accept.call(data) and _probe.call(data):
		_show(State.POSSIBLE, TARGET_HINT)
		return true
	_show(State.IMPOSSIBLE, BLOCKED_HINT)
	return false


func _drop_data(_position: Vector2, data: Variant) -> void:
	_reset()
	_drop.call(data)


func _show(state: State, text: String) -> void:
	_state = state
	_hint.text = text
	_hint.visible = true
	match state:
		State.POSSIBLE:
			color = Palette.DROP_OK
			_hint.add_theme_color_override("font_color", Palette.ACCENT)
		State.IMPOSSIBLE:
			color = Palette.DROP_BLOCKED
			_hint.add_theme_color_override("font_color", Palette.WARN)
		_:
			color = Palette.BACKDROP
			_hint.add_theme_color_override("font_color", Palette.MUTED)


func _reset() -> void:
	_state = State.IDLE
	color = Palette.BACKDROP
	if _role == Role.TARGET:
		_hint.text = TARGET_HINT
		_hint.visible = true
		_hint.add_theme_color_override("font_color", Palette.MUTED)
	else:
		_hint.text = ""
		_hint.visible = false
