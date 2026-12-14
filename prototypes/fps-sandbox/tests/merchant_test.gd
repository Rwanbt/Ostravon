extends SceneTree

## Merchant V0.1 economy and atomicity. No scene, no UI: prices, stock, funds,
## quantity and inventory refusals are exercised directly against the same
## modules the shop uses. Every refusal compares both bags and both balances.

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Book = preload("res://systems/merchant/merchant_catalog.gd")
const Economy = preload("res://systems/merchant/merchant_economy.gd")

const ITEM_PATH := "res://systems/inventory/lab_items.json"
const BOOK_PATH := "res://systems/merchant/merchant_catalog.json"
const BASE_TOTAL_CREDITS: int = 5250

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var items := Catalog.new()
	_expect(items.load_file(ITEM_PATH) == OK, "Item catalog loads")
	var book := Book.new()
	_expect(book.load_file(BOOK_PATH, items) == OK, "Merchant catalog loads")
	_expect(book.last_error.is_empty(), "Merchant catalog has no error")
	_check_catalog(book)
	_check_catalog_rejection(items, book)
	_check_seeded_economy(items, book)
	_check_buy_and_merge(items, book)
	_check_sell(items, book)
	_check_multi_stack_sell(items, book)
	_check_refusals(items, book)
	_check_repeated_cycle(items, book)
	_check_quantity_primitive(items)
	_finish()


func _check_catalog(book: Book) -> void:
	_expect(book.currency == "crédits", "Currency is crédits")
	_expect(book.size() == 8, "Eight traded items")
	_expect(book.player_credits == 250, "Player starts with 250 credits")
	_expect(book.merchant_credits == 5000, "Merchant starts with 5000 credits")
	_expect(book.stock_slots == 24, "Stock slot count")
	_expect(book.stock_weight_grams == 120000, "Stock weight")
	var expected := {
		"lab_wood": [8, 4, 20, 10],
		"lab_stone": [6, 3, 20, 10],
		"lab_iron_ore": [20, 12, 12, 5],
		"lab_axe": [100, 50, 1, 1],
		"lab_pickaxe": [100, 50, 1, 1],
		"lab_bandage": [25, 12, 8, 5],
		"lab_pistol": [200, 100, 1, 1],
		"lab_ammo": [2, 1, 60, 20],
	}
	for item_id: String in expected:
		var row: Array = expected[item_id]
		_expect(book.buy_price(item_id) == int(row[0]), "Buy price %s" % item_id)
		_expect(book.sell_price(item_id) == int(row[1]), "Sell price %s" % item_id)
		_expect(book.stock_seed(item_id) == int(row[2]), "Stock %s" % item_id)
		_expect(book.max_trade_quantity(item_id) == int(row[3]), "Trade limit %s" % item_id)
	_expect(not book.has_offer("lab_smg"), "Unavailable weapon has no offer")


func _check_catalog_rejection(items: Catalog, book: Book) -> void:
	var before := book.size()
	var bad := """{"schema_version":1,"currency":"crédits","player_credits":1,
		"merchant_credits":1,"stock_slots":1,"stock_weight_grams":1000,
		"items":[{"item_id":"lab_wood","buy":4,"sell":8,"stock":1,"max_quantity":1}]}"""
	_expect(book.load_json(bad, items) != OK, "Sell above buy is rejected")
	_expect(book.size() == before, "Rejected catalog leaves the previous book intact")
	_expect(not book.last_error.is_empty(), "Rejected catalog explains itself")


func _check_seeded_economy(items: Catalog, book: Book) -> void:
	var player := _bag(items, 20, 30000)
	var economy := _economy(items, book, player)
	_expect(economy != null, "Economy configures")
	if economy == null:
		return
	_expect(economy.player_credits() == 250, "Seeded player balance")
	_expect(economy.merchant_credits() == 5000, "Seeded merchant balance")
	_expect(economy.total_credits() == BASE_TOTAL_CREDITS, "Money total is conserved")
	_expect(economy.stock_quantity("lab_wood") == 20, "Seeded wood stock")
	_expect(economy.stock_quantity("lab_bandage") == 8, "Seeded bandage stock")
	_expect(_used_slots(economy.stock_bag()) == 9, "Bandages split in two stock slots")
	_expect(economy.stock_bag().capacity() == 24, "Stock capacity from the catalog")


