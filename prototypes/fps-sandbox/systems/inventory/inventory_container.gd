class_name InventoryContainer
extends RefCounted

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const MAX_SLOTS: int = 1024
const MAX_WEIGHT_GRAMS: int = 1000000000

enum Result { ACCEPTED, NOT_CONFIGURED, INVALID_SLOT, INVALID_INSTANCE,
	UNKNOWN_ITEM, INVALID_QUANTITY, OCCUPIED, TOO_HEAVY, EMPTY_SLOT,
	INCOMPATIBLE_STACK, CATALOG_MISMATCH, INVALID_SELECTION }

var _catalog: Catalog
var _slots: Array[Dictionary] = []
var _max_weight_grams: int = 0


# A configured container has fixed limits; resizing requires a later migration.
func configure(catalog: Catalog, capacity: int, max_weight_grams: int) -> Error:
	if _catalog != null:
		return ERR_ALREADY_IN_USE
	if catalog == null or capacity <= 0 or capacity > MAX_SLOTS:
		return ERR_INVALID_PARAMETER
	if max_weight_grams <= 0 or max_weight_grams > MAX_WEIGHT_GRAMS:
		return ERR_INVALID_PARAMETER
	_catalog = catalog
	_max_weight_grams = max_weight_grams
	for index in range(capacity):
		_slots.append({})
	return OK


func capacity() -> int:
	return _slots.size()


func max_weight_grams() -> int:
	return _max_weight_grams


func weight_grams() -> int:
	var total: int = 0
	for stack: Dictionary in _slots:
		if not stack.is_empty():
			total += int(stack["unit_weight_grams"]) * int(stack["quantity"])
	return total


func slot(index: int) -> Dictionary:
	if not _valid_slot(index):
		return {}
	return _slots[index].duplicate(true)


func first_free_slot() -> int:
	for index in range(_slots.size()):
		if _slots[index].is_empty():
			return index
	return -1


func find_instance(instance_id: int) -> int:
	if instance_id <= 0:
		return -1
	for index in range(_slots.size()):
		if _slots[index].get("instance_id", 0) == instance_id:
			return index
	return -1


# Resolve against the owning catalog, never a client-provided category.
func category_of(instance_id: int) -> String:
	var index := find_instance(instance_id)
	if index < 0 or _catalog == null:
		return ""
	return _catalog.definition(_slots[index]["item_id"]).get("category", "")


# Instance IDs come from the authority, not the UI. Uniqueness here is container-local.
# Use transfer_to for existing stacks; insert is only for authority-created items.
func insert(index: int, instance_id: int, item_id: String, quantity: int) -> Result:
	if _catalog == null:
		return Result.NOT_CONFIGURED
	if not _valid_slot(index):
		return Result.INVALID_SLOT
	if instance_id <= 0 or find_instance(instance_id) != -1:
		return Result.INVALID_INSTANCE
	if not _slots[index].is_empty():
		return Result.OCCUPIED
	var definition := _catalog.definition(item_id)
	if definition.is_empty():
		return Result.UNKNOWN_ITEM
	if quantity <= 0 or quantity > int(definition["max_stack"]):
		return Result.INVALID_QUANTITY
	var unit_weight: int = definition["weight_grams"]
	if unit_weight * quantity > _max_weight_grams - weight_grams():
		return Result.TOO_HEAVY
	# Preserve the admitted weight even if a lab catalog is reloaded later.
	_slots[index] = {"instance_id": instance_id, "item_id": item_id,
		"quantity": quantity, "unit_weight_grams": unit_weight}
	return Result.ACCEPTED


