extends SceneTree

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Drops = preload("res://systems/inventory/inventory_world_drops.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	var catalog := Catalog.new()
	if catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		quit(1)
		return
	var bag := _bag(catalog, 2, 30000)
	var drops := Drops.new(catalog)
	var bar := Quickbar.new(bag)
	_expect(bag.insert(0, 1, "lab_bandage", 5) == Bag.Result.ACCEPTED, "Initial stack")
	_expect(bar.bind_slot(3, 1) == Quickbar.Result.ACCEPTED, "Initial shortcut")
	_expect(drops.drop_stack(bag, 1, Vector3(INF, 0, 0)) == 0, "Invalid placement refused")
	_expect(bag.weight_grams() == 250, "Invalid drop preserves stack")
	var id := drops.drop_stack(bag, 1, Vector3(1, 0, 0))
	bar.reconcile()
	_expect(id > 0 and drops.count() == 1, "Drop registered once")
	_expect(bag.find_instance(1) == -1 and bar.resolve(3).is_empty(), "Drop removes stack and shortcut")
	var snapshot := drops.snapshot(id)
	_expect(snapshot.get("stack", {}).get("quantity") == 5, "World retains quantity")
	_expect(snapshot.get("stack", {}).get("instance_id") == 1, "World retains identity")
	snapshot["stack"]["quantity"] = 999
	_expect(drops.snapshot(id)["stack"]["quantity"] == 5, "Detached snapshot")
	_expect(drops.drop_stack(bag, 1, Vector3.ZERO) == 0, "Repeated drop rejected")
	var full := _bag(catalog, 1, 30000)
	_expect(full.insert(0, 2, "lab_axe", 1) == Bag.Result.ACCEPTED, "Full recipient")
	_expect(not drops.pickup_stack(full, id), "Full bag cannot pick up")
	var heavy := _bag(catalog, 2, 200)
	_expect(not drops.pickup_stack(heavy, id), "Weight limit cannot be bypassed")
	_expect(drops.count() == 1 and drops.snapshot(id)["stack"]["quantity"] == 5, "Failed pickup preserves drop")
	_expect(drops.pickup_stack(bag, id), "Pickup succeeds")
	_expect(bag.weight_grams() == 250 and bag.find_instance(1) >= 0, "Pickup conserves identity and weight")
	_expect(drops.count() == 0 and drops.snapshot(id).is_empty(), "World record removed")
	_expect(not drops.pickup_stack(bag, id), "Repeated pickup rejected")
	var second := drops.drop_stack(bag, 1, Vector3.ZERO)
	_expect(second > id and not drops.pickup_stack(bag, id), "Old drop ID cannot pick up new drop")
	_expect(drops.pickup_stack(bag, second) and bag.weight_grams() == 250, "Round trip conserves quantity")
	_test_automatic_pickup(catalog)
	print("Inventory: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _test_automatic_pickup(catalog: Catalog) -> void:
	var bag := _bag(catalog, 4, 60000)
	var source := _bag(catalog, 1, 60000)
	var drops := Drops.new(catalog)
	for index in range(10):
		var id := _drop_stone(source, drops, 100 + index, 1)
		_expect(drops.pickup_stack(bag, id), "Stone %d is picked up" % (index + 1))
	_expect(bag.slot(0)["quantity"] == 10 and bag.first_free_slot() == 1,
		"Ten stones occupy one slot")
	_expect(bag.insert(1, 200, "lab_stone", 19) == Bag.Result.ACCEPTED, "Second partial pile")
	_expect(bag.insert(2, 201, "lab_iron_ore", 2) == Bag.Result.ACCEPTED, "Incompatible ore")
	var id := _drop_stone(source, drops, 210, 14)
	_expect(drops.pickup_stack(bag, id), "Pickup can fill several compatible piles")
	_expect(bag.slot(0)["quantity"] == 20 and bag.slot(1)["quantity"] == 20
		and bag.slot(2)["quantity"] == 2 and bag.slot(3)["quantity"] == 3,
		"Two capped piles, untouched ore and remainder in a free slot")
	_expect(not drops.pickup_stack(bag, id), "Merged pickup cannot be duplicated")

	var full := _bag(catalog, 1, 60000)
	_expect(full.insert(0, 301, "lab_stone", 19) == Bag.Result.ACCEPTED, "One space left in stack")
	id = _drop_stone(source, drops, 302, 2)
	_expect(not drops.pickup_stack(full, id) and full.slot(0)["quantity"] == 19
		and drops.snapshot(id)["stack"]["quantity"] == 2, "Insufficient slots refuse atomically")
	var heavy := _bag(catalog, 2, 20000)
	_expect(heavy.insert(0, 401, "lab_stone", 19) == Bag.Result.ACCEPTED, "Near weight limit")
	_expect(not drops.pickup_stack(heavy, id) and heavy.slot(0)["quantity"] == 19
		and heavy.first_free_slot() == 1 and drops.snapshot(id)["stack"]["quantity"] == 2,
		"Insufficient weight refuses after a possible partial merge")
	id = _drop_stone(source, drops, 303, 1)
	_expect(drops.pickup_stack(full, id) and full.slot(0)["quantity"] == 20,
		"A compatible slot fills even when the bag has no free cell")

	var marked := _bag(catalog, 2, 60000)
	_expect(marked.insert(0, 501, "lab_stone", 4) == Bag.Result.ACCEPTED, "Marked stone stack")
	marked.get("_slots")[0]["quality"] = "distinct"
	id = _drop_stone(source, drops, 502, 2)
	_expect(drops.pickup_stack(marked, id) and marked.slot(0)["quantity"] == 4
		and marked.slot(0)["quality"] == "distinct" and marked.slot(1)["quantity"] == 2,
		"Different instance properties are preserved in separate stacks")


func _drop_stone(source: Bag, drops: Drops, id: int, amount: int) -> int:
	_expect(source.insert(0, id, "lab_stone", amount) == Bag.Result.ACCEPTED, "Source stack created")
	return drops.drop_stack(source, id, Vector3.ZERO)


func _bag(catalog: Catalog, capacity: int, limit: int) -> Bag:
	var bag := Bag.new()
	_expect(bag.configure(catalog, capacity, limit) == OK, "Container configured")
	return bag


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
