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
	_check_split_merge(catalog)
	_check_cross_container(catalog)
	_check_rejections(catalog)
	print("Inventory transfers: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_split_merge(catalog: Catalog) -> void:
	var bag := _bag(catalog, 3, 30000)
	_expect(bag.insert(0, 1, "lab_component", 10) == R.ACCEPTED, "Initial stack")
	_expect(bag.transfer_to(bag, 0, 1, 1, 4, 2) == R.ACCEPTED, "Split creates new identity")
	_expect(bag.slot(0).get("quantity") == 6 and bag.slot(1).get("quantity") == 4, "Split conserves units")
	_expect(bag.find_instance(1) == 0 and bag.find_instance(2) == 1, "Both identities retained")
	_expect(bag.weight_grams() == 1500, "Split conserves weight")
	_expect(bag.transfer_to(bag, 1, 0, 2, 2) == R.ACCEPTED, "Partial merge")
	_expect(bag.slot(0).get("quantity") == 8 and bag.slot(1).get("quantity") == 2, "Partial merge quantities")
	_expect(bag.transfer_to(bag, 1, 0, 2, 2) == R.ACCEPTED, "Full merge")
	_expect(bag.slot(0).get("quantity") == 10 and bag.find_instance(1) == 0, "Destination identity survives")
	_expect(bag.slot(1).is_empty() and bag.find_instance(2) == -1, "Source identity retired")
	_expect(bag.transfer_to(bag, 0, 2, 1, 10) == R.ACCEPTED and bag.find_instance(1) == 2,
		"Full move retains identity")
	_expect(bag.weight_grams() == 1500, "Total weight preserved")


func _check_cross_container(catalog: Catalog) -> void:
	var bag := _bag(catalog, 2, 30000)
	var crate := _bag(catalog, 2, 1000)
	_expect(bag.insert(0, 10, "lab_bandage", 5) == R.ACCEPTED, "Source contains five bandages")
	_expect(bag.transfer_to(crate, 0, 0, 10, 2, 11) == R.ACCEPTED, "Partial transfer creates stack")
	_expect(bag.slot(0).get("quantity") == 3 and crate.slot(0).get("quantity") == 2, "Partial transfer conserves units")
	_expect(bag.weight_grams() == 150 and crate.weight_grams() == 100, "Weight moves between containers")
	_expect(bag.transfer_to(crate, 0, 0, 10, 3) == R.ACCEPTED, "Cross-container merge")
	_expect(bag.weight_grams() == 0 and crate.weight_grams() == 250, "Full merge conserves total weight")
	_expect(crate.find_instance(11) == 0 and bag.find_instance(10) == -1, "Only destination identity survives")
	_expect(crate.transfer_to(bag, 0, 1, 11, 5) == R.ACCEPTED, "Transfer complete stack back")
	_expect(bag.find_instance(11) == 1 and crate.slot(0).is_empty(), "Full transfer preserves identity")
	_expect(crate.weight_grams() == 0 and bag.weight_grams() == 250, "Return transfer conserves weight")


func _check_rejections(catalog: Catalog) -> void:
	var bag := _bag(catalog, 4, 30000)
	var crate := _bag(catalog, 2, 100)
	_expect(bag.insert(0, 20, "lab_component", 10) == R.ACCEPTED, "Source stack")
	_expect(bag.insert(1, 21, "lab_component", 19) == R.ACCEPTED, "Nearly full stack")
	_expect(bag.insert(2, 22, "lab_tool", 1) == R.ACCEPTED, "Different item")
	var initial := bag.weight_grams()
	_expect(bag.transfer_to(bag, 0, 0, 20, 1, 23) == R.INVALID_SLOT, "Same slot rejected")
	_expect(bag.transfer_to(bag, 0, 4, 20, 1, 23) == R.INVALID_SLOT, "Invalid destination")
	_expect(bag.transfer_to(bag, 0, 3, 99, 1, 23) == R.INVALID_INSTANCE, "Stale source ID")
	_expect(bag.transfer_to(bag, 0, 3, 20, 0, 23) == R.INVALID_QUANTITY, "Zero quantity")
	_expect(bag.transfer_to(bag, 0, 3, 20, 11, 23) == R.INVALID_QUANTITY, "Excess quantity")
	_expect(bag.transfer_to(bag, 0, 3, 20, 1) == R.INVALID_INSTANCE, "Split without new ID")
	_expect(bag.transfer_to(bag, 0, 3, 20, 1, 21) == R.INVALID_INSTANCE, "Duplicate split ID")
	_expect(bag.transfer_to(bag, 0, 1, 20, 2) == R.INVALID_QUANTITY, "Stack limit rejects entire transfer")
	_expect(bag.transfer_to(bag, 0, 2, 20, 1) == R.INCOMPATIBLE_STACK, "Different items cannot merge")
	_expect(bag.transfer_to(crate, 0, 0, 20, 1, 23) == R.TOO_HEAVY, "Weight limit rejects entire transfer")
	_expect(crate.insert(0, 23, "lab_bandage", 1) == R.ACCEPTED, "Destination test stack")
	_expect(bag.transfer_to(crate, 0, 1, 20, 1, 23) == R.INVALID_INSTANCE, "ID already present in destination")
	_expect(bag.slot(0).get("quantity") == 10 and bag.slot(1).get("quantity") == 19,
		"All rejected transfers leave source quantities intact")
	_expect(bag.slot(3).is_empty() and bag.weight_grams() == initial, "Rejected transfers preserve source weight and free slots")
	_expect(crate.slot(1).is_empty() and crate.weight_grams() == 50, "Rejected transfers preserve destination")
	var other_catalog := Catalog.new()
	_expect(other_catalog.load_file("res://systems/inventory/lab_items.json") == OK, "Second catalog loads")
	var other := _bag(other_catalog, 1, 30000)
	_expect(bag.transfer_to(other, 0, 0, 20, 10) == R.CATALOG_MISMATCH, "Containers require common catalog")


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