# Authority-created resource unit. Prefer an existing compatible stack; only
# allocate a new stack when necessary. Failed grants never change the bag.
func grant_resource_unit(item_id: String, new_instance_id: int) -> Result:
	if _catalog == null:
		return Result.NOT_CONFIGURED
	var definition := _catalog.definition(item_id)
	if definition.get("category", "") != "resource":
		return Result.UNKNOWN_ITEM
	var unit_weight: int = definition["weight_grams"]
	if unit_weight > _max_weight_grams - weight_grams():
		return Result.TOO_HEAVY
	for stack: Dictionary in _slots:
		if stack.get("item_id", "") != item_id:
			continue
		if stack["unit_weight_grams"] != unit_weight:
			return Result.CATALOG_MISMATCH
		if int(stack["quantity"]) < int(definition["max_stack"]):
			stack["quantity"] = int(stack["quantity"]) + 1
			return Result.ACCEPTED
	var destination := first_free_slot()
	if destination < 0:
		return Result.OCCUPIED
	return insert(destination, new_instance_id, item_id, 1)


func remove(index: int) -> Dictionary:
	if not _valid_slot(index):
		return {}
	var stack := _slots[index]
	_slots[index] = {}
	return stack


func move(source: int, destination: int) -> Result:
	if _catalog == null:
		return Result.NOT_CONFIGURED
	if not _valid_slot(source) or not _valid_slot(destination):
		return Result.INVALID_SLOT
	if _slots[source].is_empty():
		return Result.EMPTY_SLOT
	if source == destination:
		return Result.ACCEPTED
	var stack := _slots[source]
	_slots[source] = _slots[destination]
	_slots[destination] = stack
	return Result.ACCEPTED


# Authority-only, synchronous transaction. Source identity detects stale slot selections.
# A partial move into an empty slot needs a new, authority-allocated instance ID.
func transfer_to(destination: InventoryContainer, source_index: int, destination_index: int,
		expected_instance_id: int, quantity: int, new_instance_id: int = 0) -> Result:
	if _catalog == null or destination == null or destination._catalog == null:
		return Result.NOT_CONFIGURED
	if _catalog != destination._catalog:
		return Result.CATALOG_MISMATCH
	if not _valid_slot(source_index) or not destination._valid_slot(destination_index):
		return Result.INVALID_SLOT
	if destination == self and source_index == destination_index:
		return Result.INVALID_SLOT
	var source := _slots[source_index]
	if source.is_empty():
		return Result.EMPTY_SLOT
	if expected_instance_id <= 0 or source["instance_id"] != expected_instance_id:
		return Result.INVALID_INSTANCE
	if quantity <= 0 or quantity > int(source["quantity"]):
		return Result.INVALID_QUANTITY
	if destination != self and destination.find_instance(expected_instance_id) != -1:
		return Result.INVALID_INSTANCE
	var definition := _catalog.definition(source["item_id"])
	if definition.is_empty():
		return Result.UNKNOWN_ITEM
	if int(definition["weight_grams"]) != int(source["unit_weight_grams"]):
		return Result.CATALOG_MISMATCH
	var existing := destination._slots[destination_index]
	var check := _check_destination(destination, source, existing, quantity,
		new_instance_id, int(definition["max_stack"]))
	if check != Result.ACCEPTED:
		return check
	var moved_weight := int(source["unit_weight_grams"]) * quantity
	if destination != self and moved_weight > destination._max_weight_grams - destination.weight_grams():
		return Result.TOO_HEAVY
	_commit_transfer(destination, source_index, destination_index, quantity, new_instance_id)
	return Result.ACCEPTED


# Plan on copies so a refused pickup leaves both inventories untouched.
func transfer_stack_auto(destination: InventoryContainer, source_index: int) -> Result:
	if _catalog == null or destination == null or destination._catalog == null:
		return Result.NOT_CONFIGURED
	if _catalog != destination._catalog:
		return Result.CATALOG_MISMATCH
	if destination == self or not _valid_slot(source_index):
		return Result.INVALID_SLOT
	var source := _slots[source_index]
	if source.is_empty():
		return Result.EMPTY_SLOT
	var source_copy := _transaction_copy()
	var destination_copy := destination._transaction_copy()
	var result := source_copy._fill_compatible_slots(destination_copy, source_index)
	if result != Result.ACCEPTED:
		return result
	_slots = source_copy._slots
	destination._slots = destination_copy._slots
	return Result.ACCEPTED


