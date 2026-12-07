extends SceneTree

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")
const Equipment = preload("res://systems/inventory/inventory_tool_equipment.gd")
const Deposit = preload("res://systems/harvesting/harvest_deposit.gd")
const Harvest = preload("res://systems/harvesting/harvest_transaction.gd")
const R = Harvest.Result
var _failures: int = 0


func _initialize() -> void:
	var catalog := Catalog.new()
	if catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		quit(1)
		return
	var bag := _bag(catalog, 3, 30000)
	var equipment := _equipment(bag, 1)
	var deposit := _deposit(catalog, 24)
	var harvest := Harvest.new()
	_expect(harvest.harvest(bag, equipment, deposit, 2.6, true, 10) == R.OUT_OF_REACH, "Range")
	_expect(harvest.harvest(bag, equipment, deposit, 2.0, false, 10) == R.BLOCKED, "Blocked ray")
	_expect(harvest.harvest(bag, equipment, deposit, INF, true, 10) == R.INVALID_CONTEXT, "Invalid geometry")
	equipment.holster()
	_expect(harvest.harvest(bag, equipment, deposit, 2.0, true, 10) == R.WRONG_TOOL, "Holstered")
	_expect(equipment.equip(2) == Equipment.Result.ACCEPTED, "Equip axe")
	_expect(deposit.remaining() == 24 and bag.weight_grams() == 1200, "Refusals preserve reserve and bag")
	_expect(harvest.harvest(bag, equipment, deposit, 2.0, true, 1) == R.INVENTORY_REFUSED, "Duplicate new identity")
	_expect(deposit.remaining() == 24, "Identity refusal preserves reserve")
	for index in range(20):
		_expect(harvest.harvest(bag, equipment, deposit, 2.5, true, 10 + index) == R.ACCEPTED, "Harvest unit")
	_expect(bag.slot(1).get("quantity") == 20 and bag.slot(1).get("instance_id") == 10, "Fill existing stack")
	_expect(harvest.harvest(bag, equipment, deposit, 2.0, true, 30) == R.ACCEPTED, "Overflow creates new stack")
	_expect(bag.slot(2).get("quantity") == 1 and bag.weight_grams() == 11700, "Second stack and mass")
	_expect(harvest.harvest(bag, equipment, deposit, 2.0, true, 31) == R.ACCEPTED, "Full slots allow merge")
	_expect(deposit.remaining() == 2 and bag.slot(2).get("quantity") == 2, "Reserve and units conserved")
	_check_refusals(catalog)
	_check_last_unit(catalog)
	quit(0 if _failures == 0 else 1)


func _check_refusals(catalog: Catalog) -> void:
	var full := _bag(catalog, 1, 30000)
	var equipment := _equipment(full, 100)
	var deposit := _deposit(catalog, 2)
	var harvest := Harvest.new()
	_expect(harvest.harvest(full, equipment, deposit, 1.0, true, 101) == R.INVENTORY_REFUSED and harvest.last_inventory_result == Bag.Result.OCCUPIED, "No free slot")
	var heavy := _bag(catalog, 2, 1600)
	var other := _equipment(heavy, 200)
	_expect(harvest.harvest(heavy, other, deposit, 1.0, true, 201) == R.INVENTORY_REFUSED and harvest.last_inventory_result == Bag.Result.TOO_HEAVY, "Weight refusal")
	_expect(harvest.harvest(full, other, deposit, 1.0, true, 202) == R.INVALID_CONTEXT, "Foreign equipment refused")
	var mineral := Deposit.new()
	_expect(mineral.configure(catalog, "lab_stone", "lab_pickaxe", 2) == OK, "Mineral")
	_expect(harvest.harvest(full, equipment, mineral, 1.0, true, 101) == R.WRONG_TOOL, "Axe cannot mine")
	_expect(deposit.remaining() == 2 and mineral.remaining() == 2, "Failed harvest leaves reserves")


func _check_last_unit(catalog: Catalog) -> void:
	var first := _bag(catalog, 2, 30000)
	var second := _bag(catalog, 2, 30000)
	var first_tool := _equipment(first, 300)
	var second_tool := _equipment(second, 400)
	var deposit := _deposit(catalog, 1)
	var harvest := Harvest.new()
	_expect(harvest.harvest(first, first_tool, deposit, 1.0, true, 301) == R.ACCEPTED, "First actor gets last unit")
	_expect(harvest.harvest(second, second_tool, deposit, 1.0, true, 401) == R.DEPLETED, "Second actor refused")
	_expect(deposit.remaining() == 0 and first.weight_grams() == 1700 and second.weight_grams() == 1200, "Last unit granted only once")


func _bag(catalog: Catalog, slots: int, limit: int) -> Bag:
	var bag := Bag.new()
	_expect(bag.configure(catalog, slots, limit) == OK, "Bag configured")
	return bag


func _equipment(bag: Bag, identity: int) -> Equipment:
	_expect(bag.insert(0, identity, "lab_axe", 1) == Bag.Result.ACCEPTED, "Axe inserted")
	var bar := Quickbar.new(bag)
	_expect(bar.bind_slot(2, identity) == Quickbar.Result.ACCEPTED, "Tool bound")
	var equipment := Equipment.new(bag, bar)
	_expect(equipment.equip(2) == Equipment.Result.ACCEPTED, "Tool equipped")
	return equipment


func _deposit(catalog: Catalog, reserve: int) -> Deposit:
	var deposit := Deposit.new()
	_expect(deposit.configure(catalog, "lab_wood", "lab_axe", reserve) == OK, "Deposit configured")
	return deposit


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
