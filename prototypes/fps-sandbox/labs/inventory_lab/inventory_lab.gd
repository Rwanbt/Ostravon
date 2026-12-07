extends Control

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")
const Slot = preload("res://labs/inventory_lab/inventory_slot.gd")
const Controls = preload("res://labs/inventory_lab/inventory_controls.gd")
const SLOT_LABELS: Array[String] = ["ARME 1", "ARME 2", "OUTIL", "SOIN", "BOUCLIER", "LIBRE"]
const ACCENT := Color("80b7af")
const MUTED := Color("9aaeb5")

var _catalog := Catalog.new()
var _bag: Bag
var _quickbar: Quickbar
var _selected_id: int = 0
var _selection: Array[int] = []
var _multi: Button
var _split_amount: SpinBox
var _split_button: Button
var _next_instance_id: int = 9
var _bag_buttons: Array[Button] = []
var _quick_buttons: Array[Button] = []
var _capacity_label: Label
var _weight: ProgressBar
var _detail: Label
var _status: Label
var _context: PopupMenu
var _context_id: int = 0
var _generation: int = 0
var _range_anchor: int = -1


func _ready() -> void:
	_build_ui()
	_reset_lab()


func _reset_lab() -> void:
	if _catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		_status.text = _catalog.last_error
		return
	_bag = Bag.new()
	if _bag.configure(_catalog, 16, 30000) != OK:
		_status.text = "Impossible de configurer le sac."
		return
	_quickbar = Quickbar.new(_bag)
	var ids: Array[String] = ["lab_pistol", "lab_tool", "lab_bandage", "lab_shield_cell",
		"lab_component", "lab_ammo", "lab_cell", "lab_pistol"]
	var quantities: Array[int] = [1, 1, 5, 2, 12, 60, 3, 1]
	for index in range(ids.size()):
		if _bag.insert(index, index + 1, ids[index], quantities[index]) != Bag.Result.ACCEPTED:
			_status.text = "Échec de préparation du sac."
			return
	for index in range(5):
		var instance_id: int = [1, 8, 2, 3, 4][index]
		if _quickbar.bind_slot(index, instance_id) != Quickbar.Result.ACCEPTED:
			_status.text = "Échec de préparation des raccourcis."
			return
	_generation += 1
	_range_anchor = -1
	_selected_id = 0
	_selection.clear()
	_multi.set_pressed_no_signal(false)
	_next_instance_id = 9
	_refresh("Sélectionner un objet, puis un emplacement rapide pour l'assigner.")


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color("111a20")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for edge: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 20)
	scroll.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)
	root.add_child(_label("OSTRAVON   /   LABORATOIRE INVENTAIRE", 15, ACCENT))
	var header := HBoxContainer.new()
	root.add_child(header)
	var title := _label("INVENTAIRE", 30, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var reset := Button.new()
	reset.text = "Réinitialiser le laboratoire"
	reset.pressed.connect(_reset_lab)
	header.add_child(reset)
	root.add_child(_label("ACCÈS RAPIDE   /   RÉFÉRENCES DU SAC", 15, MUTED))
	var quick_row := HBoxContainer.new()
	quick_row.add_theme_constant_override("separation", 6)
	root.add_child(quick_row)
	for index in range(Quickbar.SLOT_COUNT):
		var button := _slot_button(Vector2(108, 78), true, index)
		button.pressed.connect(_select_quick_slot.bind(index))
		_quick_buttons.append(button)
		quick_row.add_child(button)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var storage := VBoxContainer.new()
	storage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	storage.add_theme_constant_override("separation", 8)
	body.add_child(storage)
	_capacity_label = _label("", 17, Color.WHITE)
	storage.add_child(_capacity_label)
	_weight = ProgressBar.new()
	_weight.max_value = 30000
	_weight.show_percentage = false
	_weight.custom_minimum_size.y = 8
	_weight.add_theme_stylebox_override("fill", _style(ACCENT, ACCENT))
	_weight.add_theme_stylebox_override("background", _style(Color("29343b"), Color("29343b")))
	storage.add_child(_weight)
	var selection_row := HBoxContainer.new()
	storage.add_child(selection_row)
	_multi = Button.new()
	_multi.text = "Sélection multiple"
	_multi.toggle_mode = true
	_multi.toggled.connect(_set_multi_select)
	selection_row.add_child(_multi)
	var select_all := Button.new()
	select_all.text = "Tout"
	select_all.pressed.connect(_select_all)
	selection_row.add_child(select_all)
	var clear := Button.new()
	clear.text = "Annuler"
	clear.pressed.connect(_clear_selection)
	selection_row.add_child(clear)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	storage.add_child(grid)
	for index in range(16):
		var button := _slot_button(Vector2(108, 74), false, index)
		button.pressed.connect(_select_bag_slot.bind(index))
		_bag_buttons.append(button)
		grid.add_child(button)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 220
	side.add_theme_constant_override("separation", 10)
	body.add_child(side)
	side.add_child(_label("OBJET SÉLECTIONNÉ", 15, MUTED))
	_detail = _label("", 18, Color.WHITE)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_detail)
	side.add_child(_label("DIVISER UNE PILE", 15, MUTED))
	_split_amount = SpinBox.new()
	_split_amount.min_value = 1
	_split_amount.max_value = 1
	_split_amount.step = 1
	_split_amount.editable = false
	side.add_child(_split_amount)
	_split_button = Button.new()
	_split_button.text = "Diviser"
	_split_button.pressed.connect(_split_selected)
	side.add_child(_split_button)
	_status = _label("", 15, ACCENT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_status)
	root.add_child(_label("Prototype local • Déplacer, fusionner ou assigner par glisser-déposer. Dépôt physique à venir.", 13, MUTED))
	_context = PopupMenu.new()
	add_child(_context)
	_context.add_item("Inspecter", 0)
	_context.add_item("Diviser la pile", 1)
	_context.add_item("Annuler la sélection", 2)
	_context.id_pressed.connect(_context_action)
	var controls := Controls.new()
	controls.configure(self, root)
	add_child(controls)


