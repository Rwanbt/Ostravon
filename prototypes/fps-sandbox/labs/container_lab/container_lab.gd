extends Control

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Plan = preload("res://systems/inventory/inventory_transfer_plan.gd")
const Panel = preload("res://labs/container_lab/container_panel.gd")

var _catalog := Catalog.new()
var _bag := Bag.new()
var _crate := Bag.new()
var _left: Panel
var _right: Panel
var _status: Label


func _ready() -> void:
	if not _seed():
		push_error("Container lab initialization failed")
		return
	var root := VBoxContainer.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 16)
	var title := Label.new()
	title.text = "OSTRAVON / TRANSFERT ENTRE CONTENEURS"
	title.add_theme_font_size_override("font_size", 22)
	root.add_child(title)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(row)
	_left = Panel.new()
	row.add_child(_left)
	_left.configure("Sac", _bag, _catalog)
	var actions := VBoxContainer.new()
	row.add_child(actions)
	_add_button(actions, "Déposer →", _transfer.bind(false, false))
	_add_button(actions, "← Prendre", _transfer.bind(true, false))
	_add_button(actions, "← Tout prendre", _transfer.bind(true, true))
	_right = Panel.new()
	row.add_child(_right)
	_right.configure("Coffre", _crate, _catalog)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.text = "Sélectionner des piles. Ctrl ou Maj selon la navigation native."
	root.add_child(_status)


func _seed() -> bool:
	if _catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		return false
	if _bag.configure(_catalog, 16, 30000) != OK or _crate.configure(_catalog, 8, 10000) != OK:
		return false
	return _bag.insert(0, 1, "lab_bandage", 5) == Bag.Result.ACCEPTED \
		and _bag.insert(1, 2, "lab_tool", 1) == Bag.Result.ACCEPTED \
		and _crate.insert(0, 3, "lab_component", 12) == Bag.Result.ACCEPTED \
		and _crate.insert(1, 4, "lab_cell", 5) == Bag.Result.ACCEPTED \
		and _crate.insert(2, 5, "lab_shield_cell", 2) == Bag.Result.ACCEPTED


func _add_button(parent: Control, label: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.pressed.connect(callback)
	parent.add_child(button)


func _transfer(take: bool, all: bool) -> void:
	var source := _crate if take else _bag
	var destination := _bag if take else _crate
	var panel := _right if take else _left
	var ids := Plan.occupied_ids(source) if all else panel.selected_ids()
	var result := Plan.transfer(source, destination, ids)
	_status.text = "Transfert effectué." if result == Bag.Result.ACCEPTED else \
		"Transfert refusé : %s. Aucun changement." % Bag.Result.keys()[result]
	_left.refresh()
	_right.refresh()