func _check_buy_and_merge(items: Catalog, book: Book) -> void:
	var player := _bag(items, 20, 30000)
	var economy := _economy(items, book, player)
	if economy == null:
		return
	var priced := economy.quote({"item_id": "lab_wood", "quantity": 4, "buying": true})
	_expect(priced["accepted"] and priced["unit_price"] == 8 and priced["total"] == 32,
		"Quote prices four wood at 32 credits")
	_expect(priced["player_credits_after"] == 218, "Quote previews the resulting balance")
	_expect(economy.execute({"item_id": "lab_wood", "quantity": 4, "buying": true})
		== Economy.Result.ACCEPTED, "Buy four wood")
	_expect(economy.player_credits() == 218, "Player paid 32 credits")
	_expect(economy.merchant_credits() == 5032, "Merchant received 32 credits")
	_expect(economy.stock_quantity("lab_wood") == 16, "Stock decremented")
	_expect(economy.player_quantity("lab_wood") == 4, "Player received four units")
	_expect(economy.total_credits() == BASE_TOTAL_CREDITS, "Buy conserves money")
	_expect(_total_item(economy, "lab_wood") == 20, "Buy conserves wood units")
	var moved := _stack_for(player, "lab_wood")
	_expect(int(moved["quantity"]) == 4 and int(moved["instance_id"]) == 700000,
		"Partial buy allocates one authority instance ID")
	_expect(_unique_ids(economy), "No duplicate instance ID after a split buy")
	var pistol_max := economy.max_quantity("lab_pistol", true)
	_expect(pistol_max == 1, "Tool purchase is capped to one (got %d)" % pistol_max)
	_expect(economy.execute({"item_id": "lab_wood", "quantity": 6, "buying": true})
		== Economy.Result.ACCEPTED, "Buy six more wood")
	var merged := _stack_for(player, "lab_wood")
	_expect(int(merged["quantity"]) == 10 and int(merged["instance_id"]) == 700000,
		"Compatible stack absorbs the second buy")
	_expect(_unique_ids(economy), "No duplicate instance ID after a merge")
	_expect(economy.max_quantity("lab_wood", true) == 10, "Buy maximum follows stock and cap")


func _check_sell(items: Catalog, book: Book) -> void:
	var player := _bag(items, 20, 30000)
	_expect(player.insert(0, 1, "lab_wood", 6) == Bag.Result.ACCEPTED, "Seed sell wood")
	var economy := _economy(items, book, player)
	if economy == null:
		return
	_expect(economy.execute({"item_id": "lab_wood", "quantity": 4, "buying": false})
		== Economy.Result.ACCEPTED, "Sell four wood")
	_expect(economy.player_credits() == 266, "Player received 16 credits")
	_expect(economy.merchant_credits() == 4984, "Merchant paid 16 credits")
	_expect(economy.player_quantity("lab_wood") == 2, "Player keeps the remainder")
	_expect(economy.stock_quantity("lab_wood") == 24, "Sold wood enters the stock")
	_expect(_total_item(economy, "lab_wood") == 26, "Sell conserves wood units")
	_expect(economy.total_credits() == BASE_TOTAL_CREDITS, "Sell conserves money")
	_expect(_unique_ids(economy), "No duplicate instance ID after a partial sell")


func _check_multi_stack_sell(items: Catalog, book: Book) -> void:
	var player := _bag(items, 20, 30000)
	_expect(player.insert(0, 1, "lab_ammo", 10) == Bag.Result.ACCEPTED, "Seed ammo stack one")
	_expect(player.insert(1, 2, "lab_ammo", 10) == Bag.Result.ACCEPTED, "Seed ammo stack two")
	var economy := _economy(items, book, player)
	if economy == null:
		return
	_expect(economy.execute({"item_id": "lab_ammo", "quantity": 15, "buying": false})
		== Economy.Result.ACCEPTED, "Sell across two player stacks")
	_expect(economy.player_quantity("lab_ammo") == 5, "Player keeps the leftover")
	_expect(economy.stock_quantity("lab_ammo") == 75, "Stock received the whole amount")
	_expect(_total_item(economy, "lab_ammo") == 80, "Cross-stack sell conserves units")
	_expect(_unique_ids(economy), "No duplicate instance ID after a cross-stack sell")