func _select_bag_slot(index: int) -> void:
	if _bag == null or _quickbar == null:
		return
	var stack := _bag.slot(index)
	var instance_id: int = stack.get("instance_id", 0)
	if _multi.button_pressed:
		if instance_id != 0:
			if _selection.has(instance_id):
				_selection.erase(instance_id)
			else:
				_selection.append(instance_id)
	else:
		var previous := _selected_id
		_selection.clear()
		if instance_id != 0 and instance_id != previous:
			_selection.append(instance_id)
	_range_anchor = index
	_refresh("Sélection mise à jour.")


func select_modified(index: int, range_selection: bool) -> void:
	if _bag == null or index < 0 or index >= _bag.capacity():
		return
	var stack := _bag.slot(index)
	if range_selection and _range_anchor >= 0:
		_selection.clear()
		for position in range(mini(_range_anchor, index), maxi(_range_anchor, index) + 1):
			var entry := _bag.slot(position)
			if not entry.is_empty():
				_selection.append(int(entry["instance_id"]))
	elif not stack.is_empty():
		var identity: int = stack["instance_id"]
		if _selection.has(identity):
			_selection.erase(identity)
		else:
			_selection.append(identity)
		_range_anchor = index
	_multi.set_pressed_no_signal(true)
	_refresh("Sélection mise à jour.")


func action_on_focus(action: StringName) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	var index := _bag_buttons.find(focus)
	var quick_index := _quick_buttons.find(focus)
	match action:
		&"inventory_select_all":
			_select_all()
		&"inventory_clear_selection":
			_clear_selection()
		&"inventory_select_toggle":
			if index >= 0:
				select_modified(index, false)
		&"inventory_select_range":
			if index >= 0:
				select_modified(index, true)
		&"inventory_context":
			if index >= 0 or quick_index >= 0:
				open_slot_context(quick_index >= 0, quick_index if quick_index >= 0 else index)
				_context.position = Vector2i(focus.get_global_rect().end)
		&"inventory_split":
			_split_selected()
		&"inventory_move_here":
			if _selection.is_empty() or (index < 0 and quick_index < 0):
				return
			var source := _bag.find_instance(_selection[0])
			drop_slot(quick_index >= 0, quick_index if quick_index >= 0 else index, drag_payload(false, source))


func _set_multi_select(enabled: bool) -> void:
	if _bag == null or _quickbar == null:
		return
	if not enabled and _selection.size() > 1:
		var first: int = _selection[0]
		_selection.clear()
		_selection.append(first)
	_refresh("Mode de sélection modifié.")


func _select_all() -> void:
	if _bag == null or _quickbar == null:
		return
	_multi.set_pressed_no_signal(true)
	_selection.clear()
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if not stack.is_empty():
			_selection.append(int(stack["instance_id"]))
	_refresh("Tous les objets sélectionnés.")


func _clear_selection() -> void:
	_range_anchor = -1
	if _bag == null or _quickbar == null:
		return
	_selection.clear()
	_refresh("Sélection annulée.")


