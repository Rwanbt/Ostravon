extends SceneTree

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")
const Equipment = preload("res://systems/inventory/inventory_tool_equipment.gd")
const R = Equipment.Result
var _failures: int = 0


func _initialize() -> void:
	var catalog := Catalog.new()
	if catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		quit(1)
		return
	var bag := Bag.new()
	var crate := Bag.new()
	if bag.configure(catalog, 6, 30000) != OK or crate.configure(catalog, 3, 30000) != OK:
		quit(1)
		return
	_expect(bag.insert(0, 1, "lab_axe", 1) == Bag.Result.ACCEPTED, "Axe")
	_expect(bag.insert(1, 2, "lab_pickaxe", 1) == Bag.Result.ACCEPTED, "Pickaxe")
	_expect(bag.insert(2, 3, "lab_bandage", 2) == Bag.Result.ACCEPTED, "Medical item")
	var bar := Quickbar.new(bag)
	_expect(bar.bind_slot(2, 1) == Quickbar.Result.ACCEPTED, "Dedicated tool slot")
	_expect(bar.bind_slot(5, 2) == Quickbar.Result.ACCEPTED, "Free slot")
	_expect(bar.bind_slot(3, 3) == Quickbar.Result.ACCEPTED, "Medical slot")
	var equipment := Equipment.new(bag, bar)
	var initial_weight := bag.weight_grams()
	_expect(equipment.active_tool().is_empty(), "Initially holstered")
	_expect(equipment.equip(-1) == R.INVALID_SLOT and equipment.equip(6) == R.INVALID_SLOT, "Bounds")
	_expect(equipment.equip(0) == R.UNBOUND, "Empty reference")
	_expect(equipment.equip(2) == R.ACCEPTED and equipment.matches_tool("lab_axe"), "Equip axe")
	_expect(not equipment.matches_tool("lab_pickaxe"), "Incompatible use rejected")
	_expect(equipment.equip(3) == R.NOT_TOOL and equipment.matches_tool("lab_axe"), "Refusal preserves active tool")
	_expect(bag.move(0, 4) == Bag.Result.ACCEPTED and equipment.matches_tool("lab_axe"), "Tool follows bag move")
	_expect(equipment.equip(5) == R.ACCEPTED and equipment.matches_tool("lab_pickaxe"), "Switch tool")
	var detached := equipment.active_tool()
	detached["quantity"] = 99
	_expect(equipment.active_tool()["quantity"] == 1, "Snapshot detached")
	_expect(bag.weight_grams() == initial_weight, "Equipment adds no weight")
	_expect(bar.bind_slot(5, 1) == Quickbar.Result.ACCEPTED, "Binding replaced")
	_expect(equipment.active_tool().is_empty(), "Replacement not equipped implicitly")
	equipment.reconcile()
	_expect(equipment.equip(5) == R.ACCEPTED and equipment.matches_tool("lab_axe"), "Explicit re-equip")
	_expect(bag.transfer_to(crate, 4, 0, 1, 1) == Bag.Result.ACCEPTED, "Tool transferred")
	_expect(equipment.active_tool().is_empty(), "Transferred tool unavailable immediately")
	bar.reconcile()
	equipment.reconcile()
	_expect(crate.transfer_to(bag, 0, 0, 1, 1) == Bag.Result.ACCEPTED, "Tool recovered")
	_expect(equipment.active_tool().is_empty(), "Recovery does not auto-equip")
	_expect(bar.bind_slot(2, 1) == Quickbar.Result.ACCEPTED and equipment.equip(2) == R.ACCEPTED, "Rebind")
	equipment.holster()
	_expect(equipment.active_tool().is_empty() and bag.weight_grams() == initial_weight, "Holster preserves bag")
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