func _check_refusals(items: Catalog, book: Book) -> void:
	var player := _bag(items, 20, 30000)
	var economy := _economy(items, book, player)
	if economy == null:
		return
	_expect(economy.execute({"item_id": "lab_pistol", "quantity": 1, "buying": true})
		== Economy.Result.ACCEPTED, "Buy the only affordable pistol")
	_expect(_refused(economy, {"item_id": "lab_wood", "quantity": 10, "buying": true},
			Economy.Result.INSUFFICIENT_CREDITS), "Wood buy is refused for funds")
	_expect(economy.player_credits() == 50, "Refused funds left the balance alone")

	var stock_economy := _economy(items, book, _bag(items, 20, 30000))
	if stock_economy != null:
		_expect(stock_economy.execute({"item_id": "lab_wood", "quantity": 10,
			"buying": true}) == Economy.Result.ACCEPTED, "Empty the wood stock")
		_expect(stock_economy.execute({"item_id": "lab_wood", "quantity": 10,
			"buying": true}) == Economy.Result.ACCEPTED, "Second wood purchase")
		_expect(_refused(stock_economy, {"item_id": "lab_wood", "quantity": 1,
			"buying": true}, Economy.Result.OUT_OF_STOCK), "Empty stock refuses a buy")

	var quantity_economy := _economy(items, book, _bag(items, 20, 30000))
	if quantity_economy != null:
		_expect(_refused(quantity_economy, {"item_id": "lab_wood", "quantity": 0,
			"buying": true}, Economy.Result.INVALID_QUANTITY), "Zero quantity is refused")
		_expect(_refused(quantity_economy, {"item_id": "lab_wood", "quantity": 11,
			"buying": true}, Economy.Result.INVALID_QUANTITY), "Above catalog cap is refused")
		_expect(_refused(quantity_economy, {"item_id": "lab_wood", "quantity": 1,
			"buying": false}, Economy.Result.INSUFFICIENT_ITEMS), "Selling an absent item is refused")
		_expect(_refused(quantity_economy, {"item_id": "lab_component", "quantity": 1,
			"buying": true}, Economy.Result.NOT_TRADED), "Untraded item is refused")
		_expect(_refused(quantity_economy, {"quantity": 1, "buying": true},
			Economy.Result.INVALID_REQUEST), "Malformed request is refused")

	var full_player := _bag(items, 1, 30000)
	_expect(full_player.insert(0, 1, "lab_axe", 1) == Bag.Result.ACCEPTED, "Fill the bag")
	var full_economy := _economy(items, book, full_player)
	if full_economy != null:
		_expect(full_economy.max_quantity("lab_wood", true) == 0, "Full bag offers no room")
		_expect(_refused(full_economy, {"item_id": "lab_wood", "quantity": 1,
			"buying": true}, Economy.Result.INVENTORY_LIMIT), "Full bag refuses the buy")

	var heavy_player := _bag(items, 20, 500)
	var heavy_economy := _economy(items, book, heavy_player)
	if heavy_economy != null:
		_expect(heavy_economy.max_quantity("lab_stone", true) == 0, "Weight leaves no room")
		_expect(_refused(heavy_economy, {"item_id": "lab_stone", "quantity": 1,
			"buying": true}, Economy.Result.INVENTORY_LIMIT), "Weight refuses the buy")

	var poor_book := Book.new()
	_expect(poor_book.load_file(BOOK_PATH, items) == OK, "Poor merchant catalog loads")
	poor_book.merchant_credits = 10
	var seller_player := _bag(items, 20, 30000)
	_expect(seller_player.insert(0, 1, "lab_wood", 4) == Bag.Result.ACCEPTED,
		"Seed seller wood")
	var poor_economy := _economy(items, poor_book, seller_player)
	if poor_economy != null:
		_expect(_refused(poor_economy, {"item_id": "lab_wood", "quantity": 4,
			"buying": false}, Economy.Result.MERCHANT_INSUFFICIENT_CREDITS),
			"Poor merchant refuses to buy")
		_expect(poor_economy.player_quantity("lab_wood") == 4, "Refused sale leaves the bag alone")


func _check_repeated_cycle(items: Catalog, book: Book) -> void:
	var player := _bag(items, 20, 30000)
	var economy := _economy(items, book, player)
	if economy == null:
		return
	for _cycle in range(40):
		_expect_quiet(economy.execute({"item_id": "lab_wood", "quantity": 1,
			"buying": true}) == Economy.Result.ACCEPTED)
		_expect_quiet(economy.execute({"item_id": "lab_wood", "quantity": 1,
			"buying": false}) == Economy.Result.ACCEPTED)
	_expect(economy.player_credits() == 90, "Forty buy/sell cycles settle at 90 credits")
	_expect(economy.merchant_credits() == 5160, "Merchant balance mirrors the player")
	_expect(economy.total_credits() == BASE_TOTAL_CREDITS, "Cycles conserve money")
	_expect(economy.player_quantity("lab_wood") == 0, "Cycles leave no player wood")
	_expect(economy.stock_quantity("lab_wood") == 20, "Cycles leave the stock unchanged")
	_expect(_unique_ids(economy), "Cycles create no duplicate item")
	_expect(_used_slots(economy.stock_bag()) == 9, "Cycles create no extra stock stack")


