class_name MerchantEconomy
extends RefCounted

## Session economy for one merchant. Prices and stock seeds come from
## MerchantCatalog; item movement is delegated to the existing InventoryContainer
## transaction. No state is committed before every check passes, so a refusal
## leaves both bags and both balances untouched. The merchant is authority-owned
## here; a future server calls the same `quote`/`execute` pair behind a request ID.

const Bag = preload("res://systems/inventory/inventory_container.gd")
const Catalog = preload("res://systems/inventory/item_catalog.gd")
const MerchantCatalog = preload("res://systems/merchant/merchant_catalog.gd")

const FIRST_TRANSFER_INSTANCE_ID: int = 700000
# Reserve one ID per possible stock slot below transfers, away from primitive world drops.
const FIRST_STOCK_INSTANCE_ID: int = FIRST_TRANSFER_INSTANCE_ID - Bag.MAX_SLOTS
const MAX_CREDITS: int = MerchantCatalog.MAX_CREDITS

enum Result { ACCEPTED, NOT_CONFIGURED, INVALID_REQUEST, NOT_TRADED,
	INVALID_QUANTITY, OUT_OF_STOCK, INSUFFICIENT_ITEMS, INVENTORY_LIMIT,
	INSUFFICIENT_CREDITS, MERCHANT_INSUFFICIENT_CREDITS, BALANCE_LIMIT,
	TRANSFER_REFUSED }

var last_transfer: Bag.Result = Bag.Result.ACCEPTED

var _player: Bag
var _stock: Bag
var _items: Catalog
var _book: MerchantCatalog
var _player_credits: int = 0
var _merchant_credits: int = 0
var _next_instance_id: int = FIRST_TRANSFER_INSTANCE_ID


func configure(player: Bag, items: Catalog, book: MerchantCatalog) -> Error:
	if _player != null:
		return ERR_ALREADY_IN_USE
	if player == null or items == null or book == null or book.size() == 0:
		return ERR_INVALID_PARAMETER
	var stock := Bag.new()
	if stock.configure(items, book.stock_slots, book.stock_weight_grams) != OK:
		return ERR_INVALID_PARAMETER
	var next_instance_id := FIRST_STOCK_INSTANCE_ID
	for offer: Dictionary in book.offers():
		var seeded := _seed_offer(stock, items, offer, next_instance_id)
		if seeded < 0:
			return ERR_INVALID_DATA
		next_instance_id = seeded
	_player = player
	_stock = stock
	_items = items
	_book = book
	_player_credits = book.player_credits
	_merchant_credits = book.merchant_credits
	return OK


func is_configured() -> bool:
	return _player != null


func currency() -> String:
	return _book.currency if _book != null else ""


func player_credits() -> int:
	return _player_credits


func merchant_credits() -> int:
	return _merchant_credits


func total_credits() -> int:
	return _player_credits + _merchant_credits


# @read-only: the UI may inspect the bags but every mutation goes through execute().
func player_bag() -> Bag:
	return _player


# @read-only: same contract as player_bag().
func stock_bag() -> Bag:
	return _stock


func stock_quantity(item_id: String) -> int:
	return _quantity_in(_stock, item_id)


func offers() -> Array[Dictionary]:
	if _book == null:
		var empty: Array[Dictionary] = []
		return empty
	return _book.offers()


func player_quantity(item_id: String) -> int:
	return _quantity_in(_player, item_id)


func max_quantity(item_id: String, buying: bool) -> int:
	if not is_configured() or not _book.has_offer(item_id):
		return 0
	var offer := _book.offer(item_id)
	var available := stock_quantity(item_id) if buying else player_quantity(item_id)
	var limit := mini(int(offer["max_quantity"]), available)
	var unit_price := int(offer["buy" if buying else "sell"])
	if unit_price > 0:
		var credits := _player_credits if buying else _merchant_credits
		limit = mini(limit, credits / unit_price)
	var definition := _items.definition(item_id)
	if definition.is_empty():
		return 0
	var destination := _player if buying else _stock
	limit = mini(limit, _destination_room(destination, definition))
	return maxi(0, limit)


