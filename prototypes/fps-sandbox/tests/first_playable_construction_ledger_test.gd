extends SceneTree

## Cost and refund invariants of the First Playable construction ledger.

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const ConstructionCatalogScript = preload("res://systems/construction/construction_catalog.gd")
const Ledger = preload("res://systems/construction/construction_resource_ledger.gd")

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	var items := Catalog.new()
	if items.load_file("res://systems/inventory/lab_items.json") != OK:
		quit(1)
		return
	var profiles := ConstructionCatalogScript.new()
	if profiles.load_file("res://systems/construction/construction_profiles_axis_v3_roof.json") != OK:
		push_error(profiles.last_error)
		quit(1)
		return
	_check_cost_contract(profiles, items)
	_check_debit_atomicity(items)
	_check_refunds(items)
	_check_full_bag_and_free_pieces(items)
	print("First Playable construction ledger: %d passed, %d failed." \
		% [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)


func _check_cost_contract(profiles, items: ItemCatalog) -> void:
	var cabin := ["foundation", "floor", "wall", "wall", "wall", "door_frame",
		"roof_mono_riser_2m_26", "roof_slope_2m_26", "roof_overhang_2m_26",
		"roof_rake_2m_26", "roof_rake_2m_26", "roof_gable_mono_2m_26",
		"roof_gable_mono_2m_26"]
	var total_wood := 0
	var total_weight := 0
	for profile_id: String in cabin:
		var requirements: Array[Dictionary] = Ledger.requirements_from_profile(
			profiles.profile(profile_id))
		_expect(requirements.size() == 1 and requirements[0]["item_id"] == "lab_wood",
			"%s has an explicit wood cost" % profile_id)
		total_wood += int(requirements[0]["quantity"])
		total_weight += int(requirements[0]["quantity"]) \
			* int(items.definition("lab_wood")["weight_grams"])
	_expect(cabin.size() == 13, "The test shelter has 13 pieces")
	_expect(total_wood == 31, "The 13-piece shelter costs 31 wood")
	_expect(total_weight == 15500, "The shelter wood weighs 15.5 kg")
	var bench_cost: Array[Dictionary] = Ledger.requirements_from_profile(
		profiles.profile("workbench"))
	_expect(bench_cost.size() == 1 and bench_cost[0]["item_id"] == "primitive_bench"
		and int(bench_cost[0]["quantity"]) == 1, "The workbench consumes one crafted bench item")
	_expect(bench_cost[0]["item_id"] != "lab_wood", "Bench placement never asks for its ingredients again")
	_expect(total_wood == 31, "Bench placement adds no raw wood to the 31-wood shelter cost")


func _check_debit_atomicity(items: ItemCatalog) -> void:
	var bag := _bag(items, 20, 12000)
	var ledger := Ledger.new()
	_expect(ledger.configure(bag, items) == OK, "The ledger configures on the live bag")
	var foundation := [{"item_id": "lab_wood", "quantity": 4}]
	var empty := _snapshot(bag)
	_expect(not ledger.can_afford(foundation), "An empty bag cannot afford a foundation")
	_expect(not ledger.debit(foundation) and _snapshot(bag) == empty,
		"A refused debit mutates nothing")
	_expect(_insert_resource(bag, "lab_wood", 7, 9001), "Seven wood fit")
	_expect(ledger.can_afford(foundation), "Seven wood afford a four-wood piece")
	_expect(ledger.debit(foundation), "The first debit succeeds")
	_expect(ledger.quantity_of("lab_wood") == 3, "Exactly four wood are debited")
	_expect(bag.weight_grams() == 1500, "Debited weight matches the removed wood")
	var after_first := _snapshot(bag)
	_expect(not ledger.debit(foundation) and _snapshot(bag) == after_first,
		"A second debit is refused and leaves the balance untouched")
	var merged := [{"item_id": "lab_wood", "quantity": 1}, {"item_id": "lab_wood", "quantity": 3}]
	_expect(not ledger.can_afford(merged) and not ledger.debit(merged),
		"Repeated requirement entries are summed before validation")
	_expect(_snapshot(bag) == after_first, "Insufficient merged requirement mutates nothing")
	_insert_resource(bag, "lab_wood", 2, 9100)
	_expect(ledger.can_afford(merged) and ledger.debit(merged), "Five wood satisfy the merged cost")
	_expect(ledger.quantity_of("lab_wood") == 1, "Merged cost removes four units once")
	# Multi-item refusal is atomic.
	var bag2 := _bag(items, 20, 12000)
	_insert_resource(bag2, "lab_wood", 3, 9200)
	_insert_resource(bag2, "lab_stone", 1, 9210)
	var ledger2 := Ledger.new()
	ledger2.configure(bag2, items)
	var mixed := [{"item_id": "lab_wood", "quantity": 2}, {"item_id": "lab_stone", "quantity": 2}]
	var before := _snapshot(bag2)
	_expect(not ledger2.debit(mixed) and _snapshot(bag2) == before,
		"A missing second ingredient leaves the first ingredient untouched")
	_insert_resource(bag2, "lab_stone", 1, 9211)
	_expect(ledger2.debit(mixed), "The complete mixed cost debits")
	_expect(ledger2.quantity_of("lab_wood") == 1 and ledger2.quantity_of("lab_stone") == 0,
		"Both ingredients are debited exactly once")


func _check_refunds(items: ItemCatalog) -> void:
	var bag := _bag(items, 20, 12000)
	var ledger := Ledger.new()
	ledger.configure(bag, items)
	_insert_resource(bag, "lab_wood", 6, 9300)
	var cost := [{"item_id": "lab_wood", "quantity": 4}]
	_expect(ledger.debit(cost), "Debit four wood from six")
	ledger.record_paid(41, cost)
	_expect(ledger.has_paid_cost(41) and ledger.paid_piece_count() == 1,
		"The paid cost is recorded for the placed uid")
	_expect(ledger.can_refund(ledger.paid_cost(41)), "The same cost can be returned")
	var taken: Array = ledger.take_paid(41)
	_expect(ledger.refund(taken), "The recorded cost is refunded")
	_expect(ledger.quantity_of("lab_wood") == 6 and bag.weight_grams() == 3000,
		"Refund restores six wood and 3 kg")
	var second: Array = ledger.take_paid(41)
	_expect(second.is_empty() and not ledger.has_paid_cost(41),
		"A second dismantle takes no cost")
	_expect(ledger.refund(second) and ledger.quantity_of("lab_wood") == 6,
		"A second refund adds nothing")
	_expect(ledger.paid_piece_count() == 0, "No paid record survives the refund")
	# Partial stack refund and non-resource item refund.
	var bench_bag := _bag(items, 20, 12000)
	var bench_ledger := Ledger.new()
	bench_ledger.configure(bench_bag, items)
	bench_bag.insert(0, 9400, "primitive_bench", 1)
	_expect(bench_ledger.debit([{"item_id": "primitive_bench", "quantity": 1}]),
		"Bench placement removes the existing bench item")
	bench_ledger.record_paid(42, [{"item_id": "primitive_bench", "quantity": 1}])
	_expect(bench_ledger.quantity_of("primitive_bench") == 0, "The bag no longer holds the bench")
	var bench_cost: Array = bench_ledger.take_paid(42)
	_expect(bench_ledger.refund(bench_cost) and bench_ledger.quantity_of("primitive_bench") == 1,
		"Dismantling gives the bench item back once")
	# Refund instance ids never collide with an occupied id.
	var id_bag := _bag(items, 20, 12000)
	var id_ledger := Ledger.new()
	id_ledger.configure(id_bag, items)
	id_bag.insert(0, 900000, "lab_stone", 1)
	_expect(id_ledger.refund([{"item_id": "lab_wood", "quantity": 1}]),
		"Refund grants a new resource stack")
	_expect(id_bag.find_instance(900001) >= 0 and id_bag.find_instance(900000) == 0,
		"Refund skips an occupied instance id and keeps the existing stack")


func _check_full_bag_and_free_pieces(items: ItemCatalog) -> void:
	var bag := _bag(items, 20, 12000)
	var ledger := Ledger.new()
	ledger.configure(bag, items)
	_insert_resource(bag, "lab_wood", 8, 9500)
	_insert_resource(bag, "lab_stone", 2, 9520)
	_expect(bag.weight_grams() == 6000, "Start refund test at 6 kg")
	var cost := [{"item_id": "lab_wood", "quantity": 4}]
	_expect(ledger.debit(cost), "Pay four wood")
	ledger.record_paid(51, cost)
	# Paying four wood freed 2 kg; fill all 12 kg with heavy stone.
	_insert_resource(bag, "lab_stone", 8, 9530)
	_expect(bag.weight_grams() == 12000, "The bag is now exactly full")
	var full := _snapshot(bag)
	_expect(not ledger.can_refund(cost), "A full bag refuses the refund preview")
	_expect(not ledger.refund(cost) and _snapshot(bag) == full,
		"A refused refund mutates nothing")
	_expect(ledger.has_paid_cost(51), "The paid record stays while the piece is not dismantled")
	# Free demo piece: no record, nothing returned.
	_expect(ledger.take_paid(99).is_empty() and not ledger.has_paid_cost(99),
		"An unrecorded demo piece has no paid cost")
	_expect(ledger.refund(ledger.paid_cost(99)) and _snapshot(bag) == full,
		"An unrecorded piece refunds nothing")
	# A full bag can still dismantle a free piece: there is nothing to refund.
	var free_house := _bag(items, 20, 12000)
	var free_ledger := Ledger.new()
	free_ledger.configure(free_house, items)
	var free_before := _snapshot(free_house)
	_expect(free_ledger.take_paid(7).is_empty()
		and (free_ledger.paid_cost(7) as Array).is_empty()
		and _snapshot(free_house) == free_before,
		"A full bag dismantles a free piece with zero balance change")


func _bag(items: ItemCatalog, slots: int, limit: int) -> Bag:
	var bag := Bag.new()
	bag.configure(items, slots, limit)
	return bag


func _insert_resource(bag: Bag, item_id: String, quantity: int, first_id: int) -> bool:
	var granted := 0
	for unit in range(quantity):
		if bag.grant_resource_unit(item_id, first_id + unit) == Bag.Result.ACCEPTED:
			granted += 1
	return granted == quantity


func _snapshot(bag: Bag) -> Array:
	var copy: Array = []
	for index in range(bag.capacity()):
		var stack := bag.slot(index)
		copy.append("%s:%d:%d:%d" % [stack.get("item_id", ""), int(stack.get("quantity", 0)),
			int(stack.get("instance_id", 0)), int(stack.get("unit_weight_grams", 0))])
	return copy


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
