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
	var bag := _bag(catalog, 4, 30000)
	var drops := Drops.new(catalog)
	var bar := Quickbar.new(bag)
	_expect(bag.insert(0, 1, "lab_bandage", 5) == Bag.Result.ACCEPTED, "Initial bandages")
	_expect(bag.insert(1, 2, "lab_axe", 1) == Bag.Result.ACCEPTED, "Initial tool")
	_expect(bag.insert(2, 3, "lab_component", 12) == Bag.Result.ACCEPTED, "Unselected stack")
	_expect(bar.bind_slot(3, 1) == Quickbar.Result.ACCEPTED, "Medical shortcut")
	_expect(bar.bind_slot(2, 2) == Quickbar.Result.ACCEPTED, "Tool shortcut")
	var initial_weight := bag.weight_grams()
	_expect(drops.drop_group(bag, [1, 1], Vector3.ZERO) == 0, "Duplicate selection refused")
	_expect(drops.drop_group(bag, [1, 99], Vector3.ZERO) == 0, "Missing identity refused")
	_expect(drops.drop_group(bag, [1], Vector3.ZERO) == 0, "Single stack uses single drop")
	_expect(drops.drop_group(bag, [1, 2], Vector3(INF, 0, 0)) == 0, "Invalid placement refused")
	_expect(bag.weight_grams() == initial_weight and drops.count() == 0, "Failed groups preserve source")
	var id := drops.drop_group(bag, [1, 2], Vector3.ZERO)
	bar.reconcile()
	_expect(id > 0 and drops.count() == 1, "One world record owns both stacks")
	_expect(bag.find_instance(1) < 0 and bag.find_instance(2) < 0, "Both selected stacks removed")
	_expect(bag.find_instance(3) == 2, "Unselected stack remains")
	_expect(bar.resolve(2).is_empty() and bar.resolve(3).is_empty(), "Shortcuts cleared")
	var view := drops.snapshot(id)
	_expect(view.get("is_group", false) and view.get("stacks", []).size() == 2, "Group snapshot")
	_expect(view["stacks"][0]["quantity"] == 5 and view["stacks"][1]["instance_id"] == 2, "Contents preserved")
	view["stacks"][0]["quantity"] = 999
	_expect(drops.snapshot(id)["stacks"][0]["quantity"] == 5, "Snapshot cannot change world state")
	_expect(not drops.pickup_stack(bag, id), "Single-stack pickup cannot erase group contents")
	var small := _bag(catalog, 1, 30000)
	var heavy := _bag(catalog, 2, 500)
	_expect(not drops.pickup_group(small, id) and small.weight_grams() == 0, "Insufficient slots rejected")
	_expect(not drops.pickup_group(heavy, id) and heavy.weight_grams() == 0, "Weight rejection is atomic")
	_expect(drops.count() == 1 and drops.snapshot(id)["stacks"].size() == 2, "Rejected pickup preserves group")
	_expect(drops.pickup_group(bag, id), "Group retrieved")
	_expect(bag.weight_grams() == initial_weight and bag.find_instance(1) >= 0 and bag.find_instance(2) >= 0, "Round trip preserves items and weight")
	_expect(drops.count() == 0 and not drops.pickup_group(bag, id), "Repeated pickup refused")
	var single := drops.drop_stack(bag, 1, Vector3.ZERO)
	_expect(single > id and not drops.pickup_group(bag, single), "Group pickup cannot consume single record")
	_expect(drops.pickup_stack(bag, single) and bag.weight_grams() == initial_weight, "Single-drop compatibility")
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