# Authority-only synchronous transaction. Move exactly `quantity` units of one
# item into `destination`, filling compatible stacks first. A partial move into
# an empty slot consumes a fresh authority instance ID. Nothing changes when any
# later slot cannot fit, so a shop can settle money only after ACCEPTED.
# @pre No yield between planning and commit. `next_instance_id` is authority-owned.
func transfer_item_auto(destination: InventoryContainer, item_id: String,
		quantity: int, next_instance_id: int) -> Result:
	if _catalog == null or destination == null or destination._catalog == null:
		return Result.NOT_CONFIGURED
	if _catalog != destination._catalog:
		return Result.CATALOG_MISMATCH
	if destination == self:
		return Result.INVALID_SELECTION
	var definition := _catalog.definition(item_id)
	if definition.is_empty():
		return Result.UNKNOWN_ITEM
	if quantity <= 0 or quantity > _item_quantity(item_id):
		return Result.INVALID_QUANTITY
	if next_instance_id <= 0:
		return Result.INVALID_INSTANCE
	var source_copy := _transaction_copy()
	var destination_copy := destination._transaction_copy()
	var plan := source_copy._move_item_units(destination_copy, item_id, quantity,
		next_instance_id)
	if plan["result"] != Result.ACCEPTED:
		return int(plan["result"])
	_slots = source_copy._slots
	destination._slots = destination_copy._slots
	return Result.ACCEPTED


func _item_quantity(item_id: String) -> int:
	var total: int = 0
	for stack: Dictionary in _slots:
		if not stack.is_empty() and stack["item_id"] == item_id:
			total += int(stack["quantity"])
	return total


func _move_item_units(destination: InventoryContainer, item_id: String, quantity: int,
		next_instance_id: int) -> Dictionary:
	var remaining := quantity
	var next_id := next_instance_id
	var max_stack := int(_catalog.definition(item_id)["max_stack"])
	for index in range(_slots.size()):
		if remaining <= 0:
			break
		var stack := _slots[index]
		if stack.is_empty() or stack["item_id"] != item_id:
			continue
		var from_stack := mini(remaining, int(stack["quantity"]))
		var moved := 0
		while moved < from_stack:
			var current := _slots[index]
			var destination_index := destination._compatible_target(current)
			var empty := destination_index < 0
			var room := max_stack
			if empty:
				destination_index = destination.first_free_slot()
				if destination_index < 0:
					return {"result": Result.OCCUPIED}
			else:
				room = max_stack - int(destination._slots[destination_index]["quantity"])
			var take := mini(from_stack - moved, room)
			if take <= 0:
				return {"result": Result.INVALID_SELECTION}
			var split_id := 0
			if empty and take < int(current["quantity"]):
				split_id = next_id
				next_id += 1
			var result := transfer_to(destination, index, destination_index,
				int(current["instance_id"]), take, split_id)
			if result != Result.ACCEPTED:
				return {"result": result}
			moved += take
			remaining -= take
	return {"result": Result.ACCEPTED if remaining == 0 else Result.INVALID_QUANTITY}


func _compatible_target(stack: Dictionary) -> int:
	var max_stack := int(_catalog.definition(stack["item_id"])["max_stack"])
	for index in range(_slots.size()):
		var existing := _slots[index]
		if existing.is_empty() or not _stacks_compatible(stack, existing):
			continue
		if int(existing["quantity"]) < max_stack:
			return index
	return -1


func _fill_compatible_slots(destination: InventoryContainer, source_index: int) -> Result:
	var source := _slots[source_index]
	var max_stack := int(_catalog.definition(source["item_id"])["max_stack"])
	for index in range(destination.capacity()):
		var existing := destination._slots[index]
		if existing.is_empty() or not _stacks_compatible(source, existing):
			continue
		var amount := mini(max_stack - int(existing["quantity"]), int(source["quantity"]))
		if amount <= 0:
			continue
		var result := transfer_to(destination, source_index, index, source["instance_id"], amount)
		if result != Result.ACCEPTED or _slots[source_index].is_empty():
			return result
	return transfer_to(destination, source_index, destination.first_free_slot(),
		source["instance_id"], source["quantity"])