func _split_selected() -> void:
	if _bag == null or _quickbar == null or _selection.size() != 1:
		return
	var source_index := _bag.find_instance(_selection[0])
	var source := _bag.slot(source_index)
	var quantity := int(_split_amount.value)
	if source.is_empty() or quantity < 1 or quantity >= int(source["quantity"]):
		_refresh("Quantité à diviser invalide.")
		return
	var destination := _bag.first_free_slot()
	if destination < 0:
		_refresh("Division impossible : sac plein.")
		return
	var result := _bag.transfer_to(_bag, source_index, destination, _selection[0], quantity, _next_instance_id)
	if result == Bag.Result.ACCEPTED:
		_next_instance_id += 1
	_refresh("Pile divisée." if result == Bag.Result.ACCEPTED else "Division refusée.")


func _select_quick_slot(index: int) -> void:
	if _quickbar == null:
		return
	if _selection.size() != 1:
		_refresh("Sélectionner un seul objet pour assigner un raccourci.")
		return
	var result := _quickbar.bind_slot(index, _selected_id)
	_refresh("Raccourci assigné." if result == Quickbar.Result.ACCEPTED
		else "Assignation refusée : objet incompatible ou absent.")


func _refresh(message: String) -> void:
	_quickbar.reconcile()
	for index in range(_selection.size() - 1, -1, -1):
		if _bag.find_instance(_selection[index]) < 0:
			_selection.remove_at(index)
	_selected_id = _selection[0] if _selection.size() == 1 else 0
	var selected_weight: int = 0
	var used: int = 0
	for index in range(_bag_buttons.size()):
		var stack := _bag.slot(index)
		var button := _bag_buttons[index]
		button.text = "%02d\nLIBRE" % (index + 1) if stack.is_empty() else _stack_text(stack)
		var selected: bool = _selection.has(int(stack.get("instance_id", 0)))
		if selected:
			selected_weight += int(stack["quantity"]) * int(stack["unit_weight_grams"])
			button.text = "✓ " + button.text
		button.add_theme_stylebox_override("normal", _style(Color("293e43") if selected else Color("1b282f"),
			ACCENT if selected else Color("41535b")))
		if not stack.is_empty():
			used += 1
	for index in range(_quick_buttons.size()):
		var stack := _quickbar.resolve(index)
		_quick_buttons[index].text = "%d  %s\n%s" % [index + 1, SLOT_LABELS[index],
			"—" if stack.is_empty() else _stack_text(stack)]
	_capacity_label.text = "SAC   %d / %d     |     %.2f / %.2f kg" % [used, _bag.capacity(),
		_bag.weight_grams() / 1000.0, _bag.max_weight_grams() / 1000.0]
	_weight.max_value = _bag.max_weight_grams()
	_weight.value = _bag.weight_grams()
	var selected_stack := _bag.slot(_bag.find_instance(_selected_id))
	var can_split: bool = not selected_stack.is_empty() and int(selected_stack.get("quantity", 0)) > 1
	_split_amount.max_value = maxi(1, int(selected_stack.get("quantity", 0)) - 1)
	_split_amount.editable = can_split
	_split_button.disabled = not can_split
	if _selection.size() > 1:
		_detail.text = "%d piles sélectionnées\nMasse : %.2f kg" % [_selection.size(), selected_weight / 1000.0]
	elif selected_stack.is_empty():
		_detail.text = "Aucun objet sélectionné."
	else:
		var definition := _catalog.definition(selected_stack["item_id"])
		_detail.text = "%s\n\nQuantité : %d / %d\nMasse : %.2f kg\n\n%s" % [definition["display_name"],
			selected_stack["quantity"], definition["max_stack"],
			int(selected_stack["quantity"]) * int(selected_stack["unit_weight_grams"]) / 1000.0,
			definition["description"]]
	_status.text = message


# Drag data is a lab-local intent, not an inventory snapshot or a network request.
func drag_payload(quick: bool, index: int) -> Dictionary:
	if _bag == null or _quickbar == null:
		return {}
	var stack := _quickbar.resolve(index) if quick else _bag.slot(index)
	if stack.is_empty():
		return {}
	var identity: int = stack["instance_id"]
	var ids: Array[int] = [identity]
	if not quick and _selection.has(identity) and _selection.size() > 1:
		ids.assign(_selection)
	return {"generation": _generation, "quick": quick, "index": index,
		"id": identity, "ids": ids}


