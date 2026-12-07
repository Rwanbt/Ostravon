extends SceneTree

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Merchant = preload("res://systems/inventory/inventory_merchant.gd")
const R = Merchant.Result
var _failures: int = 0


func _initialize() -> void:
	var catalog := Catalog.new()
	if catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		quit(1)
		return
	var bag := _bag(catalog, 3, 500)
	var stock := _bag(catalog, 4, 30000)
	_expect(bag.insert(0, 1, "lab_bandage", 2) == Bag.Result.ACCEPTED, "Player stack")
	_expect(stock.insert(0, 2, "lab_component", 2) == Bag.Result.ACCEPTED, "Merchant resources")
	_expect(stock.insert(1, 3, "lab_tool", 1) == Bag.Result.ACCEPTED, "Heavy tool")
	_expect(stock.insert(2, 4, "lab_cell", 1) == Bag.Result.ACCEPTED, "Expensive cell")
	_expect(bag.insert(1, 5, "lab_ammo", 1) == Bag.Result.ACCEPTED, "Unpriced stack")
	var merchant := Merchant.new()
	var prices := {"lab_component": {"buy": 20, "sell": 10},
		"lab_bandage": {"buy": 15, "sell": 8},
		"lab_tool": {"buy": 30, "sell": 15},
		"lab_cell": {"buy": 150, "sell": 50}}
	_expect(merchant.configure(bag, stock, prices, 100, 1000) == OK, "Shop configured")
	prices["lab_component"]["buy"] = 1
	_expect(merchant.quote(2, true) == 40, "Price table copied")
	_expect(merchant.trade(4, true) == R.INSUFFICIENT_CREDITS, "Insufficient credits refused")
	_expect(merchant.trade(3, true) == R.TRANSFER_REFUSED and merchant.last_transfer == Bag.Result.TOO_HEAVY, "Overweight refusal")
	_expect(merchant.trade(5, false) == R.NOT_TRADED, "Unpriced item refused")
	_expect(merchant.player_credits() == 100 and merchant.merchant_credits() == 1000, "Failed trades preserve credits")
	_expect(stock.find_instance(3) >= 0 and stock.find_instance(4) >= 0 and bag.weight_grams() == 112, "Failures preserve stock")
	_expect(merchant.trade(2, true) == R.ACCEPTED, "Purchase succeeds")
	_expect(merchant.player_credits() == 60 and merchant.merchant_credits() == 1040, "Payment settled")
	_expect(bag.find_instance(2) >= 0 and stock.find_instance(2) < 0, "Purchased identity transferred")
	_expect(merchant.trade(2, true) == R.UNKNOWN_STACK, "Repeat purchase refused")
	_expect(merchant.trade(1, false) == R.ACCEPTED, "Sale succeeds")
	_expect(merchant.player_credits() == 76 and merchant.merchant_credits() == 1024, "Sale settled")
	_expect(stock.find_instance(1) >= 0 and bag.find_instance(1) < 0, "Sold identity transferred")
	_expect(merchant.player_credits() + merchant.merchant_credits() == 1100, "Credits conserved")
	_expect(bag.weight_grams() + stock.weight_grams() == 1312, "Item mass conserved")
	_check_capacity(catalog)
	quit(0 if _failures == 0 else 1)


func _check_capacity(catalog: Catalog) -> void:
	var bag := _bag(catalog, 1, 30000)
	var stock := _bag(catalog, 2, 30000)
	_expect(bag.insert(0, 10, "lab_bandage", 1) == Bag.Result.ACCEPTED, "Full player bag")
	_expect(stock.insert(0, 11, "lab_component", 1) == Bag.Result.ACCEPTED, "Stock")
	var merchant := Merchant.new()
	var prices := {"lab_component": {"buy": 20, "sell": 10}, "lab_bandage": {"buy": 15, "sell": 8}}
	_expect(merchant.configure(bag, stock, prices, 100, 0) == OK, "Merchant with no funds")
	_expect(merchant.trade(11, true) == R.TRANSFER_REFUSED and merchant.last_transfer == Bag.Result.OCCUPIED, "Full bag refused")
	_expect(merchant.trade(10, false) == R.INSUFFICIENT_CREDITS, "Merchant cannot afford sale")
	_expect(merchant.player_credits() == 100 and stock.find_instance(11) == 0 and bag.find_instance(10) == 0, "No changes after refusals")


func _bag(catalog: Catalog, capacity: int, weight: int) -> Bag:
	var bag := Bag.new()
	_expect(bag.configure(catalog, capacity, weight) == OK, "Container configured")
	return bag


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