func _stacks_compatible(source: Dictionary, existing: Dictionary) -> bool:
	# Identity and count belong to the stacks. All item properties must match.
	var properties := source.duplicate()
	properties.erase("instance_id")
	properties.erase("quantity")
	var other := existing.duplicate()
	other.erase("instance_id")
	other.erase("quantity")
	return properties == other


func _check_destination(destination: InventoryContainer, source: Dictionary, existing: Dictionary,
		quantity: int, new_instance_id: int, max_stack: int) -> Result:
	if not existing.is_empty():
		if not _stacks_compatible(source, existing):
			return Result.INCOMPATIBLE_STACK
		if new_instance_id != 0:
			return Result.INVALID_INSTANCE
		if int(existing["quantity"]) + quantity > max_stack:
			return Result.INVALID_QUANTITY
	else:
		if quantity > max_stack:
			return Result.INVALID_QUANTITY
		if quantity == int(source["quantity"]):
			if new_instance_id != 0:
				return Result.INVALID_INSTANCE
		elif new_instance_id <= 0 or find_instance(new_instance_id) != -1 or destination.find_instance(new_instance_id) != -1:
			return Result.INVALID_INSTANCE
	return Result.ACCEPTED


func _commit_transfer(destination: InventoryContainer, source_index: int, destination_index: int,
		quantity: int, new_instance_id: int) -> void:
	var source := _slots[source_index]
	var existing := destination._slots[destination_index]
	var remainder := int(source["quantity"]) - quantity
	if existing.is_empty():
		var moved := source.duplicate(true)
		moved["quantity"] = quantity
		if remainder > 0:
			moved["instance_id"] = new_instance_id
		destination._slots[destination_index] = moved
	else:
		existing["quantity"] = int(existing["quantity"]) + quantity
	if remainder == 0:
		_slots[source_index] = {}
	else:
		source["quantity"] = remainder


# Whole-stack batch between distinct containers. Explicit destinations allow merges.
# The authority resolves permissions and allocates identities before calling this method.
func transfer_group_to(destination: InventoryContainer, selection: Array[Dictionary]) -> Result:
	if _catalog == null or destination == null or destination._catalog == null:
		return Result.NOT_CONFIGURED
	if _catalog != destination._catalog:
		return Result.CATALOG_MISMATCH
	if destination == self or selection.is_empty() or selection.size() > capacity():
		return Result.INVALID_SELECTION
	var seen: Dictionary[int, bool] = {}
	var source_copy := _transaction_copy()
	var destination_copy := destination._transaction_copy()
	for entry: Dictionary in selection:
		for key: String in ["source", "destination", "instance_id", "quantity"]:
			if not entry.get(key) is int:
				return Result.INVALID_SELECTION
		var source_index: int = entry["source"]
		if seen.has(source_index):
			return Result.INVALID_SELECTION
		seen[source_index] = true
		if not _valid_slot(source_index):
			return Result.INVALID_SLOT
		var original := _slots[source_index]
		if original.is_empty():
			return Result.EMPTY_SLOT
		if original["instance_id"] != entry["instance_id"]:
			return Result.INVALID_INSTANCE
		if original["quantity"] != entry["quantity"]:
			return Result.INVALID_QUANTITY
		var result := source_copy.transfer_to(destination_copy, source_index,
			entry["destination"], entry["instance_id"], entry["quantity"])
		if result != Result.ACCEPTED:
			return result
	# No live state changed before this point. No yields or callbacks between commits.
	_slots = source_copy._slots
	destination._slots = destination_copy._slots
	return Result.ACCEPTED


func _transaction_copy() -> InventoryContainer:
	var copy := InventoryContainer.new()
	copy._catalog = _catalog
	copy._max_weight_grams = _max_weight_grams
	for stack: Dictionary in _slots:
		copy._slots.append(stack.duplicate(true))
	return copy


func _valid_slot(index: int) -> bool:
	return index >= 0 and index < _slots.size()