func can_drop_slot(quick: bool, index: int, data: Variant) -> bool:
	if not data is Dictionary or _bag == null or _quickbar == null:
		return false
	if data.get("generation") != _generation or not data.get("quick") is bool:
		return false
	if not data.get("index") is int or not data.get("id") is int or not data.get("ids") is Array:
		return false
	var source: Dictionary = drag_payload(data["quick"], data["index"])
	if source.is_empty() or source["id"] != data["id"] or source["ids"] != data["ids"]:
		return false
	if data["quick"] == quick and data["index"] == index:
		return false
	if quick:
		return index >= 0 and index < Quickbar.SLOT_COUNT and data["ids"].size() == 1
	return not data["quick"] and index >= 0 and index < _bag.capacity()


func drop_slot(quick: bool, index: int, data: Variant) -> void:
	if not can_drop_slot(quick, index, data):
		return
	if quick:
		var result: Quickbar.Result
		if data["quick"]:
			result = _quickbar.exchange(data["index"], index)
		else:
			result = _quickbar.bind_slot(index, data["id"])
		_refresh("Raccourci modifié." if result == Quickbar.Result.ACCEPTED else "Raccourci incompatible.")
		return
	if data["ids"].size() > 1:
		_move_group(index, data["ids"])
		return
	var source_index: int = data["index"]
	var source := _bag.slot(source_index)
	var target := _bag.slot(index)
	var result: Bag.Result
	if not target.is_empty() and source["item_id"] == target["item_id"] and int(_catalog.definition(source["item_id"])["max_stack"]) > 1:
		result = _bag.transfer_to(_bag, source_index, index, source["instance_id"], source["quantity"])
	else:
		result = _bag.move(source_index, index)
	_refresh("Objet déplacé." if result == Bag.Result.ACCEPTED else "Déplacement refusé.")


# In this local lab a group can move to a contiguous run of empty slots.
# Every destination is checked before mutation; move cannot fail after that check.
func _move_group(start: int, ids: Array) -> void:
	var sources: Array[int] = []
	for identity: int in ids:
		var source := _bag.find_instance(identity)
		if source < 0 or sources.has(source):
			_refresh("Sélection obsolète.")
			return
		sources.append(source)
	sources.sort()
	if start + sources.size() > _bag.capacity():
		_refresh("Pas assez de places contiguës.")
		return
	for offset in range(sources.size()):
		if not _bag.slot(start + offset).is_empty():
			_refresh("La destination groupée doit être libre.")
			return
	for offset in range(sources.size()):
		var result := _bag.move(sources[offset], start + offset)
		assert(result == Bag.Result.ACCEPTED)
	_refresh("Sélection déplacée.")


func open_slot_context(quick: bool, index: int) -> void:
	if _bag == null or _quickbar == null:
		return
	var stack := _quickbar.resolve(index) if quick else _bag.slot(index)
	if stack.is_empty():
		return
	_context_id = stack["instance_id"]
	_context.set_item_disabled(1, quick or int(stack["quantity"]) < 2)
	_context.position = Vector2i(get_global_mouse_position())
	_context.popup()


func _context_action(action: int) -> void:
	if action == 2:
		_clear_selection()
		return
	if _bag.find_instance(_context_id) < 0:
		_refresh("Objet absent.")
		return
	_selection.assign([_context_id])
	_refresh("Objet sélectionné.")
	if action == 1 and not _split_button.disabled:
		_split_amount.get_line_edit().grab_focus()


func _stack_text(stack: Dictionary) -> String:
	var definition := _catalog.definition(stack["item_id"])
	return "%s\n×%d" % [definition.get("display_name", stack["item_id"]), stack["quantity"]]


func _slot_button(minimum: Vector2, quick: bool, index: int) -> Button:
	var button := Slot.new()
	button.configure(self, quick, index)
	button.custom_minimum_size = minimum
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_stylebox_override("normal", _style(Color("1b282f"), Color("41535b")))
	button.add_theme_stylebox_override("hover", _style(Color("293e43"), ACCENT))
	button.add_theme_stylebox_override("pressed", _style(Color("293e43"), ACCENT))
	button.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, ACCENT, 2))
	return button


func _label(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _style(fill: Color, outline: Color, width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.set_border_width_all(width)
	style.set_corner_radius_all(3)
	style.set_content_margin(SIDE_LEFT, 5)
	style.set_content_margin(SIDE_RIGHT, 5)
	style.set_content_margin(SIDE_TOP, 5)
	style.set_content_margin(SIDE_BOTTOM, 5)
	return style
