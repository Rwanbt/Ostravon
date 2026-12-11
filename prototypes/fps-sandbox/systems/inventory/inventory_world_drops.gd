class_name InventoryWorldDrops
extends RefCounted

const Bag = preload("res://systems/inventory/inventory_container.gd")
const Catalog = preload("res://systems/inventory/item_catalog.gd")

var _catalog: Catalog
var _drops: Dictionary[int, Dictionary] = {}
var _next_drop_id: int = 1


func _init(catalog: Catalog) -> void:
	_catalog = catalog


# The caller must validate world placement, actor permissions and reach.
# A one-slot container owns the dropped stack until pickup succeeds.
func drop_stack(bag: Bag, instance_id: int, position: Vector3) -> int:
	if bag == null or _catalog == null or not position.is_finite():
		return 0
	var source := bag.find_instance(instance_id)
	var stack := bag.slot(source)
	if stack.is_empty():
		return 0
	var storage := Bag.new()
	if storage.configure(_catalog, 1, Bag.MAX_WEIGHT_GRAMS) != OK:
		return 0
	if bag.transfer_to(storage, source, 0, instance_id, stack["quantity"]) != Bag.Result.ACCEPTED:
		return 0
	return _register(storage, position)


# An unsuccessful pickup leaves the world stack untouched.
# The caller may suggest a destination (free slot or compatible partial stack);
# a negative value falls back to the first free slot.
func pickup_stack(bag: Bag, drop_id: int, destination_index: int = -1) -> bool:
	if bag == null or not _drops.has(drop_id):
		return false
	var destination := destination_index if destination_index >= 0 else bag.first_free_slot()
	if destination < 0:
		return false
	var storage: Bag = _drops[drop_id]["storage"]
	if storage.capacity() != 1:
		return false
	var stack := storage.slot(0)
	if stack.is_empty():
		return false
	if storage.transfer_to(bag, 0, destination, stack["instance_id"], stack["quantity"]) != Bag.Result.ACCEPTED:
		return false
	_drops.erase(drop_id)
	return true


func snapshot(drop_id: int) -> Dictionary:
	if not _drops.has(drop_id):
		return {}
	var entry: Dictionary = _drops[drop_id]
	var storage: Bag = entry["storage"]
	var stacks: Array[Dictionary] = []
	for index in range(storage.capacity()):
		var stack := storage.slot(index)
		if not stack.is_empty():
			stacks.append(stack)
	return {"drop_id": drop_id, "position": entry["position"],
		"stack": storage.slot(0) if storage.capacity() == 1 else {},
		"stacks": stacks, "is_group": storage.capacity() > 1}


func count() -> int:
	return _drops.size()


# Read-only view for tests and view synchronisation. Sorted for determinism.
func drop_ids() -> Array[int]:
	var ids: Array[int] = []
	for key: int in _drops.keys():
		ids.append(key)
	ids.sort()
	return ids


# Group contents use the same container transaction as ordinary inventory transfers.
# The caller supplies authority-resolved identities after validating placement.
func drop_group(bag: Bag, instance_ids: Array[int], position: Vector3) -> int:
	if bag == null or _catalog == null or not position.is_finite():
		return 0
	if instance_ids.size() < 2 or instance_ids.size() > bag.capacity():
		return 0
	var selection: Array[Dictionary] = []
	for index in range(instance_ids.size()):
		var source := bag.find_instance(instance_ids[index])
		var stack := bag.slot(source)
		if stack.is_empty():
			return 0
		selection.append({"source": source, "destination": index,
			"instance_id": instance_ids[index], "quantity": stack["quantity"]})
	var storage := Bag.new()
	if storage.configure(_catalog, selection.size(), Bag.MAX_WEIGHT_GRAMS) != OK:
		return 0
	if bag.transfer_group_to(storage, selection) != Bag.Result.ACCEPTED:
		return 0
	return _register(storage, position)


# Full retrieval is atomic. Until the container UI exists, the recipient
# must have a separate free slot for every stack; no implicit merges.
func pickup_group(bag: Bag, drop_id: int) -> bool:
	if bag == null or not _drops.has(drop_id):
		return false
	var storage: Bag = _drops[drop_id]["storage"]
	if storage.capacity() < 2:
		return false
	var free_slots: Array[int] = []
	for index in range(bag.capacity()):
		if bag.slot(index).is_empty():
			free_slots.append(index)
	if free_slots.size() < storage.capacity():
		return false
	var selection: Array[Dictionary] = []
	for index in range(storage.capacity()):
		var stack := storage.slot(index)
		if stack.is_empty():
			return false
		selection.append({"source": index, "destination": free_slots[index],
			"instance_id": stack["instance_id"], "quantity": stack["quantity"]})
	if storage.transfer_group_to(bag, selection) != Bag.Result.ACCEPTED:
		return false
	_drops.erase(drop_id)
	return true


func _register(storage: Bag, position: Vector3) -> int:
	var drop_id := _next_drop_id
	_next_drop_id += 1
	_drops[drop_id] = {"storage": storage, "position": position}
	return drop_id
