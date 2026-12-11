extends CanvasLayer

# Compact in-game quick access strip, bottom center: the weapon block keeps the
# bottom-right corner, so the two can never collide. Presentation only: it
# mirrors the quickbar references owned by the inventory overlay and never
# mutates them.

const Palette = preload("res://ui/inventory/inventory_theme.gd")
const QUICK_COUNT := 6
# The Obsidian Meridian ENDURANCE panel owns the bottom-centre band (24 px
# margin, ~18 px once scaled). Both are bottom anchored with fixed pixel
# heights, so this lift clears the panel at every window size while keeping
# the strip centred: it only moves the bottom margin, never the slot sizes.
const BOTTOM_LIFT := 32

var _pause: PauseMenu
var _quantities: Array[String] = []
var _icons_by_slot: Array[Texture2D] = []
var _slots: Array[Panel] = []
var _captions: Array[Label] = []
var _active := -1
var _suspended := false


func setup(pause: PauseMenu) -> void:
	_pause = pause


func _ready() -> void:
	layer = 9
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", Palette.HUD_MARGIN)
	margin.add_theme_constant_override("margin_right", Palette.HUD_MARGIN)
	margin.add_theme_constant_override("margin_bottom", Palette.HUD_MARGIN + BOTTOM_LIFT)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_theme_constant_override("separation", 5)
	margin.add_child(row)
	for index in range(QUICK_COUNT):
		var slot := Panel.new()
		slot.custom_minimum_size = Palette.HUD_SIZE
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(slot)
		_slots.append(slot)
		_add_number(slot, index + 1)
		_icons_by_slot.append(null)
		_quantities.append("")
	_paint()


func show_entry(index: int, texture: Texture2D, quantity: String) -> void:
	if index < 0 or index >= QUICK_COUNT:
		return
	_icons_by_slot[index] = texture
	_quantities[index] = quantity
	_paint()


# -1 means no cell is active, which is the case while no weapon is carried.
func set_active(index: int) -> void:
	_active = index
	_paint()


func set_suspended(suspended: bool) -> void:
	_suspended = suspended


func _process(_delta: float) -> void:
	visible = not _suspended and not (_pause != null and _pause.is_open())


func set_caption(index: int, caption: String) -> void:
	_captions[index].text = caption


func _add_number(slot: Panel, number: int) -> void:
	var label := Label.new()
	label.text = str(number)
	_captions.append(label)
	label.add_theme_font_size_override("font_size", 9)
	label.add_theme_color_override("font_color", Palette.MUTED)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	label.offset_left = 4
	label.offset_top = 1


func _paint() -> void:
	for index in range(_slots.size()):
		var slot := _slots[index]
		var active := index == _active
		var fill := Palette.SURFACE_ACTIVE if active else Palette.SURFACE
		slot.add_theme_stylebox_override("panel", Palette.surface(
			Color(fill.r, fill.g, fill.b, 0.78 if active else 0.45),
			Palette.ACCENT if active else Palette.BORDER, Palette.RADIUS, 2 if active else 1))
		_paint_content(slot, index)


func _paint_content(slot: Panel, index: int) -> void:
	var texture := _icons_by_slot[index]
	var icon := slot.get_node_or_null("icon") as TextureRect
	if icon == null:
		icon = TextureRect.new()
		icon.name = "icon"
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(icon)
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 10
		icon.offset_right = -10
		icon.offset_top = 8
		icon.offset_bottom = -9
	icon.texture = texture
	icon.modulate.a = 1.0 if texture != null else 0.0
	var quantity := slot.get_node_or_null("quantity") as Label
	if quantity == null:
		quantity = Label.new()
		quantity.name = "quantity"
		quantity.add_theme_font_size_override("font_size", 9)
		quantity.add_theme_color_override("font_color", Palette.TEXT)
		quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		quantity.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(quantity)
		quantity.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		quantity.offset_right = -4
		quantity.offset_bottom = -1
	quantity.text = _quantities[index]
