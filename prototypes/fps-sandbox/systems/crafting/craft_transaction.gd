class_name CraftTransaction
extends RefCounted

# Authority-only, synchronous crafting transaction. It runs on the same bag
# primitives as harvesting: a plan validates every quantity, slot and weight on
# a snapshot, then the commit only replays that plan through remove/insert.
#
# WHY the plan and the commit are separated: the bag has no rollback, so the
# only way to stay atomic is to prove the whole mutation admissible before
# touching the live container. No yield or callback may run between the plan and
# the commit.

const Bag = preload("res://systems/inventory/inventory_container.gd")
const Recipes = preload("res://systems/crafting/recipe_catalog.gd")

enum Result { ACCEPTED, INVALID_CONTEXT, WRONG_STATION, UNKNOWN_ITEM,
	MISSING_INGREDIENTS, NO_SPACE, TOO_HEAVY, INVALID_INSTANCE, CATALOG_MISMATCH }


# Query: same validation as craft(), without committing and without requiring a
# fresh instance ID. UI and tests use it to grey out impossible recipes.
func can_craft(bag: Bag, items: ItemCatalog, recipe_entry: Dictionary, station: String) -> Result:
	return int(_plan(bag, items, recipe_entry, station, 0, false)["result"])


# @pre The caller is the authority; new_instance_id is allocated and unique.
func craft(bag: Bag, items: ItemCatalog, recipe_entry: Dictionary, station: String,
		new_instance_id: int) -> Result:
	var plan := _plan(bag, items, recipe_entry, station, new_instance_id, true)
	var outcome: Result = plan["result"]
	if outcome != Result.ACCEPTED:
		return outcome
	var slots: Array = plan["slots"]
	var affected: Array = plan["affected"]
	for index: int in affected:
		bag.remove(index)
	for index: int in affected:
		var final: Dictionary = slots[index]
		if final.is_empty():
			continue
		var inserted := bag.insert(index, int(final["instance_id"]), str(final["item_id"]),
			int(final["quantity"]))
		# SAFETY: _plan applied the same catalog weights, max stacks, unique
		# instance ID and total weight checks on an unchanged bag; no code runs
		# between the removals and these inserts.
		assert(inserted == Bag.Result.ACCEPTED, "Planned craft commit must be admissible")
		if inserted != Bag.Result.ACCEPTED:
			push_error("Craft commit rejected a planned insert: %s" % inserted)
			return Result.INVALID_CONTEXT
	return Result.ACCEPTED


func duration_seconds(recipe_entry: Dictionary) -> float:
	return maxf(0.0, float(recipe_entry.get("seconds", 0.0)))


func _plan(bag: Bag, items: ItemCatalog, recipe_entry: Dictionary, station: String,
		new_instance_id: int, require_instance: bool) -> Dictionary:
	if bag == null or items == null or recipe_entry.is_empty():
		return {"result": Result.INVALID_CONTEXT}
	if str(recipe_entry.get("station", "")) != station:
		return {"result": Result.WRONG_STATION}
	var result_entry: Dictionary = recipe_entry.get("result", {})
	var result_item_id := str(result_entry.get("item_id", ""))
	var result_quantity := int(result_entry.get("quantity", 0))
	var result_definition := items.definition(result_item_id)
	if result_definition.is_empty() or result_quantity <= 0:
		return {"result": Result.UNKNOWN_ITEM}
	var slots: Array[Dictionary] = []
	for index in range(bag.capacity()):
		slots.append(bag.slot(index))
	var need := _needed_units(recipe_entry)
	if need.is_empty():
		return {"result": Result.INVALID_CONTEXT}
	if not _has_every_ingredient(slots, need):
		return {"result": Result.MISSING_INGREDIENTS}
	var consumption := _consume(slots, need, items)
	if int(consumption["result"]) != Result.ACCEPTED:
		return consumption
	var consumed_weight := int(consumption["weight"])
	var affected := _affected_from(consumption["affected"])
	var placed := _place_result(slots, result_item_id, result_quantity, result_definition,
		new_instance_id, require_instance, affected)
	if int(placed["result"]) != Result.ACCEPTED:
		return placed
	var final_weight := bag.weight_grams() - consumed_weight \
		+ result_quantity * int(result_definition["weight_grams"])
	if final_weight > bag.max_weight_grams():
		return {"result": Result.TOO_HEAVY}
	var ordered: Array[int] = []
	for index: int in affected:
		ordered.append(index)
	ordered.sort()
	return {"result": Result.ACCEPTED, "slots": slots, "affected": ordered}