# A quote never mutates state. `total` is already multiplied by the quantity.
func quote(request: Dictionary) -> Dictionary:
	var output := {"accepted": false, "reason": Result.NOT_CONFIGURED,
		"item_id": "", "buying": false, "quantity": 0, "unit_price": 0,
		"total": 0, "player_credits_after": _player_credits}
	if not is_configured():
		return output
	if not _valid_request(request):
		output["reason"] = Result.INVALID_REQUEST
		return output
	var item_id: String = request["item_id"]
	var quantity: int = request["quantity"]
	var buying: bool = request["buying"]
	output["item_id"] = item_id
	output["buying"] = buying
	output["quantity"] = quantity
	if not _book.has_offer(item_id):
		output["reason"] = Result.NOT_TRADED
		return output
	var offer := _book.offer(item_id)
	var unit_price := int(offer["buy" if buying else "sell"])
	output["unit_price"] = unit_price
	if quantity <= 0 or quantity > int(offer["max_quantity"]):
		output["reason"] = Result.INVALID_QUANTITY
		return output
	var total := unit_price * quantity
	output["total"] = total
	output["player_credits_after"] = _player_credits - total if buying \
		else _player_credits + total
	if buying and quantity > stock_quantity(item_id):
		output["reason"] = Result.OUT_OF_STOCK
		return output
	if not buying and quantity > player_quantity(item_id):
		output["reason"] = Result.INSUFFICIENT_ITEMS
		return output
	if buying and total > _player_credits:
		output["reason"] = Result.INSUFFICIENT_CREDITS
		return output
	if not buying and total > _merchant_credits:
		output["reason"] = Result.MERCHANT_INSUFFICIENT_CREDITS
		return output
	if buying and total > MAX_CREDITS - _merchant_credits:
		output["reason"] = Result.BALANCE_LIMIT
		return output
	if not buying and total > MAX_CREDITS - _player_credits:
		output["reason"] = Result.BALANCE_LIMIT
		return output
	# The preview must not promise a trade the bag cannot hold; max_quantity
	# owns the capacity and weight estimate, the transfer remains the authority.
	if quantity > max_quantity(item_id, buying):
		output["reason"] = Result.INVENTORY_LIMIT
		return output
	output["accepted"] = true
	output["reason"] = Result.ACCEPTED
	return output


# Local authoritative transaction: no yield between item transfer and settlement.
# @pre quote(request).accepted is true. Re-validated here, never trusted from UI.
func execute(request: Dictionary) -> Result:
	var priced := quote(request)
	if not priced["accepted"]:
		return priced["reason"]
	var item_id: String = request["item_id"]
	var quantity: int = request["quantity"]
	var buying: bool = request["buying"]
	if buying:
		last_transfer = _stock.transfer_item_auto(_player, item_id, quantity,
			_next_instance_id)
	else:
		last_transfer = _player.transfer_item_auto(_stock, item_id, quantity,
			_next_instance_id)
	if last_transfer != Bag.Result.ACCEPTED:
		return Result.TRANSFER_REFUSED
	var total: int = priced["total"]
	if buying:
		_player_credits -= total
		_merchant_credits += total
	else:
		_player_credits += total
		_merchant_credits -= total
	_next_instance_id += quantity + 1
	return Result.ACCEPTED


func _valid_request(request: Dictionary) -> bool:
	if not request.get("item_id") is String or String(request["item_id"]).is_empty():
		return false
	if not request.get("quantity") is int:
		return false
	if not request.get("buying") is bool:
		return false
	return true


func _quantity_in(bag: Bag, item_id: String) -> int:
	if bag == null:
		return 0
	var total: int = 0
	for index in range(bag.capacity()):
		var stack := bag.slot(index)
		if not stack.is_empty() and stack["item_id"] == item_id:
			total += int(stack["quantity"])
	return total


func _destination_room(destination: Bag, definition: Dictionary) -> int:
	var unit_weight := int(definition["weight_grams"])
	var max_stack := int(definition["max_stack"])
	var item_id: String = definition["id"]
	var units: int = 0
	var free_slots: int = 0
	for index in range(destination.capacity()):
		var stack := destination.slot(index)
		if stack.is_empty():
			free_slots += 1
		elif stack["item_id"] == item_id \
				and int(stack["unit_weight_grams"]) == unit_weight:
			units += maxi(0, max_stack - int(stack["quantity"]))
	var weight_room := (destination.max_weight_grams() - destination.weight_grams()) / unit_weight
	return mini(units + free_slots * max_stack, weight_room)


func _seed_offer(stock: Bag, items: Catalog, offer: Dictionary, next_instance_id: int) -> int:
	var item_id: String = offer["item_id"]
	var definition := items.definition(item_id)
	if definition.is_empty():
		return -1
	var remaining: int = int(offer["stock"])
	while remaining > 0:
		var amount := mini(remaining, int(definition["max_stack"]))
		var slot := stock.first_free_slot()
		if slot < 0:
			return -1
		if stock.insert(slot, next_instance_id, item_id, amount) != Bag.Result.ACCEPTED:
			return -1
		next_instance_id += 1
		remaining -= amount
	return next_instance_id
