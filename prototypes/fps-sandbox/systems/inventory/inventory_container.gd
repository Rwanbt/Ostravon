class_name InventoryContainer
extends RefCounted

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const MAX_SLOTS: int = 1024
const MAX_WEIGHT_GRAMS: int = 1000000000

enum Result { ACCEPTED, NOT_CONFIGURED, INVALID_SLOT, INVALID_INSTANCE,
	UNKNOWN_ITEM, INVALID_QUANTITY, OCCUPIED, TOO_HEAVY, EMPTY_SLOT }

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


# Instance IDs come from the authority, not the UI. Uniqueness here is container-local.
# This lot inserts complete stacks; splitting, merging and cross-container transfers follow.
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


func _valid_slot(index: int) -> bool:
	return index >= 0 and index < _slots.size()
