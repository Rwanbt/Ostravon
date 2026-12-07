extends PanelContainer

const Bag = preload("res://systems/inventory/inventory_container.gd")
const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Merchant = preload("res://systems/inventory/inventory_merchant.gd")

signal close_requested

var _bag: Bag
var _stock: Bag
var _catalog: Catalog
var _merchant: Merchant
var _left: ItemList
var _right: ItemList
var _balance: Label
var _status: Label
var _bag_summary: Label
var _stock_summary: Label


func configure(bag: Bag, stock: Bag, catalog: Catalog, merchant: Merchant) -> void:
	_bag = bag
	_stock = stock
	_catalog = catalog
	_merchant = merchant
	var style := StyleBoxFlat.new()
	style.bg_color = Color("152027")
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 18)
	add_theme_stylebox_override("panel", style)
	var root := VBoxContainer.new()
	add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	var title := Label.new()
	title.text = "OSTRAVON / COMPTOIR DE RAVITAILLEMENT"
	title.add_theme_font_size_override("font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := Button.new()
	close.text = "Fermer"
	close.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(close)
	_balance = Label.new()
	root.add_child(_balance)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var left_column := VBoxContainer.new()
	left_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left_column)
	_bag_summary = Label.new()
	left_column.add_child(_bag_summary)
	_left = _create_list(left_column)
	_add_trade_button(left_column, "Vendre la pile", false)
	var right_column := VBoxContainer.new()
	right_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right_column)
	_stock_summary = Label.new()
	right_column.add_child(_stock_summary)
	_right = _create_list(right_column)
	_add_trade_button(right_column, "Acheter la pile", true)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_status)
	refresh("Sélectionnez une pile. Prix de test pour la quantité entière.")


func _create_list(parent: Control) -> ItemList:
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(220, 180)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(list)
	return list


func _add_trade_button(parent: Control, title: String, buying: bool) -> void:
	var button := Button.new()
	button.text = title
	button.pressed.connect(_trade_selected.bind(buying))
	parent.add_child(button)


func refresh(message: String) -> void:
	_balance.text = "Vos crédits : %d     |     Caisse du marchand : %d" % [
		_merchant.player_credits(), _merchant.merchant_credits()]
	_bag_summary.text = _fill(_left, _bag, false, "Votre sac")
	_stock_summary.text = _fill(_right, _stock, true, "Stock du marchand")
	_status.text = message


func _fill(list: ItemList, bag: Bag, buying: bool, title: String) -> String:
	list.clear()
	var used: int = 0
	for index in range(bag.capacity()):
		var stack := bag.slot(index)
		if stack.is_empty():
			continue
		used += 1
		var identity: int = stack["instance_id"]
		var definition := _catalog.definition(stack["item_id"])
		var quote := _merchant.quote(identity, buying)
		var price_text := "%d cr" % quote if quote >= 0 else "Non négociable"
		list.add_item("%s ×%d  |  %s" % [definition["display_name"], stack["quantity"], price_text])
		list.set_item_metadata(list.item_count - 1, identity)
	return "%s — %d/%d | %.2f/%.2f kg" % [title, used, bag.capacity(),
		bag.weight_grams() / 1000.0, bag.max_weight_grams() / 1000.0]


func _trade_selected(buying: bool) -> void:
	var list := _right if buying else _left
	var indexes := list.get_selected_items()
	if indexes.is_empty():
		_status.text = "Sélectionnez d'abord un objet."
		return
	var identity: int = list.get_item_metadata(indexes[0])
	var result := _merchant.trade(identity, buying)
	var message := "Transaction effectuée." if result == Merchant.Result.ACCEPTED else \
		"Transaction refusée : %s." % Merchant.Result.keys()[result]
	if result == Merchant.Result.TRANSFER_REFUSED:
		message += " Inventaire : %s." % Bag.Result.keys()[_merchant.last_transfer]
	refresh(message)
