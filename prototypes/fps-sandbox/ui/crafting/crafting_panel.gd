class_name CraftingPanel
extends CanvasLayer

# Visual crafting interface for the primitive loop. It owns presentation only:
# validation and mutation stay in CraftTransaction, reached through the two
# callables the session supplies. It reuses the inventory palette and icon
# provider so the panel already reads as part of the bag UI.
#
# K is a temporary host: F8 is Godot's stop-scene shortcut and kills the game
# window during a real recipe. The whole control tree lives in content_root(),
# which the inventory overlay can reparent later without touching this file.

const Craft = preload("res://systems/crafting/craft_transaction.gd")
const Recipes = preload("res://systems/crafting/recipe_catalog.gd")
const Palette = preload("res://ui/inventory/inventory_theme.gd")
const Icons = preload("res://ui/inventory/inventory_icon.gd")

const ACTION: StringName = &"toggle_crafting"
const TITLE := "FABRICATION"
const HINT := "K ou Échap pour fermer — clic pour choisir une recette."
const PANEL_SIZE := Vector2(1000, 640)
const LIST_WIDTH := 356
const CARD_ICON := 34
const INGREDIENT_ICON := Vector2(40, 40)
const RESULT_ICON := Vector2(94, 94)
const MAX_QUANTITY := 9
const REFRESH_SECONDS := 0.25
const CARD_BY_ID := "card_%s"

var _controls: LocalFpsInput
var _pause: PauseMenu
var _world: Node3D
var _catalog: ItemCatalog
var _recipes: Recipes
var _bag: InventoryContainer
var _craft_handler := Callable()
var _can_handler := Callable()
var _station_handler := Callable()
var _icons := Icons.new()

var _root: Control
var _list: VBoxContainer
var _cards: Dictionary[String, Button] = {}
var _result_icon: TextureRect
var _detail_name: Label
var _detail_station: Label
var _detail_note: Label
var _ingredients: VBoxContainer
var _quantity: SpinBox
var _craft: Button
var _status: Label
var _selected := ""
var _open := false
var _refresh_left := 0.0
## Keeps a craft outcome readable for a moment instead of letting the periodic
## availability refresh overwrite it on the next tick.
var _status_hold := 0.0

## Batch state: one recipe, the units left and the current unit timer.
var _pending: Dictionary = {}
var _pending_left := 0.0
var _pending_remaining := 0
var _made := 0


func configure(controls: LocalFpsInput, pause: PauseMenu, world: Node3D,
		catalog: ItemCatalog, recipes: Recipes, bag: InventoryContainer,
		craft_handler: Callable, can_handler: Callable,
		station_handler: Callable = Callable()) -> Error:
	if controls == null or catalog == null or recipes == null or bag == null \
			or not craft_handler.is_valid() or not can_handler.is_valid():
		return ERR_INVALID_PARAMETER
	_controls = controls
	_pause = pause
	_world = world
	_catalog = catalog
	_recipes = recipes
	_bag = bag
	_craft_handler = craft_handler
	_can_handler = can_handler
	_station_handler = station_handler
	layer = 16
	_ensure_action()
	_build()
	_build_cards()
	_root.hide()
	return OK


func is_open() -> bool:
	return _open


## Host for a future move into the inventory overlay: the same control tree,
## without its CanvasLayer parent.
func content_root() -> Control:
	return _root


func open() -> void:
	if _open or _controls == null:
		return
	if not _controls.is_captured() or _is_pause_open():
		return
	_open = true
	_root.show()
	_controls.set_suspended(true)
	_controls.set_capture(false)
	_set_world_active(false)
	_status_hold = 0.0
	if _selected.is_empty():
		_selected = _first_recipe_id()
	_refresh()
	_craft.grab_focus()


func close() -> void:
	if not _open:
		return
	_open = false
	_pending = {}
	_root.hide()
	_set_world_active(true)
	var viewport := get_viewport()
	if viewport != null:
		viewport.gui_release_focus()
	# A pause opened under the panel owns the suspension now; it restores the
	# controls itself when it closes, so restoring here would capture twice.
	if _is_pause_open() or _controls == null:
		return
	_controls.set_suspended(false)
	_controls.set_capture(true)


