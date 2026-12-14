class_name MerchantPanel
extends Control

## Shop surface. It mirrors the inventory V2 palette and icon owner but owns no
## rule: every price, stock check and transfer goes through MerchantEconomy.
## Mouse and keyboard only in V0.1; the gamepad focus graph is a later pass.

signal close_requested
signal trade_completed(buying: bool, item_id: String, quantity: int)

const Economy = preload("res://systems/merchant/merchant_economy.gd")
const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Art = preload("res://ui/inventory/inventory_icon.gd")
const Palette = preload("res://ui/inventory/inventory_theme.gd")

const BUYING: bool = true
const SELLING: bool = false
const PANEL_SIZE := Vector2(920, 604)
const LIST_HEIGHT: float = 248.0
const ROW_HEIGHT: float = 52.0
const ICON_WIDTH: int = 36
const TITLE := "COMPTOIR DE RAVITAILLEMENT"
const QUANTITY_STEP: int = 1

var _economy: Economy
var _items: Catalog
var _icons := Art.new()
var _buy_id: String = ""
var _sell_id: String = ""
var _active_buying: bool = true
var _quantity: int = 1

var _balance: Label
var _merchant_balance: Label
var _bag_weight: Label
var _stock_weight: Label
var _player_list: VBoxContainer
var _stock_list: VBoxContainer
var _player_buttons: Dictionary[String, Button] = {}
var _stock_buttons: Dictionary[String, Button] = {}
var _selection: Label
var _quantity_label: Label
var _quantity_row: HBoxContainer
var _preview: Label
var _status: Label
var _close_button: Button


func configure(economy: Economy, items: Catalog) -> void:
	_economy = economy
	_items = items
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	hide()


func open() -> void:
	_rebuild_lists()
	_apply_styles()
	_status.text = ""
	_refresh_footer()
	show()
	_close_button.grab_focus()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close_requested.emit()


func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Palette.BACKDROP
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.custom_minimum_size = PANEL_SIZE
	center.add_child(scroll)
	var shell := PanelContainer.new()
	shell.add_theme_stylebox_override("panel", _panel_style())
	scroll.add_child(shell)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	shell.add_child(root)
	root.add_child(_build_header())
	root.add_child(_build_balances())
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 20)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	body.add_child(_build_player_column())
	body.add_child(_build_stock_column())
	root.add_child(_build_footer())


func _build_header() -> Control:
	var row := HBoxContainer.new()
	var title := _label(TITLE, 20, Palette.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	_close_button = Button.new()
	_close_button.text = "Fermer (Échap)"
	_close_button.pressed.connect(func() -> void: close_requested.emit())
	row.add_child(_close_button)
	return row


func _build_balances() -> Control:
	var row := HBoxContainer.new()
	_balance = _label("", 14, Palette.ACCENT)
	_balance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_balance)
	_merchant_balance = _label("", 12, Palette.MUTED)
	row.add_child(_merchant_balance)
	return row


func _build_player_column() -> Control:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	column.add_child(_label("VOTRE SAC", 13, Palette.MUTED))
	_bag_weight = _label("", 11, Palette.MUTED)
	column.add_child(_bag_weight)
	_player_list = VBoxContainer.new()
	_player_list.add_theme_constant_override("separation", 4)
	_player_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_list_scroll(_player_list))
	var sell := Button.new()
	sell.text = "VENDRE"
	sell.custom_minimum_size.y = 40
	sell.add_theme_stylebox_override("normal", Palette.surface(Palette.SURFACE, Palette.BORDER))
	sell.add_theme_stylebox_override("hover", Palette.surface(Palette.SURFACE_ACTIVE, Palette.ACCENT))
	sell.pressed.connect(func() -> void: _trade(SELLING))
	column.add_child(sell)
	return column


func _build_stock_column() -> Control:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	column.add_child(_label("CATALOGUE DU MARCHAND", 13, Palette.MUTED))
	_stock_weight = _label("", 11, Palette.MUTED)
	column.add_child(_stock_weight)
	_stock_list = VBoxContainer.new()
	_stock_list.add_theme_constant_override("separation", 4)
	_stock_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_list_scroll(_stock_list))
	var buy := Button.new()
	buy.text = "ACHETER"
	buy.custom_minimum_size.y = 40
	buy.add_theme_stylebox_override("normal", Palette.surface(Palette.SURFACE, Palette.BORDER))
	buy.add_theme_stylebox_override("hover", Palette.surface(Palette.SURFACE_ACTIVE, Palette.ACCENT))
	buy.pressed.connect(func() -> void: _trade(BUYING))
	column.add_child(buy)
	return column


