extends PanelContainer

const Bag = preload("res://systems/inventory/inventory_container.gd")
const Catalog = preload("res://systems/inventory/item_catalog.gd")

signal selection_changed

var _list: ItemList
var _summary: Label
var _title: String
var _bag: Bag
var _catalog: Catalog


func configure(title: String, bag: Bag, catalog: Catalog) -> void:
	_title = title
	_bag = bag
	_catalog = catalog
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	add_child(column)
	_summary = Label.new()
	column.add_child(_summary)
	_list = ItemList.new()
	_list.select_mode = ItemList.SELECT_MULTI
	_list.custom_minimum_size = Vector2(260, 320)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.multi_selected.connect(_on_selection)
	column.add_child(_list)
	refresh()


func refresh() -> void:
	_list.clear()
	var used: int = 0
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if stack.is_empty():
			continue
		used += 1
		var definition := _catalog.definition(stack["item_id"])
		var weight: float = int(stack["quantity"]) * int(stack["unit_weight_grams"]) / 1000.0
		_list.add_item("%s ×%d  |  %.2f kg" % [definition["display_name"], stack["quantity"], weight])
		_list.set_item_metadata(_list.item_count - 1, stack["instance_id"])
	_summary.text = "%s — %d/%d | %.2f/%.2f kg" % [_title, used, _bag.capacity(),
		_bag.weight_grams() / 1000.0, _bag.max_weight_grams() / 1000.0]


func selected_ids() -> Array[int]:
	var ids: Array[int] = []
	for index in _list.get_selected_items():
		ids.append(int(_list.get_item_metadata(index)))
	return ids


func _on_selection(_index: int, _selected: bool) -> void:
	selection_changed.emit()
