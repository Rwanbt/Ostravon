extends Button

var _quick: bool
var _index: int
var _payload: Callable
var _accept: Callable
var _drop: Callable
var _icon: TextureRect
var _name: Label
var _amount: Label
var _caption: Label


func configure(quick: bool, index: int, minimum: Vector2, payload: Callable, accept: Callable, drop: Callable) -> void:
	_quick = quick
	_index = index
	_payload = payload
	_accept = accept
	_drop = drop
	custom_minimum_size = minimum
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon.offset_left = 12
	_icon.offset_right = -12
	_icon.offset_top = 18 if quick else 7
	_icon.offset_bottom = -18
	_caption = _label(10, Color("a0b7bc"))
	_caption.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_caption.offset_left = 5
	_caption.offset_top = 3
	_amount = _label(11, Color.WHITE)
	_amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_amount.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_amount.offset_right = -5
	_amount.offset_top = 3
	_name = _label(11, Color("d5e0e3"))
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_name.offset_top = -18
	_name.offset_bottom = -2
	_name.offset_left = 3
	_name.offset_right = -3
	add_theme_stylebox_override("hover", surface(Color("263e45"), Color("9dd7cf"), 0))
	add_theme_stylebox_override("pressed", surface(Color("263e45"), Color("9dd7cf"), 0))
	add_theme_stylebox_override("focus", surface(Color.TRANSPARENT, Color("9dd7cf"), 0))


func present(texture: Texture2D, title: String, amount: String, caption: String, selected: bool) -> void:
	_icon.texture = texture
	_name.text = title
	_amount.text = amount
	_caption.text = caption
	# Avoid overprinting slot quantity over the quickbar heading.
	_amount.visible = caption.is_empty()
	tooltip_text = title + " " + amount if not title.is_empty() else ""
	var fill := Color("273d43") if selected else Color("14252c") if texture != null else Color("0c181e")
	add_theme_stylebox_override("normal", surface(fill, Color("9dd7cf") if selected else Color("3b535a"), 0))


func _get_drag_data(_position: Vector2) -> Variant:
	var data: Dictionary = _payload.call(_quick, _index)
	if data.is_empty():
		return null
	var preview := TextureRect.new()
	preview.texture = _icon.texture
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.custom_minimum_size = Vector2(56, 56)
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


static func surface(fill: Color, outline: Color, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, margin)
	return style
