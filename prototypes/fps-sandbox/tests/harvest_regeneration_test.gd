extends SceneTree

# Configurable deposit return: the reserve only refills once exhausted, on the
# authority's simulation clock, and an extraction never credits a bag.

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Deposit = preload("res://systems/harvesting/harvest_deposit.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")
const Equipment = preload("res://systems/inventory/inventory_tool_equipment.gd")
const Harvest = preload("res://systems/harvesting/harvest_transaction.gd")

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	var catalog := Catalog.new()
	if catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		quit(1)
		return
	_check_clock(catalog)
	_check_extraction(catalog)
	print("Harvest regeneration: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_clock(catalog: Catalog) -> void:
	var node := Deposit.new()
	_expect(node.configure(catalog, "lab_wood", "lab_axe", 3, -1.0) == ERR_INVALID_PARAMETER, "Negative delay rejected")
	_expect(node.configure(catalog, "lab_wood", "lab_axe", 3, INF) == ERR_INVALID_PARAMETER, "Infinite delay rejected")
	_expect(node.configure(catalog, "lab_wood", "lab_axe", 3, 4.0) == OK, "Configurable delay")
	_expect(node.regeneration_enabled(), "Regeneration enabled")
	_expect(node.consume(2) and not node.advance(100.0) and node.remaining() == 1, "No refill before exhaustion")
	_expect(node.consume(1) and node.is_depleted() and node.regeneration_left() == 4.0, "Exhaustion starts clock")
	_expect(not node.advance(-1.0) and not node.advance(INF) and not node.advance(NAN), "Invalid clock input")
	_expect(node.regeneration_left() == 4.0 and not node.consume(1), "Invalid updates preserve exhaustion")
	_expect(not node.advance(1.5) and node.regeneration_left() == 2.5, "Partial delay")
	_expect(not node.advance(2.0) and node.is_depleted(), "Cannot refill early")
	_expect(node.advance(0.5) and node.remaining() == 3, "Full refill at boundary")
	_expect(not node.advance(10.0) and node.regeneration_left() == 0.0, "No repeated refill")
	_expect(node.consume(3) and node.regeneration_left() == 4.0, "Next cycle starts independently")
	_expect(node.advance(100.0) and node.remaining() == 3, "Overshoot refills only once")
	var permanent := Deposit.new()
	_expect(permanent.configure(catalog, "lab_stone", "lab_pickaxe", 1) == OK, "Default disables refill")
	_expect(not permanent.regeneration_enabled() and permanent.consume(1), "Permanent exhaustion")
	_expect(not permanent.advance(100.0) and permanent.is_depleted(), "Disabled clock does not refill")


func _check_extraction(catalog: Catalog) -> void:
	var bag := Bag.new()
	if bag.configure(catalog, 2, 30000) != OK:
		_expect(false, "Bag setup")
		return
	_expect(bag.insert(0, 1, "lab_pickaxe", 1) == Bag.Result.ACCEPTED, "Pickaxe")
	var bar := Quickbar.new(bag)
	_expect(bar.bind_slot(2, 1) == Quickbar.Result.ACCEPTED, "Binding")
	var equipment := Equipment.new(bag, bar)
	_expect(equipment.equip(2) == Equipment.Result.ACCEPTED, "Equipped")
	var node := Deposit.new()
	_expect(node.configure(catalog, "lab_iron_ore", "lab_pickaxe", 1, 2.0) == OK, "Renewable deposit")
	var harvest := Harvest.new()
	_expect(harvest.extract(equipment, node, 2.0, true) == Harvest.Result.ACCEPTED, "First fragment detached")
	_expect(harvest.extract(equipment, node, 2.0, true) == Harvest.Result.DEPLETED, "Nothing left during the delay")
	_expect(not node.advance(1.0) and node.is_depleted(), "Still exhausted")
	_expect(bag.slot(1).is_empty() and bag.weight_grams() == 1800, "Extraction never credits the bag")
	_expect(node.advance(1.0), "Refill")
	_expect(harvest.extract(equipment, node, 2.0, true) == Harvest.Result.ACCEPTED, "Extraction after refill")
	_expect(node.is_depleted() and bag.slot(1).is_empty(), "Second cycle conserved")


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