func _exit_tree() -> void:
	if _open:
		close()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(ACTION, false, true):
		if _open:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
		return
	if _open and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _open:
		return
	if _is_pause_open():
		close()
		return
	_advance_batch(delta)
	_status_hold = maxf(0.0, _status_hold - delta)
	_refresh_left = maxf(0.0, _refresh_left - delta)
	if _refresh_left <= 0.0:
		_refresh_left = REFRESH_SECONDS
		_refresh_details()
		_refresh_cards()


func _advance_batch(delta: float) -> void:
	if _pending.is_empty():
		return
	_pending_left = maxf(0.0, _pending_left - delta)
	if _pending_left > 0.0:
		_status.text = "%s… %.1f s" % [_batch_title(), _pending_left]
		return
	_commit_unit()


func _commit_unit() -> void:
	var recipe_id := str(_pending["id"])
	var outcome := int(_craft_handler.call(recipe_id))
	if outcome != Craft.Result.ACCEPTED:
		_finish_batch(_outcome_text(outcome))
		return
	_made += 1
	_pending_remaining -= 1
	if _pending_remaining > 0 and bool(_can_handler.call(recipe_id)):
		_pending_left = maxf(0.0, float(_pending.get("seconds", 0.0)))
		if _pending_left <= 0.0:
			_commit_unit()
		return
	_finish_batch("" if _made <= 0 else "%d objet(s) fabriqué(s)." % _made)


func _finish_batch(message: String) -> void:
	_pending = {}
	_pending_remaining = 0
	_status.text = message if not message.is_empty() else "Aucun objet fabriqué."
	_status_hold = 2.5
	_refresh_details()
	_refresh_cards()


func _batch_title() -> String:
	if _pending_remaining <= 1:
		return "Fabrication de %s" % str(_pending["display_name"]).to_lower()
	return "Fabrication ×%d — %s" % [_pending_remaining, str(_pending["display_name"]).to_lower()]


func _on_craft_pressed() -> void:
	if not _pending.is_empty() or _selected.is_empty():
		return
	var entry := _recipes.recipe(_selected)
	if entry.is_empty() or not bool(_can_handler.call(_selected)):
		_status.text = _state_text(entry)
		return
	_made = 0
	_pending = entry
	_pending_remaining = maxi(1, int(_quantity.value))
	_pending_left = maxf(0.0, float(entry.get("seconds", 0.0)))
	if _pending_left <= 0.0:
		_commit_unit()
		return
	_status.text = "%s… %.1f s" % [_batch_title(), _pending_left]
	_refresh_details()
	_refresh_cards()


func _on_card_pressed(recipe_id: String) -> void:
	_selected = recipe_id
	_status.text = ""
	_status_hold = 0.0
	for id: String in _cards:
		_cards[id].button_pressed = id == recipe_id
	_refresh()


func _build_cards() -> void:
	for entry: Dictionary in _recipes.all():
		var id := str(entry["id"])
		var card := Button.new()
		card.name = CARD_BY_ID % id
		card.toggle_mode = true
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.custom_minimum_size = Vector2(0, 62)
		card.add_theme_font_size_override("font_size", 14)
		card.add_theme_constant_override("icon_max_width", CARD_ICON)
		card.expand_icon = false
		card.pressed.connect(_on_card_pressed.bind(id))
		_list.add_child(card)
		_cards[id] = card


func _refresh_cards() -> void:
	for entry: Dictionary in _recipes.all():
		var id := str(entry["id"])
		var card: Button = _cards.get(id)
		if card == null:
			continue
		var status := _state_text(entry)
		card.text = "%s\n%s" % [str(entry["display_name"]).to_upper(), status]
		card.icon = _icons.texture(str(entry["result"]["item_id"]))
		var station_open := _station_open(str(entry["station"]))
		var available := station_open and bool(_can_handler.call(id))
		var color := Palette.TEXT if available else (
			Palette.WARN if station_open else Palette.MUTED)
		card.add_theme_color_override("font_color", color)
		card.tooltip_text = _ingredients_summary(entry)
		card.button_pressed = id == _selected


func _refresh() -> void:
	_refresh_cards()
	_refresh_details()


