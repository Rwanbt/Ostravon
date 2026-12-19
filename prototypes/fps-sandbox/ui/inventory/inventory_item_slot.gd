extends Button

# Inventory slot: silhouette only, number badge and quantity. The item name stays
# in the tooltip so the grid itself reads as a picture instead of a table.

const Palette = preload("res://ui/inventory/inventory_theme.gd")

var _quick: bool
var _index: int
var _payload: Callable
var _accept: Callable
var _drop: Callable
var _clear: Callable
var _icon: TextureRect
var _amount: Label
var _caption: Label
var _count: Label
var _position: Label


func configure(quick: bool, index: int, minimum: Vector2, payload: Callable, accept: Callable, drop: Callable,
		clear: Callable = Callable()) -> void:
	_quick = quick
	_index = index
	_payload = payload
	_accept = accept
	_drop = drop
	_clear = clear
	custom_minimum_size = minimum
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon.offset_left = 14
	_icon.offset_right = -14
	_icon.offset_top = 14
	_icon.offset_bottom = -14
	_caption = _label(10, Palette.MUTED)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_caption.offset_left = 6
	_caption.offset_top = 3
	_amount = _label(11, Palette.TEXT)
	_amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_amount.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_amount.offset_right = -6
	_amount.offset_bottom = -3
	_count = _label(9, Palette.ACCENT)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_count.offset_right = -5
	_count.offset_top = 3
	_position = _label(8, Palette.MUTED)
	_position.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_position.offset_left = 5
	_position.offset_bottom = -3
	add_theme_stylebox_override("hover", Palette.surface(Palette.SURFACE_ACTIVE, Palette.BORDER))
	add_theme_stylebox_override("pressed", Palette.surface(Palette.SURFACE_ACTIVE, Palette.ACCENT))
	add_theme_stylebox_override("focus", Palette.surface(Color.TRANSPARENT, Palette.ACCENT))


func _gui_input(event: InputEvent) -> void:
	if not _quick or not _clear.is_valid():
		return
	if event is InputEventMouseButton and event.pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		_clear.call(_index, Input.is_key_pressed(KEY_SHIFT))
		accept_event()


func present(texture: Texture2D, title: String, amount: String, caption: String, selected: bool,
		count: int = 0, position: int = 0, details: String = "") -> void:
	_icon.texture = texture
	_amount.text = amount
	_caption.text = caption
	_count.text = str(count) if count > 1 else ""
	_position.text = "%d/%d" % [position, count] if count > 1 and position > 0 else ""
	var outline := Palette.ACCENT if selected else Palette.BORDER
	var fill := Palette.SURFACE_ACTIVE if selected else Palette.SURFACE if texture != null else Palette.SURFACE_EMPTY
	add_theme_stylebox_override("normal", Palette.surface(fill, outline, Palette.RADIUS, 2 if selected else 1))
	var tooltip := "" if title.is_empty() else (title + "  " + amount).strip_edges()
	if not details.is_empty():
		tooltip = (tooltip + "  ·  " + details).strip_edges()
	tooltip_text = tooltip


func _get_drag_data(_position: Vector2) -> Variant:
	var data: Dictionary = _payload.call(_quick, _index)
	if data.is_empty():
		return null
	var preview := TextureRect.new()
	preview.texture = _icon.texture
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.custom_minimum_size = Vector2(52, 52)
	set_drag_preview(preview)
	return data


func _can_drop_data(_position: Vector2, data: Variant) -> bool:
	return _accept.call(_quick, _index, data)


func _drop_data(_position: Vector2, data: Variant) -> void:
	_drop.call(_quick, _index, data)


func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	add_child(label)
	return label
