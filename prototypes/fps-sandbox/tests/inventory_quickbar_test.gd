extends SceneTree

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Container = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")
const R = Quickbar.Result
const C = Container.Result

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	var catalog := Catalog.new()
	if not _expect(catalog.load_file("res://systems/inventory/lab_items.json") == OK, "Fixture loads"):
		quit(1)
		return
	_check_bindings(catalog)
	_check_lifecycle(catalog)
	print("Inventory quickbar: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_bindings(catalog: Catalog) -> void:
	var bag := _bag(catalog)
	var bar := Quickbar.new(bag)
	_expect(Quickbar.SLOT_COUNT == 6, "Six reference slots")
	_expect(bar.resolve(0).is_empty() and bar.resolve(5).is_empty(), "Starts empty")
	_expect(bag.insert(0, 1, "lab_pistol", 1) == C.ACCEPTED, "Weapon inserted")
	_expect(bag.insert(1, 2, "lab_bandage", 5) == C.ACCEPTED, "Bandages inserted")
	_expect(bag.insert(2, 3, "lab_tool", 1) == C.ACCEPTED, "Tool inserted")
	_expect(bag.insert(3, 4, "lab_shield_cell", 2) == C.ACCEPTED, "Shield inserted")
	_expect(bag.insert(4, 5, "lab_pistol", 1) == C.ACCEPTED, "Second weapon inserted")
	_expect(bag.insert(5, 6, "lab_component", 1) == C.ACCEPTED, "Resource inserted")
	var weight := bag.weight_grams()
	_expect(bar.bind_slot(-1, 1) == R.INVALID_SLOT and bar.bind_slot(6, 1) == R.INVALID_SLOT, "Bounds enforced")
	_expect(bar.bind_slot(0, 99) == R.INVALID_INSTANCE and bar.bind_slot(0, 0) == R.INVALID_INSTANCE, "Unknown ID refused")
	for index in range(6):
		var expected_id: int = [1, 5, 3, 2, 4, 0][index]
		if expected_id > 0:
			_expect(bar.bind_slot(index, expected_id) == R.ACCEPTED, "Specialized slot accepts matching category")
	_expect(bar.bind_slot(0, 2) == R.INCOMPATIBLE_CATEGORY, "Medical item refused in weapon slot")
	_expect(bar.bind_slot(5, 6) == R.INCOMPATIBLE_CATEGORY, "Free slot excludes non-usable resource")
	_expect(bar.resolve(0).get("instance_id") == 1 and bar.resolve(3).get("quantity") == 5, "Rejections preserve references")
	_expect(bag.move(0, 6) == C.ACCEPTED and bar.resolve(0).get("instance_id") == 1, "Binding follows move")
	_expect(bag.move(6, 1) == C.ACCEPTED and bar.resolve(0).get("instance_id") == 1
		and bar.resolve(3).get("instance_id") == 2, "Bindings follow swap")
	_expect(bar.exchange(0, 1) == R.ACCEPTED and bar.resolve(0).get("instance_id") == 5
		and bar.resolve(1).get("instance_id") == 1, "Weapon shortcuts swap")
	_expect(bar.exchange(0, 3) == R.INCOMPATIBLE_CATEGORY and bar.resolve(0).get("instance_id") == 5
		and bar.resolve(3).get("instance_id") == 2, "Incompatible exchange changes neither binding")
	_expect(bar.bind_slot(5, 2) == R.ACCEPTED and bar.resolve(3).is_empty(), "Free slot accepts medical and moves reference")
	_expect(bar.exchange(5, 2) == R.INCOMPATIBLE_CATEGORY, "Free to specialized incompatible exchange refused")
	_expect(bar.exchange(5, 3) == R.ACCEPTED and bar.resolve(3).get("instance_id") == 2, "Compatible move from free slot")
	_expect(bar.exchange(5, 0) == R.UNBOUND and bar.exchange(3, 6) == R.INVALID_SLOT, "Invalid exchange refused")
	var snapshot := bar.resolve(3)
	snapshot["quantity"] = 999
	_expect(bar.resolve(3).get("quantity") == 5, "Read snapshot cannot mutate stack")
	_expect(bar.clear_slot(3) == R.ACCEPTED and bar.resolve(3).is_empty(), "Unbind only clears reference")
	_expect(bar.clear_slot(6) == R.INVALID_SLOT, "Invalid clear refused")
	_expect(bag.weight_grams() == weight and bag.find_instance(2) >= 0, "Binding never changes inventory")


func _check_lifecycle(catalog: Catalog) -> void:
	var bag := _bag(catalog)
	var crate := _bag(catalog)
	var bar := Quickbar.new(bag)
	_expect(bag.insert(0, 10, "lab_bandage", 5) == C.ACCEPTED, "Initial stack")
	_expect(bar.bind_slot(3, 10) == R.ACCEPTED, "Original stack bound")
	_expect(bag.transfer_to(bag, 0, 1, 10, 2, 11) == C.ACCEPTED, "Split stack")
	bar.reconcile()
	_expect(bar.resolve(3).get("instance_id") == 10 and bar.resolve(3).get("quantity") == 3, "Split keeps original binding and live quantity")
	_expect(bar.bind_slot(5, 11) == R.ACCEPTED, "New stack independently bound")
	_expect(bag.transfer_to(bag, 1, 0, 11, 2) == C.ACCEPTED, "Merge stacks")
	bar.reconcile()
	_expect(bar.resolve(5).is_empty() and bar.resolve(3).get("quantity") == 5, "Retired source binding clears")
	_expect(bag.transfer_to(crate, 0, 0, 10, 5) == C.ACCEPTED, "Transfer out")
	bar.reconcile()
	_expect(bar.resolve(3).is_empty() and bar.exchange(3, 2) == R.UNBOUND, "Missing binding cleared")
	_expect(crate.transfer_to(bag, 0, 2, 10, 5) == C.ACCEPTED, "Return same instance")
	_expect(bar.resolve(3).is_empty(), "Cleared binding does not revive")
	_expect(bar.bind_slot(3, 10) == R.ACCEPTED, "Returned item can be rebound")
	_expect(not bag.remove(2).is_empty(), "Remove entire stack")
	bar.reconcile()
	_expect(bar.resolve(3).is_empty() and bar.exchange(3, 4) == R.UNBOUND, "Removal clears binding")


func _bag(catalog: Catalog) -> Container:
	var bag := Container.new()
	_expect(bag.configure(catalog, 16, 30000) == OK, "Test bag configured")
	return bag


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
	return condition