func _refresh_details() -> void:
	var entry := _recipes.recipe(_selected)
	if entry.is_empty():
		return
	var result_id := str(entry["result"]["item_id"])
	var result_name := str(_catalog.definition(result_id).get("display_name", result_id))
	_result_icon.texture = _icons.texture(result_id)
	_detail_name.text = result_name
	_detail_station.text = _station_text(str(entry["station"]))
	_detail_note.text = "Durée %.1f s · %s" % [float(entry.get("seconds", 0.0)),
		_ingredients_summary(entry)]
	for child: Node in _ingredients.get_children():
		child.queue_free()
	var missing := false
	var batch := maxi(1, int(_quantity.value))
	for raw: Variant in entry["ingredients"]:
		var ingredient: Dictionary = raw
		var item_id := str(ingredient["item_id"])
		var required := int(ingredient["quantity"]) * batch
		var owned := _owned(item_id)
		var enough := owned >= required
		missing = missing or not enough
		_ingredients.add_child(_ingredient_row(item_id, owned, required, enough))
	_quantity.editable = _pending.is_empty()
	_craft.disabled = not _pending.is_empty() or missing \
		or not _station_open(str(entry["station"])) \
		or not bool(_can_handler.call(_selected))
	if _pending.is_empty() and _status_hold <= 0.0:
		_status.text = "Ingrédients manquants." if missing else "Prêt à fabriquer."


func _ingredient_row(item_id: String, owned: int, required: int, enough: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(_icon_frame(_icons.texture(item_id), INGREDIENT_ICON))
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 0)
	row.add_child(column)
	var name_label := Label.new()
	name_label.text = str(_catalog.definition(item_id).get("display_name", item_id))
	name_label.add_theme_font_size_override("font_size", 14)
	column.add_child(name_label)
	var count := Label.new()
	count.text = "%d / %d" % [owned, required]
	if not enough:
		count.text += "  · manque %d" % (required - owned)
	count.add_theme_font_size_override("font_size", 13)
	count.add_theme_color_override("font_color", Palette.TEXT if enough else Palette.WARN)
	column.add_child(count)
	return row


func _icon_frame(texture: Texture2D, size: Vector2) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = size
	frame.add_theme_stylebox_override("panel",
		Palette.surface(Palette.SURFACE_EMPTY, Palette.BORDER))
	var icon := TextureRect.new()
	icon.texture = texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(icon)
	return frame


func _station_open(station: String) -> bool:
	if station == Recipes.STATION_HANDS:
		return true
	return _station_handler.is_valid() and bool(_station_handler.call(station))


func _state_text(entry: Dictionary) -> String:
	if not _station_open(str(entry["station"])):
		return "Établi requis"
	if not bool(_can_handler.call(str(entry["id"]))):
		return "Ingrédients manquants"
	return "Disponible"


func _ingredients_summary(entry: Dictionary) -> String:
	var parts: Array[String] = []
	for raw: Variant in entry["ingredients"]:
		var ingredient: Dictionary = raw
		var item_id := str(ingredient["item_id"])
		var name := str(_catalog.definition(item_id).get("display_name", item_id)).to_lower()
		parts.append("%d %s" % [int(ingredient["quantity"]), name])
	var result: Dictionary = entry["result"]
	var result_name := str(_catalog.definition(str(result["item_id"])).get("display_name",
		result["item_id"])).to_lower()
	return "%s → %d %s" % [" + ".join(parts), int(result["quantity"]), result_name]


func _station_text(station: String) -> String:
	if station == Recipes.STATION_BENCH:
		if _station_open(station):
			return "Poste requis : établi rudimentaire — à proximité"
		return "Poste requis : établi rudimentaire — à poser près de vous"
	return "Poste requis : mains nues"


func _outcome_text(outcome: int) -> String:
	match outcome:
		Craft.Result.WRONG_STATION:
			return "Un établi est requis."
		Craft.Result.MISSING_INGREDIENTS:
			return "Ingrédients manquants."
		Craft.Result.NO_SPACE:
			return "Plus de place dans le sac."
		Craft.Result.TOO_HEAVY:
			return "Charge maximale dépassée."
		_:
			return "Fabrication impossible."


