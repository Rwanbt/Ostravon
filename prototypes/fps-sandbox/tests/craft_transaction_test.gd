extends SceneTree

# Crafting must never duplicate a unit and never leave the bag half-modified:
# every refusal is proven on a snapshot before the live container is touched.

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Recipes = preload("res://systems/crafting/recipe_catalog.gd")
const Craft = preload("res://systems/crafting/craft_transaction.gd")
const Timber = preload("res://systems/harvesting/physical_timber.gd")
const R = Craft.Result

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	var items := Catalog.new()
	if items.load_file("res://systems/inventory/lab_items.json") != OK:
		quit(1)
		return
	var recipes := Recipes.new()
	if recipes.load_file("res://systems/crafting/recipes_primitive.json", items) != OK:
		push_error(recipes.last_error)
		quit(1)
		return
	_check_refusals(items, recipes)
	_check_primitive_loop(items, recipes)
	_check_atomicity(items, recipes)
	_check_no_duplication(items, recipes)
	_check_capacity(items, recipes)
	_check_identity(items, recipes)
	_check_bench_gate(recipes)
	print("Craft transaction: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_refusals(items: Catalog, recipes: Recipes) -> void:
	var bag := _bag(items, 8, 30000)
	var craft := Craft.new()
	_expect(craft.craft(bag, items, recipes.recipe("primitive_rope"), "hands", 50) == R.MISSING_INGREDIENTS,
		"Empty bag cannot craft")
	_expect(bag.weight_grams() == 0, "Refusal leaves the bag empty")
	_expect(craft.craft(null, items, recipes.recipe("primitive_rope"), "hands", 50) == R.INVALID_CONTEXT,
		"Missing bag is refused")
	_expect(craft.craft(bag, items, {}, "hands", 50) == R.INVALID_CONTEXT, "Unknown recipe is refused")
	_expect(craft.can_craft(bag, items, recipes.recipe("primitive_bow"), "hands") == R.WRONG_STATION,
		"Bench recipe cannot run by hand")
	_expect(recipes.recipe("primitive_rope").get("display_name") == "Corde", "Recipe is readable")


func _check_primitive_loop(items: Catalog, recipes: Recipes) -> void:
	var bag := _bag(items, 8, 30000)
	_expect(bag.insert(0, 1, "primitive_fiber", 3) == Bag.Result.ACCEPTED, "Three fibers")
	_expect(bag.insert(1, 2, "primitive_branch", 2) == Bag.Result.ACCEPTED, "Two branches")
	_expect(bag.insert(2, 3, "lab_stone", 1) == Bag.Result.ACCEPTED, "One stone")
	var craft := Craft.new()
	_expect(craft.craft(bag, items, recipes.recipe("primitive_rope"), "hands", 10) == R.ACCEPTED,
		"Fibers become a rope")
	_expect(bag.slot(1).get("item_id") == "primitive_branch",
		"Untouched ingredients keep their slot")
	var rope_slot := _slot_of(bag, "primitive_rope")
	_expect(rope_slot >= 0 and int(bag.slot(rope_slot)["quantity"]) == 1, "Exactly one rope")
	_expect(craft.craft(bag, items, recipes.recipe("primitive_axe"), "hands", 11) == R.ACCEPTED,
		"Branches, stone and rope become an axe")
	_expect(bag.weight_grams() == 1000, "Bag weight follows the transaction")
	var axe_slot := _slot_of(bag, "primitive_axe")
	_expect(axe_slot >= 0 and int(bag.slot(axe_slot)["quantity"]) == 1, "One primitive axe")
	_expect(bag.slot(axe_slot)["unit_weight_grams"] == 1000, "Axe keeps its catalog weight")
	_expect(_slot_of(bag, "primitive_branch") < 0 and _slot_of(bag, "lab_stone") < 0,
		"Ingredients are gone, never left behind")
	_expect(_slot_of(bag, "primitive_rope") < 0, "The consumed rope is gone")
	_expect(Timber.is_axe("primitive_axe"), "Primitive axe is accepted by the timber system")
	_expect(not Timber.is_axe("lab_pickaxe"), "A pickaxe is not an axe")


func _check_atomicity(items: Catalog, recipes: Recipes) -> void:
	var bag := _bag(items, 8, 30000)
	_expect(bag.insert(0, 1, "primitive_fiber", 2) == Bag.Result.ACCEPTED, "Only two fibers")
	var before := _snapshot(bag)
	var craft := Craft.new()
	_expect(craft.craft(bag, items, recipes.recipe("primitive_rope"), "hands", 10) == R.MISSING_INGREDIENTS,
		"One missing fiber refuses the recipe")
	_expect(_snapshot(bag) == before, "Refused craft mutates nothing")


func _check_no_duplication(items: Catalog, recipes: Recipes) -> void:
	var bag := _bag(items, 8, 30000)
	_expect(bag.insert(0, 1, "primitive_fiber", 6) == Bag.Result.ACCEPTED, "Six fibers")
	var craft := Craft.new()
	_expect(craft.craft(bag, items, recipes.recipe("primitive_rope"), "hands", 10) == R.ACCEPTED,
		"First rope")
	_expect(craft.craft(bag, items, recipes.recipe("primitive_rope"), "hands", 11) == R.ACCEPTED,
		"Second rope merges")
	var rope_slot := _slot_of(bag, "primitive_rope")
	_expect(int(bag.slot(rope_slot)["quantity"]) == 2, "Ropes stack instead of duplicating")
	_expect(bag.weight_grams() == 300, "Two ropes weigh two ropes")
	_expect(bag.first_free_slot() == 0, "The freed fiber slot stays the only free one")


func _check_capacity(items: Catalog, recipes: Recipes) -> void:
	var bag := _bag(items, 8, 120)
	_expect(bag.insert(0, 1, "primitive_fiber", 3) == Bag.Result.ACCEPTED, "Three fibers fit")
	var before := _snapshot(bag)
	var craft := Craft.new()
	_expect(craft.craft(bag, items, recipes.recipe("primitive_rope"), "hands", 10) == R.TOO_HEAVY,
		"A heavier result is refused")
	_expect(_snapshot(bag) == before, "Weight refusal mutates nothing")
	_expect(craft.can_craft(bag, items, recipes.recipe("primitive_rope"), "hands") == R.TOO_HEAVY,
		"The query reports the same refusal")
	var oversized := {"id": "test", "station": "hands", "seconds": 0.0,
		"ingredients": [{"item_id": "primitive_branch", "quantity": 1}],
		"result": {"item_id": "primitive_arrow", "quantity": 99}}
	var roomy := _bag(items, 8, 30000)
	_expect(roomy.insert(0, 1, "primitive_branch", 1) == Bag.Result.ACCEPTED, "One branch")
	var roomy_before := _snapshot(roomy)
	_expect(craft.craft(roomy, items, oversized, "hands", 10) == R.NO_SPACE,
		"A result above its max stack is refused")
	_expect(_snapshot(roomy) == roomy_before, "No-space refusal mutates nothing")


func _check_identity(items: Catalog, recipes: Recipes) -> void:
	var bag := _bag(items, 8, 30000)
	_expect(bag.insert(0, 1, "primitive_fiber", 3) == Bag.Result.ACCEPTED, "Three fibers")
	_expect(bag.insert(1, 2, "primitive_branch", 2) == Bag.Result.ACCEPTED, "Two branches")
	_expect(bag.insert(2, 3, "lab_stone", 1) == Bag.Result.ACCEPTED, "One stone")
	_expect(bag.insert(3, 4, "lab_bandage", 1) == Bag.Result.ACCEPTED, "An untouched bandage")
	_expect(bag.insert(4, 5, "primitive_rope", 1) == Bag.Result.ACCEPTED, "One rope")
	var craft := Craft.new()
	_expect(craft.craft(bag, items, recipes.recipe("primitive_axe"), "hands", 4) == R.INVALID_INSTANCE,
		"A reused instance ID is refused for a new stack")
	_expect(bag.slot(0).get("quantity") == 3 and bag.slot(3).get("item_id") == "lab_bandage",
		"Identity refusal mutates nothing")


func _check_bench_gate(recipes: Recipes) -> void:
	_expect(recipes.recipes_for_station("bench").size() == 5, "Bench recipes are declared")
	_expect(recipes.recipes_for_station("hands").size() == 4, "Hand recipes are declared")
	_expect(recipes.recipe("primitive_bow").get("station") == "bench", "The bow needs the bench")
	_expect(recipes.size() == 9, "All nine recipes load")


func _slot_of(bag: Bag, item_id: String) -> int:
	for index in range(bag.capacity()):
		if bag.slot(index).get("item_id", "") == item_id:
			return index
	return -1


func _snapshot(bag: Bag) -> Array:
	var copy: Array = []
	for index in range(bag.capacity()):
		var stack := bag.slot(index)
		copy.append("%s:%d:%d" % [stack.get("item_id", ""), int(stack.get("quantity", 0)),
			int(stack.get("instance_id", 0))])
	return copy


func _bag(items: Catalog, slots: int, limit: int) -> Bag:
	var bag := Bag.new()
	_expect(bag.configure(items, slots, limit) == OK, "Bag configured")
	return bag


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
