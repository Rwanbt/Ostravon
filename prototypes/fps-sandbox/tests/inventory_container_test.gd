extends SceneTree

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Container = preload("res://systems/inventory/inventory_container.gd")
const R = Container.Result

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	var catalog := Catalog.new()
	if not _expect(catalog.load_file("res://systems/inventory/lab_items.json") == OK, "Fixture loads"):
		quit(1)
		return
	_check_configuration(catalog)
	_check_capacity(catalog)
	_check_weight(catalog)
	_check_moves(catalog)
	print("Inventory container: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_configuration(catalog: Catalog) -> void:
	var bag := Container.new()
	_expect(bag.insert(0, 1, "lab_component", 1) == R.NOT_CONFIGURED, "Unconfigured insertion refused")
	_expect(bag.configure(null, 16, 30000) != OK, "Missing catalog refused")
	_expect(bag.configure(catalog, 0, 30000) != OK, "Zero capacity refused")
	_expect(bag.configure(catalog, 1025, 30000) != OK, "Excess capacity refused")
	_expect(bag.configure(catalog, 16, -1) != OK, "Negative weight limit refused")
	_expect(bag.configure(catalog, 16, 30000) == OK, "Lab configuration accepted")
	_expect(bag.capacity() == 16 and bag.max_weight_grams() == 30000, "Configured limits retained")
	_expect(bag.weight_grams() == 0 and bag.first_free_slot() == 0, "Empty bag starts at zero weight")
	_expect(bag.configure(catalog, 1, 1) == ERR_ALREADY_IN_USE, "Reconfiguration refused")


func _check_capacity(catalog: Catalog) -> void:
	var bag := _bag(catalog, 2, 30000)
	_expect(bag.insert(-1, 1, "lab_component", 1) == R.INVALID_SLOT, "Negative index refused")
	_expect(bag.insert(2, 1, "lab_component", 1) == R.INVALID_SLOT, "Out of bounds refused")
	_expect(bag.insert(0, 0, "lab_component", 1) == R.INVALID_INSTANCE, "Zero identity refused")
	_expect(bag.insert(0, 1, "missing", 1) == R.UNKNOWN_ITEM, "Unknown item refused")
	_expect(bag.insert(0, 1, "lab_component", 0) == R.INVALID_QUANTITY, "Zero quantity refused")
	_expect(bag.insert(0, 1, "lab_component", 21) == R.INVALID_QUANTITY, "Stack limit enforced")
	_expect(bag.insert(0, 1, "lab_tool", 2) == R.INVALID_QUANTITY, "Non-stackable item limit enforced")
	_expect(bag.weight_grams() == 0 and bag.first_free_slot() == 0, "Rejected inserts leave bag empty")
	_expect(bag.insert(0, 1, "lab_component", 3) == R.ACCEPTED, "Complete stack inserted")
	_expect(bag.insert(1, 1, "lab_component", 1) == R.INVALID_INSTANCE, "Duplicate identity refused")
	_expect(bag.insert(0, 2, "lab_bandage", 1) == R.OCCUPIED, "Occupied slot not overwritten")
	_expect(bag.insert(1, 2, "lab_bandage", 2) == R.ACCEPTED, "Second stack inserted")
	_expect(bag.first_free_slot() == -1 and bag.weight_grams() == 550, "Full bag preserves both stacks")
	_expect(bag.insert(1, 3, "lab_cell", 1) == R.OCCUPIED, "Full bag rejects extra object")
	_expect(bag.slot(0).get("quantity") == 3 and bag.slot(1).get("quantity") == 2, "Rejected insert preserves quantities")


func _check_weight(catalog: Catalog) -> void:
	var bag := _bag(catalog, 3, 500)
	_expect(bag.insert(0, 10, "lab_component", 3) == R.ACCEPTED, "450 grams admitted")
	_expect(bag.insert(1, 11, "lab_bandage", 1) == R.ACCEPTED, "Exact weight limit admitted")
	_expect(bag.weight_grams() == 500, "Weight sum exact")
	_expect(bag.insert(2, 12, "lab_ammo", 1) == R.TOO_HEAVY, "Weight overflow refused with free slot")
	_expect(bag.slot(2).is_empty() and bag.weight_grams() == 500, "Weight rejection atomic")
	var removed := bag.remove(0)
	_expect(removed.get("instance_id") == 10 and removed.get("quantity") == 3, "Remove returns entire stack")
	_expect(bag.weight_grams() == 50 and bag.first_free_slot() == 0, "Remove frees slot and weight")
	_expect(bag.remove(0).is_empty() and bag.remove(-1).is_empty(), "Repeated or invalid removal has no effect")
	_expect(bag.insert(2, 12, "lab_ammo", 10) == R.ACCEPTED and bag.weight_grams() == 170,
		"Previously rejected insertion can succeed after removal")


func _check_moves(catalog: Catalog) -> void:
	var bag := _bag(catalog, 3, 30000)
	_expect(bag.insert(0, 21, "lab_pistol", 1) == R.ACCEPTED, "Weapon inserted")
	_expect(bag.insert(1, 22, "lab_bandage", 4) == R.ACCEPTED, "Bandage stack inserted")
	_expect(bag.move(0, 2) == R.ACCEPTED and bag.find_instance(21) == 2, "Move keeps stable identity")
	_expect(bag.move(2, 1) == R.ACCEPTED and bag.find_instance(21) == 1 and bag.find_instance(22) == 2,
		"Occupied destination swaps stacks")
	_expect(bag.move(1, 1) == R.ACCEPTED, "Self move is a no-op")
	_expect(bag.move(0, 1) == R.EMPTY_SLOT and bag.move(1, 3) == R.INVALID_SLOT, "Invalid moves refused")
	var copy := bag.slot(2)
	copy["quantity"] = 999
	_expect(bag.slot(2).get("quantity") == 4 and bag.weight_grams() == 1300, "Read snapshot cannot mutate container")
	_expect(bag.find_instance(999) == -1 and bag.slot(-1).is_empty(), "Missing identity or slot returns empty")


func _bag(catalog: Catalog, capacity: int, weight: int) -> Container:
	var bag := Container.new()
	_expect(bag.configure(catalog, capacity, weight) == OK, "Test container configured")
	return bag


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
	return condition