func _check_quantity_primitive(items: Catalog) -> void:
	var source := _bag(items, 4, 30000)
	_expect(source.insert(0, 1, "lab_wood", 6) == Bag.Result.ACCEPTED, "Seed primitive source")
	var destination := _bag(items, 2, 30000)
	_expect(source.transfer_item_auto(destination, "lab_wood", 4, 900001)
		== Bag.Result.ACCEPTED, "Quantity primitive moves a partial stack")
	_expect(source.slot(0)["quantity"] == 2, "Source keeps its remainder")
	_expect(destination.slot(0)["quantity"] == 4
		and int(destination.slot(0)["instance_id"]) == 900001, "Destination gets the new identity")
	_expect(source.transfer_item_auto(destination, "lab_wood", 1, 900002)
		== Bag.Result.ACCEPTED, "Quantity primitive merges the rest")
	_expect(destination.slot(0)["quantity"] == 5, "Compatible destination merged")

	var blocked := _bag(items, 1, 30000)
	_expect(blocked.insert(0, 1, "lab_stone", 1) == Bag.Result.ACCEPTED, "Fill blocked bag")
	var before := _bag_snapshot(blocked)
	_expect(source.transfer_item_auto(blocked, "lab_wood", 1, 900003)
		== Bag.Result.OCCUPIED, "Quantity primitive refuses a full destination")
	_expect(_bag_snapshot(blocked) == before, "Blocked destination is untouched")

	var heavy := _bag(items, 2, 400)
	_expect(source.transfer_item_auto(heavy, "lab_wood", 1, 900004)
		== Bag.Result.TOO_HEAVY, "Quantity primitive refuses overweight")
	_expect(heavy.weight_grams() == 0, "Overweight destination is untouched")
	_expect(source.transfer_item_auto(source, "lab_wood", 1, 900005)
		== Bag.Result.INVALID_SELECTION, "Self transfer is refused")
	_expect(source.transfer_item_auto(destination, "lab_wood", 0, 900006)
		== Bag.Result.INVALID_QUANTITY, "Zero transfer is refused")
	_expect(source.transfer_item_auto(destination, "lab_wood", 99, 900007)
		== Bag.Result.INVALID_QUANTITY, "Over-source transfer is refused")


func _refused(economy: Economy, request: Dictionary, reason: int) -> bool:
	var player_before := _bag_snapshot(economy.player_bag())
	var stock_before := _bag_snapshot(economy.stock_bag())
	var player_credits := economy.player_credits()
	var merchant_credits := economy.merchant_credits()
	var result := economy.execute(request)
	var unchanged := _bag_snapshot(economy.player_bag()) == player_before \
		and _bag_snapshot(economy.stock_bag()) == stock_before \
		and economy.player_credits() == player_credits \
		and economy.merchant_credits() == merchant_credits
	_expect(result == reason, "Refusal returns %d instead of %d for %s" % [result, reason, request])
	_expect(unchanged, "Refusal is atomic")
	return true


func _economy(items: Catalog, book: Book, player: Bag) -> Economy:
	var economy := Economy.new()
	var error := economy.configure(player, items, book)
	_expect(error == OK, "Economy configure returns OK")
	return economy if error == OK else null


func _bag(items: Catalog, capacity: int, weight: int) -> Bag:
	var bag := Bag.new()
	_expect(bag.configure(items, capacity, weight) == OK, "Bag configure")
	return bag


func _total_item(economy: Economy, item_id: String) -> int:
	return economy.player_quantity(item_id) + economy.stock_quantity(item_id)


func _stack_for(bag: Bag, item_id: String) -> Dictionary:
	for index in range(bag.capacity()):
		var stack := bag.slot(index)
		if not stack.is_empty() and stack["item_id"] == item_id:
			return stack
	return {}


func _unique_ids(economy: Economy) -> bool:
	var seen: Dictionary[int, bool] = {}
	for bag: Bag in [economy.player_bag(), economy.stock_bag()]:
		for index in range(bag.capacity()):
			var stack := bag.slot(index)
			if stack.is_empty():
				continue
			var identity := int(stack["instance_id"])
			if seen.has(identity):
				return false
			seen[identity] = true
	return true


func _used_slots(bag: Bag) -> int:
	var used: int = 0
	for index in range(bag.capacity()):
		if not bag.slot(index).is_empty():
			used += 1
	return used


func _bag_snapshot(bag: Bag) -> Array:
	var snapshot: Array = []
	for index in range(bag.capacity()):
		snapshot.append(bag.slot(index))
	return snapshot


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("Merchant test failed: %s" % message)


func _expect_quiet(condition: bool) -> void:
	_checks += 1
	if not condition:
		_failures += 1


func _finish() -> void:
	print("Merchant test: %d passed, %d failed" % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