func _owned(item_id: String) -> int:
	var total := 0
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if str(stack.get("item_id", "")) == item_id:
			total += int(stack["quantity"])
	return total


func _first_recipe_id() -> String:
	for entry: Dictionary in _recipes.all():
		if str(entry["station"]) == Recipes.STATION_HANDS:
			return str(entry["id"])
	return ""


func _is_pause_open() -> bool:
	return _pause != null and _pause.is_open()


func _set_world_active(active: bool) -> void:
	if _world != null and _world.has_method("set_active"):
		_world.call("set_active", active)


func _ensure_action() -> void:
	if InputMap.has_action(ACTION):
		return
	# Fallback only: the project InputMap owns the remappable K binding.
	InputMap.add_action(ACTION)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_K
	InputMap.action_add_event(ACTION, key)


func _build() -> void:
	_root = Control.new()
	_root.name = "CraftingRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var backdrop := ColorRect.new()
	backdrop.color = Palette.BACKDROP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",
		Palette.surface(Palette.PANEL, Palette.BORDER, Palette.RADIUS, 1))
	panel.custom_minimum_size = PANEL_SIZE
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	column.add_child(_header())
	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 20)
	column.add_child(content)
	content.add_child(_recipe_list())
	content.add_child(_detail_column())
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 14)
	_status.add_theme_color_override("font_color", Palette.MUTED)
	column.add_child(_status)


func _header() -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	var title := Label.new()
	title.text = TITLE
	title.add_theme_font_size_override("font_size", 26)
	column.add_child(title)
	var hint := Label.new()
	hint.text = HINT
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Palette.MUTED)
	column.add_child(hint)
	return column


func _recipe_list() -> Control:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(LIST_WIDTH, 0)
	frame.add_theme_stylebox_override("panel",
		Palette.surface(Palette.SURFACE_EMPTY, Palette.BORDER))
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	frame.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	var caption := Label.new()
	caption.text = "CATALOGUE"
	caption.add_theme_font_size_override("font_size", 12)
	caption.add_theme_color_override("font_color", Palette.MUTED)
	column.add_child(caption)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	return frame


func _detail_column() -> Control:
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel",
		Palette.surface(Palette.SURFACE, Palette.BORDER))
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	frame.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	column.add_child(top)
	var icon_frame := _icon_frame(null, RESULT_ICON)
	top.add_child(icon_frame)
	_result_icon = icon_frame.get_child(0) as TextureRect
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 2)
	top.add_child(titles)
	_detail_name = Label.new()
	_detail_name.add_theme_font_size_override("font_size", 22)
	titles.add_child(_detail_name)
	_detail_station = Label.new()
	_detail_station.add_theme_font_size_override("font_size", 13)
	_detail_station.add_theme_color_override("font_color", Palette.ACCENT)
	titles.add_child(_detail_station)
	_detail_note = Label.new()
	_detail_note.add_theme_font_size_override("font_size", 13)
	_detail_note.add_theme_color_override("font_color", Palette.MUTED)
	_detail_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(_detail_note)
	var caption := Label.new()
	caption.text = "INGRÉDIENTS"
	caption.add_theme_font_size_override("font_size", 12)
	caption.add_theme_color_override("font_color", Palette.MUTED)
	column.add_child(caption)
	_ingredients = VBoxContainer.new()
	_ingredients.add_theme_constant_override("separation", 8)
	column.add_child(_ingredients)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	column.add_child(_craft_bar())
	return frame


func _craft_bar() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var caption := Label.new()
	caption.text = "Quantité"
	caption.add_theme_font_size_override("font_size", 14)
	row.add_child(caption)
	_quantity = SpinBox.new()
	_quantity.min_value = 1
	_quantity.max_value = MAX_QUANTITY
	_quantity.step = 1
	_quantity.value = 1
	_quantity.custom_minimum_size = Vector2(88, 0)
	_quantity.value_changed.connect(func(_value: float) -> void: _refresh_details())
	row.add_child(_quantity)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_craft = Button.new()
	_craft.text = "FABRIQUER"
	_craft.custom_minimum_size = Vector2(150, 40)
	_craft.add_theme_font_size_override("font_size", 15)
	_craft.pressed.connect(_on_craft_pressed)
	row.add_child(_craft)
	return row
