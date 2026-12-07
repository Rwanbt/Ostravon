extends SceneTree

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Plan = preload("res://systems/inventory/inventory_transfer_plan.gd")
var _failures: int = 0


func _initialize() -> void:
	var catalog := Catalog.new()
	if catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		quit(1)
		return
	var source := Bag.new()
	var destination := Bag.new()
	if source.configure(catalog, 4, 30000) != OK or destination.configure(catalog, 2, 500) != OK:
		quit(1)
		return
	_expect(source.insert(0, 1, "lab_bandage", 5) == Bag.Result.ACCEPTED, "Bandages")
	_expect(source.insert(1, 2, "lab_tool", 1) == Bag.Result.ACCEPTED, "Tool")
	_expect(source.insert(2, 3, "lab_ammo", 10) == Bag.Result.ACCEPTED, "Ammo")
	_expect(Plan.transfer(source, destination, [1, 2]) == Bag.Result.TOO_HEAVY, "Batch weight refusal")
	_expect(source.weight_grams() == 970 and destination.weight_grams() == 0, "Failed transfer untouched")
	_expect(Plan.transfer(source, destination, [1, 1]) == Bag.Result.INVALID_SELECTION, "Duplicate identity rejected")
	_expect(Plan.transfer(source, destination, [99]) == Bag.Result.INVALID_INSTANCE, "Missing identity rejected")
	_expect(Plan.transfer(source, destination, Plan.occupied_ids(source)) == Bag.Result.OCCUPIED, "Not enough slots")
	_expect(Plan.transfer(source, destination, [1, 3]) == Bag.Result.ACCEPTED, "Two stacks moved")
	_expect(destination.weight_grams() == 370 and source.weight_grams() == 600, "Weight conserved")
	_expect(Plan.transfer(source, destination, [2]) == Bag.Result.OCCUPIED, "Full destination")
	_expect(Plan.transfer(destination, source, Plan.occupied_ids(destination)) == Bag.Result.ACCEPTED, "Return all")
	_expect(source.weight_grams() == 970 and destination.weight_grams() == 0, "Return conserves weight")
	_expect(Plan.occupied_ids(source).size() == 3, "Three original identities remain")
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
