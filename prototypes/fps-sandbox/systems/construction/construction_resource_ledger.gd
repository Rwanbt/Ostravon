class_name ConstructionResourceLedger
extends RefCounted

## Atomic resource bridge between the player bag and placed construction pieces.
##
## Every refusal is proven on a bag copy before the live container changes.
## Paid costs are recorded per placed uid so dismantling refunds exactly what
## was paid, once. Demo or recipe pieces without a record refund nothing.

const Bag = preload("res://systems/inventory/inventory_container.gd")
const FIRST_REFUND_INSTANCE_ID: int = 900000

var _bag: Bag
var _items: ItemCatalog
var _paid_costs: Dictionary[int, Array] = {}


func configure(bag: Bag, items: ItemCatalog) -> Error:
	if bag == null or items == null:
		return ERR_INVALID_PARAMETER
	_bag = bag
	_items = items
	_paid_costs.clear()
	return OK


# Costs come from the profile contract; an explicit override is not invented.
static func requirements_from_profile(profile: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var raw: Variant = profile.get("requirements", [])
	if not raw is Array:
		return result
	for entry: Variant in raw:
		if not entry is Dictionary:
			continue
		var item_id := str((entry as Dictionary).get("item_id", ""))
		var raw_quantity: Variant = (entry as Dictionary).get("quantity", 0)
		if item_id.is_empty() or not (raw_quantity is int or raw_quantity is float):
			continue
		var quantity := int(raw_quantity)
		if quantity <= 0:
			continue
		result.append({"item_id": item_id, "quantity": quantity})
	return result


func quantity_of(item_id: String) -> int:
	if _bag == null or item_id.is_empty():
		return 0
	var total := 0
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if not stack.is_empty() and str(stack.get("item_id", "")) == item_id:
			total += int(stack.get("quantity", 0))
	return total


func can_afford(requirements: Array) -> bool:
	if _bag == null or _items == null:
		return false
	var needed := _needed_units(requirements)
	for item_id: String in needed:
		if _items.definition(item_id).is_empty() or quantity_of(item_id) < int(needed[item_id]):
			return false
	return true


# @pre can_afford(requirements) was checked on the unchanged bag.
func debit(requirements: Array) -> bool:
	if _bag == null or _items == null:
		return false
	var needed := _needed_units(requirements)
	if needed.is_empty():
		return true
	for item_id: String in needed:
		if _items.definition(item_id).is_empty():
			return false
	var trial := _bag._transaction_copy()
	if not _remove_units(trial, needed):
		return false
	# SAFETY: the trial copy is identical to the live bag and no callback runs
	# between the simulation and this commit.
	return _remove_units(_bag, needed)


func can_refund(requirements: Array) -> bool:
	if _bag == null or _items == null:
		return false
	var trial := _bag._transaction_copy()
	return _grant_requirements(trial, requirements, _next_refund_instance(trial)) >= 0


# Refunds are atomic: capacity, weight and stacking are checked on a copy first.
func refund(requirements: Array) -> bool:
	if _bag == null or _items == null:
		return false
	if requirements.is_empty():
		return true
	var trial := _bag._transaction_copy()
	if _grant_requirements(trial, requirements, _next_refund_instance(trial)) < 0:
		return false
	# SAFETY: the live bag matches the trial copy; identical grants succeed.
	return _grant_requirements(_bag, requirements, _next_refund_instance(_bag)) >= 0


func record_paid(uid: int, requirements: Array) -> void:
	if uid <= 0:
		return
	var copy := _normalized_requirements(requirements)
	if copy.is_empty():
		return
	_paid_costs[uid] = copy


func paid_cost(uid: int) -> Array:
	return (_paid_costs.get(uid, []) as Array).duplicate(true)


func has_paid_cost(uid: int) -> bool:
	return _paid_costs.has(uid)


# Removes the record before returning, so a second dismantle can never refund it.
func take_paid(uid: int) -> Array:
	if not _paid_costs.has(uid):
		return []
	var cost: Array = _paid_costs[uid]
	_paid_costs.erase(uid)
	return (cost as Array).duplicate(true)


func paid_piece_count() -> int:
	return _paid_costs.size()


func _needed_units(requirements: Array) -> Dictionary:
	var needed: Dictionary = {}
	for raw: Variant in requirements:
		if not raw is Dictionary:
			return {}
		var entry: Dictionary = raw
		var item_id := str(entry.get("item_id", ""))
		var quantity := int(entry.get("quantity", 0))
		if item_id.is_empty() or quantity <= 0:
			return {}
		needed[item_id] = int(needed.get(item_id, 0)) + quantity
	return needed


func _normalized_requirements(requirements: Array) -> Array:
	var result: Array = []
	for raw: Variant in requirements:
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var item_id := str(entry.get("item_id", ""))
		var quantity := int(entry.get("quantity", 0))
		if item_id.is_empty() or quantity <= 0:
			continue
		result.append({"item_id": item_id, "quantity": quantity})
	return result


func _remove_units(container: Bag, needed: Dictionary) -> bool:
	for item_id: String in needed:
		var remaining := int(needed[item_id])
		for index in range(container.capacity()):
			if remaining <= 0:
				break
			var stack := container.slot(index)
			if stack.is_empty() or str(stack.get("item_id", "")) != item_id:
				continue
			var taken := mini(remaining, int(stack["quantity"]))
			var remainder := int(stack["quantity"]) - taken
			var identity := int(stack["instance_id"])
			container.remove(index)
			if remainder > 0 \
					and container.insert(index, identity, item_id, remainder) != Bag.Result.ACCEPTED:
				return false
			remaining -= taken
		if remaining > 0:
			return false
	return true


func _grant_requirements(container: Bag, requirements: Array, next_instance_id: int) -> int:
	for raw: Variant in requirements:
		if not raw is Dictionary:
			return -1
		var entry: Dictionary = raw
		var item_id := str(entry.get("item_id", ""))
		var quantity := int(entry.get("quantity", 0))
		if item_id.is_empty() or quantity <= 0:
			return -1
		next_instance_id = _grant_units(container, item_id, quantity, next_instance_id)
		if next_instance_id < 0:
			return -1
	return next_instance_id


func _grant_units(container: Bag, item_id: String, quantity: int,
		next_instance_id: int) -> int:
	var definition := _items.definition(item_id)
	if definition.is_empty():
		return -1
	var unit_weight := int(definition["weight_grams"])
	var max_stack := int(definition["max_stack"])
	var remaining := quantity
	for index in range(container.capacity()):
		if remaining <= 0:
			break
		var stack := container.slot(index)
		if stack.is_empty() or str(stack.get("item_id", "")) != item_id:
			continue
		if int(stack.get("unit_weight_grams", 0)) != unit_weight:
			continue
		var room := max_stack - int(stack["quantity"])
		if room <= 0:
			continue
		var added := mini(room, remaining)
		var updated := stack.duplicate(true)
		updated["quantity"] = int(stack["quantity"]) + added
		container.remove(index)
		if container.insert(index, int(updated["instance_id"]), item_id,
				int(updated["quantity"])) != Bag.Result.ACCEPTED:
			return -1
		remaining -= added
	while remaining > 0:
		var stack_quantity := mini(max_stack, remaining)
		var destination := container.first_free_slot()
		if destination < 0:
			return -1
		next_instance_id = _next_unused_instance(container, next_instance_id)
		if container.insert(destination, next_instance_id, item_id,
				stack_quantity) != Bag.Result.ACCEPTED:
			return -1
		next_instance_id += 1
		remaining -= stack_quantity
	return next_instance_id


func _next_refund_instance(container: Bag) -> int:
	var candidate := FIRST_REFUND_INSTANCE_ID
	for index in range(container.capacity()):
		var stack := container.slot(index)
		if not stack.is_empty():
			candidate = maxi(candidate, int(stack.get("instance_id", 0)) + 1)
	return _next_unused_instance(container, candidate)


func _next_unused_instance(container: Bag, candidate: int) -> int:
	var checked := maxi(1, candidate)
	while container.find_instance(checked) >= 0:
		checked += 1
	return checked
