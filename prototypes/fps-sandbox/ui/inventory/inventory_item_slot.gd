extends Button

# Inventory slot: silhouette only, number badge and quantity. The item name stays
# in the tooltip so the grid itself reads as a picture instead of a table.

const Palette = preload("res://ui/inventory/inventory_theme.gd")

var _quick: bool
var _index: int
var _payload: Callable
var _accept: Callable
var _drop: Callable
var _icon: TextureRect
var _amount: Label
var _caption: Label


func configure(quick: bool, index: int, minimum: Vector2, payload: Callable, accept: Callable, drop: Callable) -> void:
	_quick = quick
	_index = index
	_payload = payload
	_accept = accept
	_drop = drop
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
	add_theme_stylebox_override("hover", Palette.surface(Palette.SURFACE_ACTIVE, Palette.BORDER))
	add_theme_stylebox_override("pressed", Palette.surface(Palette.SURFACE_ACTIVE, Palette.ACCENT))
	add_theme_stylebox_override("focus", Palette.surface(Color.TRANSPARENT, Palette.ACCENT))


func present(texture: Texture2D, title: String, amount: String, caption: String, selected: bool) -> void:
	_icon.texture = texture
	_amount.text = amount
	_caption.text = caption
	var outline := Palette.ACCENT if selected else Palette.BORDER
	var fill := Palette.SURFACE_ACTIVE if selected else Palette.SURFACE if texture != null else Palette.SURFACE_EMPTY
	add_theme_stylebox_override("normal", Palette.surface(fill, outline, Palette.RADIUS, 2 if selected else 1))
	tooltip_text = "" if title.is_empty() else (title + "  " + amount).strip_edges()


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
