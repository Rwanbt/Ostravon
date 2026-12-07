class_name InventoryMerchant
extends RefCounted

const Bag = preload("res://systems/inventory/inventory_container.gd")
const Plan = preload("res://systems/inventory/inventory_transfer_plan.gd")
const MAX_CREDITS: int = 1000000000

enum Result { ACCEPTED, NOT_CONFIGURED, UNKNOWN_STACK, NOT_TRADED,
	INSUFFICIENT_CREDITS, BALANCE_LIMIT, TRANSFER_REFUSED }

var _player: Bag
var _stock: Bag
var _prices: Dictionary = {}
var _player_credits: int = 0
var _merchant_credits: int = 0
var last_transfer: Bag.Result = Bag.Result.ACCEPTED


func configure(player: Bag, stock: Bag, prices: Dictionary,
		player_credits: int, merchant_credits: int) -> Error:
	if _player != null:
		return ERR_ALREADY_IN_USE
	if player == null or stock == null or player == stock:
		return ERR_INVALID_PARAMETER
	if player.capacity() <= 0 or stock.capacity() <= 0:
		return ERR_INVALID_PARAMETER
	if player_credits < 0 or player_credits > MAX_CREDITS or merchant_credits < 0 or merchant_credits > MAX_CREDITS:
		return ERR_INVALID_PARAMETER
	if player_credits + merchant_credits > MAX_CREDITS:
		return ERR_INVALID_PARAMETER
	for item: Variant in prices:
		if not item is String or not prices[item] is Dictionary:
			return ERR_INVALID_DATA
		var price: Dictionary = prices[item]
		if not price.get("buy") is int or not price.get("sell") is int:
			return ERR_INVALID_DATA
		if price["sell"] < 1 or price["buy"] < price["sell"] or price["buy"] > MAX_CREDITS:
			return ERR_INVALID_DATA
	_player = player
	_stock = stock
	_prices = prices.duplicate(true)
	_player_credits = player_credits
	_merchant_credits = merchant_credits
	return OK


func player_credits() -> int:
	return _player_credits


func merchant_credits() -> int:
	return _merchant_credits


# Quote the complete stack using merchant-owned price data.
# A negative quote means the item is absent or not traded.
func quote(instance_id: int, buying: bool) -> int:
	if _player == null:
		return -1
	var source := _stock if buying else _player
	var stack := source.slot(source.find_instance(instance_id))
	if stack.is_empty() or not _prices.has(stack["item_id"]):
		return -1
	var price: Dictionary = _prices[stack["item_id"]]
	return int(price["buy" if buying else "sell"]) * int(stack["quantity"])


# Local authoritative transaction: do not yield between item transfer and settlement.
# Network identity, interaction range and request replay are caller responsibilities.
func trade(instance_id: int, buying: bool) -> Result:
	last_transfer = Bag.Result.ACCEPTED
	if _player == null:
		return Result.NOT_CONFIGURED
	var source := _stock if buying else _player
	var destination := _player if buying else _stock
	if source.find_instance(instance_id) < 0:
		return Result.UNKNOWN_STACK
	var cost := quote(instance_id, buying)
	if cost < 0:
		return Result.NOT_TRADED
	var available := _player_credits if buying else _merchant_credits
	if cost > available:
		return Result.INSUFFICIENT_CREDITS
	var recipient := _merchant_credits if buying else _player_credits
	if cost > MAX_CREDITS - recipient:
		return Result.BALANCE_LIMIT
	last_transfer = Plan.transfer(source, destination, [instance_id])
	if last_transfer != Bag.Result.ACCEPTED:
		return Result.TRANSFER_REFUSED
	var delta := -cost if buying else cost
	_player_credits += delta
	_merchant_credits -= delta
	return Result.ACCEPTED
