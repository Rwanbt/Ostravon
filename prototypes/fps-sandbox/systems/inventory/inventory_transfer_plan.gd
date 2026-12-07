class_name InventoryTransferPlan
extends RefCounted

const Bag = preload("res://systems/inventory/inventory_container.gd")


# Whole stacks only. Project occupied slots before calling the existing atomic
# transaction. No state is changed when a later destination cannot fit.
static func transfer(source: Bag, destination: Bag, ids: Array[int]) -> Bag.Result:
	if source == null or destination == null:
		return Bag.Result.NOT_CONFIGURED
	if source == destination or ids.is_empty() or ids.size() > source.capacity():
		return Bag.Result.INVALID_SELECTION
	var free: Array[int] = []
	for index in range(destination.capacity()):
		if destination.slot(index).is_empty():
			free.append(index)
	if free.size() < ids.size():
		return Bag.Result.OCCUPIED
	var selection: Array[Dictionary] = []
	for index in range(ids.size()):
		var position := source.find_instance(ids[index])
		var stack := source.slot(position)
		if stack.is_empty():
			return Bag.Result.INVALID_INSTANCE
		selection.append({"source": position, "destination": free[index],
			"instance_id": ids[index], "quantity": stack["quantity"]})
	return source.transfer_group_to(destination, selection)


static func occupied_ids(bag: Bag) -> Array[int]:
	var ids: Array[int] = []
	if bag == null:
		return ids
	for index in range(bag.capacity()):
		var stack := bag.slot(index)
		if not stack.is_empty():
			ids.append(int(stack["instance_id"]))
	return ids
