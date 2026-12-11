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
	print("Inventory: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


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
