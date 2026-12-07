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
	_check_success(catalog)
	_check_atomic_rejections(catalog)
	print("Inventory group transfers: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_success(catalog: Catalog) -> void:
	var source := _bag(catalog, 4, 30000)
	var destination := _bag(catalog, 4, 30000)
	_expect(source.insert(0, 1, "lab_component", 3) == R.ACCEPTED, "Component stack")
	_expect(source.insert(1, 2, "lab_component", 2) == R.ACCEPTED, "Second component stack")
	_expect(source.insert(2, 3, "lab_bandage", 4) == R.ACCEPTED, "Bandage stack")
	_expect(source.insert(3, 4, "lab_tool", 1) == R.ACCEPTED, "Unselected tool")
	_expect(destination.insert(0, 5, "lab_component", 2) == R.ACCEPTED, "Destination stack")
	var initial := source.weight_grams() + destination.weight_grams()
	var selection: Array[Dictionary] = [_entry(0, 0, 1, 3), _entry(1, 0, 2, 2), _entry(2, 1, 3, 4)]
	_expect(source.transfer_group_to(destination, selection) == R.ACCEPTED, "Batch merges and transfers")
	_expect(destination.slot(0).get("quantity") == 7 and destination.find_instance(5) == 0,
		"Merge retains destination identity")
	_expect(destination.slot(1).get("quantity") == 4 and destination.find_instance(3) == 1,
		"Full move retains source identity")
	_expect(source.slot(0).is_empty() and source.slot(1).is_empty() and source.slot(2).is_empty(),
		"All selected source slots cleared")
	_expect(source.find_instance(4) == 3 and source.weight_grams() == 600, "Unselected item untouched")
	_expect(source.weight_grams() + destination.weight_grams() == initial, "Total weight conserved")
	_expect(source.transfer_group_to(destination, selection) == R.EMPTY_SLOT, "Replayed emptied selection rejected")


func _check_atomic_rejections(catalog: Catalog) -> void:
	var source := _bag(catalog, 3, 30000)
	var destination := _bag(catalog, 2, 500)
	_expect(source.insert(0, 10, "lab_bandage", 2) == R.ACCEPTED, "Light stack")
	_expect(source.insert(1, 11, "lab_tool", 1) == R.ACCEPTED, "Heavy stack")
	_expect(source.insert(2, 12, "lab_component", 1) == R.ACCEPTED, "Third stack")
	var initial := source.weight_grams()
	_expect(source.transfer_group_to(destination, [_entry(0, 0, 10, 2), _entry(1, 1, 11, 1)]) == R.TOO_HEAVY,
		"Second transfer exceeds weight")
	_expect(source.transfer_group_to(destination, [_entry(0, 0, 10, 2), _entry(2, 2, 12, 1)]) == R.INVALID_SLOT,
		"Second destination exceeds capacity")
	_expect(source.transfer_group_to(destination, [_entry(0, 0, 10, 2), _entry(0, 1, 10, 2)]) == R.INVALID_SELECTION,
		"Repeated source rejected")
	_expect(source.transfer_group_to(destination, [_entry(0, 0, 10, 2), _entry(2, 1, 99, 1)]) == R.INVALID_INSTANCE,
		"Stale second identity rejected")
	_expect(source.transfer_group_to(destination, [_entry(0, 0, 10, 1)]) == R.INVALID_QUANTITY,
		"Stale or partial selected quantity rejected")
	_expect(source.transfer_group_to(destination, [{"source": "0"}]) == R.INVALID_SELECTION, "Malformed selection rejected")
	_expect(source.transfer_group_to(destination, []) == R.INVALID_SELECTION, "Empty selection rejected")
	_expect(source.transfer_group_to(source, [_entry(0, 1, 10, 2)]) == R.INVALID_SELECTION, "Same-container batch rejected")
	_expect(source.weight_grams() == initial and source.find_instance(10) == 0 and source.find_instance(11) == 1
		and source.find_instance(12) == 2, "All failures preserve source")
	_expect(destination.weight_grams() == 0 and destination.slot(0).is_empty() and destination.slot(1).is_empty(),
		"All failures preserve destination")
	_expect(source.transfer_group_to(destination, [_entry(0, 0, 10, 2), _entry(2, 1, 12, 1)]) == R.ACCEPTED,
		"Valid selection succeeds after failures")
	_expect(destination.weight_grams() == 250 and source.weight_grams() == 600, "Successful retry conserves weight")


func _entry(source: int, destination: int, id: int, quantity: int) -> Dictionary:
	return {"source": source, "destination": destination, "instance_id": id, "quantity": quantity}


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
