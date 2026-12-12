extends SceneTree

# Extraction and recovery are two separate steps: the strike only detaches a
# fragment to the world, and the bag is credited once, by the pickup.

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")
const Equipment = preload("res://systems/inventory/inventory_tool_equipment.gd")
const Deposit = preload("res://systems/harvesting/harvest_deposit.gd")
const Harvest = preload("res://systems/harvesting/harvest_transaction.gd")
const Drops = preload("res://systems/inventory/inventory_world_drops.gd")
const R = Harvest.Result

const TOOL_SLOT := 2

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	var catalog := Catalog.new()
	if catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		quit(1)
		return
	_check_refusals(catalog)
	_check_extraction_then_recovery(catalog)
	_check_last_fragment(catalog)
	print("Harvest transaction: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_refusals(catalog: Catalog) -> void:
	var bag := _bag(catalog, 2, 30000)
	_expect(bag.insert(0, 1, "lab_pickaxe", 1) == Bag.Result.ACCEPTED, "Pickaxe inserted")
	_expect(bag.insert(1, 2, "lab_axe", 1) == Bag.Result.ACCEPTED, "Axe inserted")
	var bar := Quickbar.new(bag)
	var equipment := Equipment.new(bag, bar)
	var deposit := _deposit(catalog, "lab_stone", "lab_pickaxe", 4)
	var timber := _deposit(catalog, "lab_wood", "lab_axe", 2)
	var harvest := Harvest.new()
	_expect(_bind(bar, equipment, 1) == Equipment.Result.ACCEPTED, "Pickaxe equipped")
	_expect(harvest.extract(equipment, deposit, 2.6, true) == R.OUT_OF_REACH, "Range")
	_expect(harvest.extract(equipment, deposit, 2.0, false) == R.BLOCKED, "Blocked ray")
	_expect(harvest.extract(equipment, deposit, INF, true) == R.INVALID_CONTEXT, "Invalid geometry")
	_expect(harvest.extract(null, deposit, 2.0, true) == R.INVALID_CONTEXT, "Missing equipment")
	equipment.holster()
	_expect(harvest.extract(equipment, deposit, 2.0, true) == R.WRONG_TOOL, "Holstered")
	_expect(_bind(bar, equipment, 2) == Equipment.Result.ACCEPTED, "Axe equipped")
	_expect(harvest.extract(equipment, deposit, 2.0, true) == R.WRONG_TOOL, "Axe cannot mine")
	_expect(harvest.extract(equipment, timber, 2.0, true) == R.ACCEPTED, "Axe still cuts wood")
	_expect(_bind(bar, equipment, 1) == Equipment.Result.ACCEPTED, "Pickaxe equipped")
	_expect(harvest.extract(equipment, timber, 2.0, true) == R.WRONG_TOOL, "Pickaxe cannot mine wood")
	_expect(deposit.remaining() == 4 and timber.remaining() == 1, "Refusals preserve every reserve")
	_expect(bag.weight_grams() == 3000 and bag.slot(0).get("quantity") == 1,
		"Wood extraction leaves the bag untouched")


func _check_extraction_then_recovery(catalog: Catalog) -> void:
	var bag := _bag(catalog, 2, 30000)
	_expect(bag.insert(0, 1, "lab_pickaxe", 1) == Bag.Result.ACCEPTED, "Pickaxe inserted")
	var bar := Quickbar.new(bag)
	var equipment := Equipment.new(bag, bar)
	_expect(_bind(bar, equipment, 1) == Equipment.Result.ACCEPTED, "Pickaxe equipped")
	var deposit := _deposit(catalog, "lab_iron_ore", "lab_pickaxe", 1)
	var harvest := Harvest.new()
	var drops := Drops.new(catalog)
	_expect(harvest.extract(equipment, deposit, 1.0, true) == R.ACCEPTED, "Extraction detaches a fragment")
	_expect(deposit.remaining() == 0 and deposit.is_depleted(), "Reserve decremented")
	var carrier := Bag.new()
	_expect(carrier.configure(catalog, 1, Bag.MAX_WEIGHT_GRAMS) == OK, "Fragment carrier")
	_expect(carrier.insert(0, 10, "lab_iron_ore", 1) == Bag.Result.ACCEPTED, "Fragment exists outside any bag")
	var drop_id := drops.drop_stack(carrier, 10, Vector3(1, 0, 2))
	_expect(drop_id > 0, "Fragment is a world object")
	_expect(bag.slot(1).is_empty() and bag.weight_grams() == 1800, "Extraction never credits the bag")
	_expect(drops.pickup_stack(bag, drop_id, bag.first_free_slot()), "Recovery credits the bag")
	var stack: Dictionary = bag.slot(1)
	_expect(str(stack.get("item_id", "")) == "lab_iron_ore" and int(stack.get("quantity", 0)) == 1,
		"Exactly one fragment recovered")
	_expect(not drops.pickup_stack(bag, drop_id, bag.first_free_slot()), "A fragment cannot be picked up twice")
	_expect(bag.slot(2).is_empty() and bag.weight_grams() == 2550, "No duplicate unit")
	_expect(harvest.extract(equipment, deposit, 1.0, true) == R.DEPLETED, "Empty deposit yields nothing")


func _check_last_fragment(catalog: Catalog) -> void:
	var first := _bag(catalog, 2, 30000)
	var second := _bag(catalog, 2, 30000)
	_expect(first.insert(0, 1, "lab_pickaxe", 1) == Bag.Result.ACCEPTED, "First pickaxe")
	_expect(second.insert(0, 1, "lab_pickaxe", 1) == Bag.Result.ACCEPTED, "Second pickaxe")
	var first_bar := Quickbar.new(first)
	var second_bar := Quickbar.new(second)
	var first_tool := Equipment.new(first, first_bar)
	var second_tool := Equipment.new(second, second_bar)
	_expect(_bind(first_bar, first_tool, 1) == Equipment.Result.ACCEPTED, "First actor equipped")
	_expect(_bind(second_bar, second_tool, 1) == Equipment.Result.ACCEPTED, "Second actor equipped")
	var deposit := _deposit(catalog, "lab_stone", "lab_pickaxe", 1)
	var harvest := Harvest.new()
	_expect(harvest.extract(first_tool, deposit, 1.0, true) == R.ACCEPTED, "First actor detaches the last fragment")
	_expect(harvest.extract(second_tool, deposit, 1.0, true) == R.DEPLETED, "Second actor finds nothing")
	_expect(deposit.remaining() == 0 and first.weight_grams() == 1800 and second.weight_grams() == 1800,
		"Last unit is granted once, to no bag")


func _bag(catalog: Catalog, slots: int, limit: int) -> Bag:
	var bag := Bag.new()
	_expect(bag.configure(catalog, slots, limit) == OK, "Bag configured")
	return bag


func _deposit(catalog: Catalog, resource_id: String, tool_id: String, reserve: int) -> Deposit:
	var deposit := Deposit.new()
	_expect(deposit.configure(catalog, resource_id, tool_id, reserve) == OK, "Deposit configured")
	return deposit


func _bind(bar: Quickbar, equipment: Equipment, identity: int) -> Equipment.Result:
	if bar.bind_slot(TOOL_SLOT, identity) != Quickbar.Result.ACCEPTED:
		return Equipment.Result.UNBOUND
	return equipment.equip(TOOL_SLOT)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