func _list_scroll(list: VBoxContainer) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, LIST_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return scroll


func _build_footer() -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_selection = _label("Sélectionnez un objet dans l'une des deux colonnes.", 13, Palette.TEXT)
	column.add_child(_selection)
	_quantity_row = HBoxContainer.new()
	_quantity_row.add_theme_constant_override("separation", 6)
	_quantity_row.add_child(_label("Quantité", 12, Palette.MUTED))
	_quantity_row.add_child(_small_button("−", func() -> void: _change_quantity(-QUANTITY_STEP)))
	_quantity_label = _label("1", 14, Palette.TEXT)
	_quantity_label.custom_minimum_size.x = 38
	_quantity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quantity_row.add_child(_quantity_label)
	_quantity_row.add_child(_small_button("+", func() -> void: _change_quantity(QUANTITY_STEP)))
	_quantity_row.add_child(_small_button("MAX", _select_max))
	column.add_child(_quantity_row)
	_preview = _label("", 12, Palette.MUTED)
	_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_preview)
	_status = _label("", 12, Palette.ACCENT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	column.add_child(_label("Échap ferme le comptoir.", 10, Palette.MUTED))
	_quantity_row.visible = false
	return column


func _rebuild_lists() -> void:
	for child: Node in _player_list.get_children():
		child.free()
	for child: Node in _stock_list.get_children():
		child.free()
	_player_buttons.clear()
	_stock_buttons.clear()
	var entries := _player_entries()
	if _sell_id != "" and not _player_has(_sell_id):
		_sell_id = ""
	for entry: Dictionary in entries:
		var item_id: String = entry["item_id"]
		var quantity: int = entry["quantity"]
		var price := _economy_sell_text(item_id)
		var button := _item_button(item_id, "%s ×%d" % [_name(item_id), quantity], price)
		button.pressed.connect(_select.bind(SELLING, item_id))
		_player_buttons[item_id] = button
		_player_list.add_child(button)
	if entries.is_empty():
		_player_list.add_child(_label("Sac vide.", 12, Palette.MUTED))
	for offer: Dictionary in _book_items():
		var item_id: String = offer["item_id"]
		var stock := _economy.stock_quantity(item_id)
		var text := "Achat %d cr" % int(offer["buy"])
		if stock <= 0:
			text = "Épuisé"
		else:
			text += "  ·  stock %d" % stock
		var button := _item_button(item_id, _name(item_id), text)
		button.pressed.connect(_select.bind(BUYING, item_id))
		_stock_buttons[item_id] = button
		_stock_list.add_child(button)
	if _buy_id != "" and not _stock_buttons.has(_buy_id):
		_buy_id = ""
	_update_balances()


func _player_entries() -> Array[Dictionary]:
	var totals: Dictionary[String, int] = {}
	var bag := _economy.player_bag()
	if bag != null:
		for index in range(bag.capacity()):
			var stack := bag.slot(index)
			if stack.is_empty():
				continue
			var item_id: String = stack["item_id"]
			totals[item_id] = int(totals.get(item_id, 0)) + int(stack["quantity"])
	var entries: Array[Dictionary] = []
	for item_id: String in totals:
		entries.append({"item_id": item_id, "quantity": totals[item_id]})
	entries.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		return _name(first["item_id"]) < _name(second["item_id"]))
	return entries


func _book_items() -> Array[Dictionary]:
	return _economy.offers()


func _select(buying: bool, item_id: String) -> void:
	_active_buying = buying
	if buying:
		_buy_id = item_id
	else:
		_sell_id = item_id
	_quantity = 1
	_apply_styles()
	_refresh_footer()


func _apply_styles() -> void:
	for item_id: String in _player_buttons:
		var selected := not _active_buying and item_id == _sell_id
		_style_row(_player_buttons[item_id], selected)
	for item_id: String in _stock_buttons:
		var selected := _active_buying and item_id == _buy_id
		_style_row(_stock_buttons[item_id], selected)