func _needed_units(recipe: Dictionary) -> Dictionary:
	var need: Dictionary = {}
	for raw: Variant in recipe.get("ingredients", []):
		if not raw is Dictionary:
			return {}
		var ingredient: Dictionary = raw
		var item_id := str(ingredient.get("item_id", ""))
		var quantity := int(ingredient.get("quantity", 0))
		if item_id.is_empty() or quantity <= 0:
			return {}
		need[item_id] = int(need.get(item_id, 0)) + quantity
	return need


func _has_every_ingredient(slots: Array[Dictionary], need: Dictionary) -> bool:
	for item_id: String in need:
		var available := 0
		for stack: Dictionary in slots:
			if not stack.is_empty() and str(stack["item_id"]) == item_id:
				available += int(stack["quantity"])
		if available < int(need[item_id]):
			return false
	return true


# Removes ingredients from the snapshot only. The returned weight is what the
# live bag will lose, so the caller can check capacity before committing.
func _consume(slots: Array[Dictionary], need: Dictionary, items: ItemCatalog) -> Dictionary:
	var weight := 0
	var affected: Dictionary[int, bool] = {}
	for item_id: String in need:
		var remaining := int(need[item_id])
		for index in range(slots.size()):
			if remaining <= 0:
				break
			var stack: Dictionary = slots[index]
			if stack.is_empty() or str(stack["item_id"]) != item_id:
				continue
			var definition := items.definition(item_id)
			if definition.is_empty():
				return {"result": Result.UNKNOWN_ITEM}
			if int(definition["weight_grams"]) != int(stack["unit_weight_grams"]):
				return {"result": Result.CATALOG_MISMATCH}
			var taken := mini(remaining, int(stack["quantity"]))
			remaining -= taken
			weight += taken * int(stack["unit_weight_grams"])
			affected[index] = true
			if taken == int(stack["quantity"]):
				slots[index] = {}
			else:
				var remainder := stack.duplicate(true)
				remainder["quantity"] = int(stack["quantity"]) - taken
				slots[index] = remainder
	return {"result": Result.ACCEPTED, "weight": weight, "affected": affected}


func _place_result(slots: Array[Dictionary], item_id: String, quantity: int,
		definition: Dictionary, new_instance_id: int, require_instance: bool,
		affected: Dictionary[int, bool]) -> Dictionary:
	var unit_weight := int(definition["weight_grams"])
	var max_stack := int(definition["max_stack"])
	for index in range(slots.size()):
		var stack: Dictionary = slots[index]
		if stack.is_empty() or str(stack["item_id"]) != item_id:
			continue
		if int(stack["unit_weight_grams"]) != unit_weight:
			return {"result": Result.CATALOG_MISMATCH}
		if int(stack["quantity"]) + quantity > max_stack:
			continue
		var merged := stack.duplicate(true)
		merged["quantity"] = int(stack["quantity"]) + quantity
		slots[index] = merged
		affected[index] = true
		return {"result": Result.ACCEPTED}
	if quantity > max_stack:
		return {"result": Result.NO_SPACE}
	var destination := -1
	for index in range(slots.size()):
		if slots[index].is_empty():
			destination = index
			break
	if destination < 0:
		return {"result": Result.NO_SPACE}
	# A merged result keeps the identity of its stack, so an ID is only needed
	# when the result opens a new stack.
	if require_instance and (new_instance_id <= 0 or _known_instance(slots, new_instance_id)):
		return {"result": Result.INVALID_INSTANCE}
	slots[destination] = {"instance_id": new_instance_id, "item_id": item_id,
		"quantity": quantity, "unit_weight_grams": unit_weight}
	affected[destination] = true
	return {"result": Result.ACCEPTED}


func _known_instance(slots: Array[Dictionary], instance_id: int) -> bool:
	for stack: Dictionary in slots:
		if not stack.is_empty() and int(stack["instance_id"]) == instance_id:
			return true
	return false


func _affected_from(affected: Dictionary[int, bool]) -> Dictionary[int, bool]:
	var copy: Dictionary[int, bool] = {}
	for index: int in affected:
		copy[index] = true
	return copy
