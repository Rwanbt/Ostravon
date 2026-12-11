class_name MaterialMapInspector
extends Window
## Pixel-scale inspection of the currently loaded map. No extra texture
## copy, filtering changes, or promotion of review-only materials.

const MAP_SHADER := preload("res://labs/material_lab/map_preview.gdshader")
const ZOOM_LEVELS := [1, 2, 4]
var _texture_view: TextureRect
var _info: Label
var _zoom: OptionButton
var _scroll: ScrollContainer
var _channel := 0
var _map_label := ""


func _ready() -> void:
	title = "Inspection des cartes PBR"
	min_size = Vector2i(300, 240)
	size = Vector2i(800, 600)
	close_requested.connect(close_inspection)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 12)
	add_child(margin)
	var layout := VBoxContainer.new()
	margin.add_child(layout)
	var toolbar := HBoxContainer.new()
	layout.add_child(toolbar)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(_info)
	_zoom = OptionButton.new()
	for factor: int in ZOOM_LEVELS:
		_zoom.add_item("%d×" % factor)
	_zoom.item_selected.connect(_set_zoom)
	toolbar.add_child(_zoom)
	var close := Button.new()
	close.text = "Fermer"
	close.pressed.connect(close_inspection)
	toolbar.add_child(close)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(_scroll)
	_texture_view = TextureRect.new()
	_texture_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_texture_view.stretch_mode = TextureRect.STRETCH_SCALE
	_texture_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_texture_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texture_view.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_texture_view.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var shader := ShaderMaterial.new()
	shader.shader = MAP_SHADER
	_texture_view.material = shader
	_scroll.add_child(_texture_view)


func inspect(texture: Texture2D, channel: int, map_label: String) -> void:
	_texture_view.texture = texture
	_channel = clampi(channel, 0, 4)
	_map_label = map_label
	var shader := _texture_view.material as ShaderMaterial
	shader.set_shader_parameter("channel", _channel)
	shader.set_shader_parameter("tile_count", 1.0)
	_zoom.select(0)
	_set_zoom(0)
	_scroll.scroll_horizontal = 0
	_scroll.scroll_vertical = 0


func close_inspection() -> void:
	hide()
	_texture_view.texture = null
	_texture_view.custom_minimum_size = Vector2.ZERO
	_texture_view.size = Vector2.ZERO


func _set_zoom(index: int) -> void:
	var factor: int = ZOOM_LEVELS[clampi(index, 0, ZOOM_LEVELS.size() - 1)]
	var texture := _texture_view.texture
	var dimensions := texture.get_size() if texture != null else Vector2.ZERO
	_texture_view.custom_minimum_size = dimensions * factor
	_texture_view.size = dimensions * factor
	_info.text = "%s — %d × %d px — %d×\nCarte chargée, sans accentuation" % [
		_map_label, int(dimensions.x), int(dimensions.y), factor]