func _style_row(button: Button, selected: bool) -> void:
	var fill := Palette.SURFACE_ACTIVE if selected else Palette.SURFACE
	var outline := Palette.ACCENT if selected else Palette.BORDER
	button.add_theme_stylebox_override("normal", Palette.surface(fill, outline,
		Palette.RADIUS, 2 if selected else 1))


func _item_button(item_id: String, title: String, detail: String) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.icon = _icons.texture(item_id)
	button.add_theme_constant_override("icon_max_width", ICON_WIDTH)
	button.text = "%s — %s" % [title, detail]
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_color", Palette.TEXT)
	button.add_theme_stylebox_override("hover",
		Palette.surface(Palette.SURFACE_ACTIVE, Palette.ACCENT))
	button.add_theme_stylebox_override("pressed",
		Palette.surface(Palette.SURFACE_ACTIVE, Palette.ACCENT))
	return button


func _small_button(title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(34, 28)
	button.add_theme_stylebox_override("normal", Palette.surface(Palette.SURFACE, Palette.BORDER))
	button.add_theme_stylebox_override("hover", Palette.surface(Palette.SURFACE_ACTIVE, Palette.ACCENT))
	button.pressed.connect(action)
	return button


func _change_quantity(delta: int) -> void:
	_quantity += delta
	_refresh_footer()


func _select_max() -> void:
	_quantity = _economy.max_quantity(_selected_id(), _active_buying)
	_refresh_footer()


func _refresh_footer() -> void:
	var item_id := _selected_id()
	if item_id.is_empty():
		_selection.text = "Sélectionnez un objet dans l'une des deux colonnes."
		_quantity_row.visible = false
		_preview.text = ""
		return
	var buying := _active_buying
	if _offer(item_id).is_empty():
		_selection.text = "%s — non négociable" % _name(item_id)
		_quantity_row.visible = false
		_preview.text = _reason_text(Economy.Result.NOT_TRADED)
		_preview.add_theme_color_override("font_color", Palette.WARN)
		return
	var maximum := _economy.max_quantity(item_id, buying)
	_quantity = clampi(_quantity, 1, maxi(1, maximum))
	_quantity_row.visible = true
	_quantity_label.text = str(_quantity)
	var unit_price := _price(item_id, buying)
	_selection.text = "%s — %d cr %s  ·  %s" % [_name(item_id), unit_price,
		"à l'achat" if buying else "à la vente", _availability(item_id, buying)]
	var priced := _economy.quote({"item_id": item_id, "quantity": _quantity,
		"buying": buying})
	if priced["accepted"]:
		_preview.text = "%s %d × %s = %d cr  ·  solde après : %d cr" % [
			"Acheter" if buying else "Vendre", _quantity, _name(item_id),
			int(priced["total"]), int(priced["player_credits_after"])]
		_preview.add_theme_color_override("font_color", Palette.ACCENT)
	else:
		_preview.text = _reason_text(int(priced["reason"]))
		_preview.add_theme_color_override("font_color", Palette.WARN)


func _trade(buying: bool) -> void:
	var item_id := _buy_id if buying else _sell_id
	if item_id.is_empty():
		_set_status("Sélectionnez d'abord un objet.", Palette.WARN)
		return
	var quantity := _quantity
	var priced := _economy.quote({"item_id": item_id, "quantity": quantity,
		"buying": buying})
	var result := _economy.execute({"item_id": item_id, "quantity": quantity,
		"buying": buying})
	if result == Economy.Result.ACCEPTED:
		_set_status("%s : %d × %s pour %d cr." % [
			"Achat" if buying else "Vente", quantity, _name(item_id),
			int(priced["total"])], Palette.ACCENT)
		trade_completed.emit(buying, item_id, quantity)
		_quantity = 1
		_rebuild_lists()
		_apply_styles()
	else:
		_set_status(_reason_text(result), Palette.WARN)
	_refresh_footer()


func _selected_id() -> String:
	return _buy_id if _active_buying else _sell_id


func _availability(item_id: String, buying: bool) -> String:
	if buying:
		return "stock %d" % _economy.stock_quantity(item_id)
	return "%d dans votre sac" % _economy.player_quantity(item_id)


func _price(item_id: String, buying: bool) -> int:
	var offer := _offer(item_id)
	return int(offer.get("buy" if buying else "sell", 0))


func _offer(item_id: String) -> Dictionary:
	for offer: Dictionary in _book_items():
		if offer["item_id"] == item_id:
			return offer
	return {}


func _economy_sell_text(item_id: String) -> String:
	var offer := _offer(item_id)
	if offer.is_empty():
		return "Non négociable"
	return "Vente %d cr/u" % int(offer["sell"])


func _player_has(item_id: String) -> bool:
	var bag := _economy.player_bag()
	if bag == null:
		return false
	for index in range(bag.capacity()):
		var stack := bag.slot(index)
		if not stack.is_empty() and stack["item_id"] == item_id:
			return true
	return false


func _name(item_id: String) -> String:
	var definition := _items.definition(item_id)
	return str(definition.get("display_name", item_id))


func _update_balances() -> void:
	_balance.text = "Solde : %s %s" % [_credits(_economy.player_credits()),
		_economy.currency()]
	_merchant_balance.text = "Caisse du marchand : %s %s" % [
		_credits(_economy.merchant_credits()), _economy.currency()]
	var bag := _economy.player_bag()
	if _bag_weight != null and bag != null:
		_bag_weight.text = "%d/%d emplacements  ·  %.1f/%.1f kg" % [
			_used_slots(bag), bag.capacity(), bag.weight_grams() / 1000.0,
			bag.max_weight_grams() / 1000.0]
	var stock := _economy.stock_bag()
	if _stock_weight != null and stock != null:
		_stock_weight.text = "%d/%d emplacements  ·  %.1f/%.1f kg" % [
			_used_slots(stock), stock.capacity(), stock.weight_grams() / 1000.0,
			stock.max_weight_grams() / 1000.0]


func _used_slots(bag: Bag) -> int:
	var used: int = 0
	for index in range(bag.capacity()):
		if not bag.slot(index).is_empty():
			used += 1
	return used


func _set_status(message: String, color: Color) -> void:
	_status.text = message
	_status.add_theme_color_override("font_color", color)


func _reason_text(reason: int) -> String:
	match reason:
		Economy.Result.NOT_CONFIGURED:
			return "Comptoir non configuré."
		Economy.Result.INVALID_REQUEST:
			return "Demande invalide."
		Economy.Result.NOT_TRADED:
			return "Cet objet n'est pas négociable ici."
		Economy.Result.INVALID_QUANTITY:
			return "Quantité invalide."
		Economy.Result.OUT_OF_STOCK:
			return "Stock du marchand insuffisant."
		Economy.Result.INSUFFICIENT_ITEMS:
			return "Vous n'avez pas assez de cet objet."
		Economy.Result.INVENTORY_LIMIT:
			return "Inventaire plein ou trop lourd."
		Economy.Result.INSUFFICIENT_CREDITS:
			return "Crédits insuffisants."
		Economy.Result.MERCHANT_INSUFFICIENT_CREDITS:
			return "Le marchand ne peut pas racheter cet objet."
		Economy.Result.BALANCE_LIMIT:
			return "Solde maximal atteint."
		Economy.Result.TRANSFER_REFUSED:
			return "Inventaire : %s." % _transfer_text(_economy.last_transfer)
		_:
			return "Transaction refusée."


func _transfer_text(reason: int) -> String:
	match reason:
		Bag.Result.OCCUPIED:
			return "plus de place"
		Bag.Result.TOO_HEAVY:
			return "poids maximal atteint"
		Bag.Result.INCOMPATIBLE_STACK:
			return "pile incompatible"
		Bag.Result.CATALOG_MISMATCH:
			return "catalogue incohérent"
		_:
			var names := Bag.Result.keys()
			return str(names[reason]).to_lower() if reason >= 0 and reason < names.size() else "refusé"


func _credits(value: int) -> String:
	var digits := str(absi(value))
	var grouped := ""
	while digits.length() > 3:
		grouped = " " + digits.substr(digits.length() - 3) + grouped
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if value < 0 else "") + digits + grouped


func _panel_style() -> StyleBoxFlat:
	var style := Palette.surface(Palette.PANEL, Palette.BORDER, 6)
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 18)
	return style


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
