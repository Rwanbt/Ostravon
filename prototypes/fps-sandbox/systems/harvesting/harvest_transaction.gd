class_name HarvestTransaction
extends RefCounted

const Bag = preload("res://systems/inventory/inventory_container.gd")
const Equipment = preload("res://systems/inventory/inventory_tool_equipment.gd")
const Deposit = preload("res://systems/harvesting/harvest_deposit.gd")
const REACH_METERS: float = 2.5

enum Result { ACCEPTED, INVALID_CONTEXT, OUT_OF_REACH, BLOCKED, WRONG_TOOL,
	DEPLETED, INVENTORY_REFUSED }

var last_inventory_result: Bag.Result = Bag.Result.ACCEPTED


# Authority-only synchronous transaction. The caller resolves the actor, ray
# hit and fresh instance ID; the client must never supply those as trusted data.
func harvest(bag: Bag, equipment: Equipment, deposit: Deposit, distance: float,
		visible: bool, new_instance_id: int) -> Result:
	last_inventory_result = Bag.Result.ACCEPTED
	if bag == null or equipment == null or not equipment.belongs_to(bag):
		return Result.INVALID_CONTEXT
	var context := _check_context(bag, deposit, distance, visible)
	if context != Result.ACCEPTED:
		return context
	if not _has_required_tool(equipment, deposit):
		return Result.WRONG_TOOL
	return _grant(bag, deposit, new_instance_id)


# The authority must only call this for material already cut and available.
func recover(bag: Bag, deposit: Deposit, distance: float, visible: bool,
		new_instance_id: int) -> Result:
	last_inventory_result = Bag.Result.ACCEPTED
	var context := _check_context(bag, deposit, distance, visible)
	if context != Result.ACCEPTED:
		return context
	return _grant(bag, deposit, new_instance_id)


# Extraction detaches one unit from the deposit and leaves it in the world.
# Recovery is a separate step, so a strike never credits an inventory: nothing
# exists in a bag until the detached fragment is picked up.
func extract(equipment: Equipment, deposit: Deposit, distance: float, visible: bool) -> Result:
	last_inventory_result = Bag.Result.ACCEPTED
	if deposit == null or deposit.capacity() <= 0 or equipment == null:
		return Result.INVALID_CONTEXT
	var reach := _check_reach(distance, visible)
	if reach != Result.ACCEPTED:
		return reach
	if not _has_required_tool(equipment, deposit):
		return Result.WRONG_TOOL
	if deposit.is_depleted() or not deposit.consume(1):
		return Result.DEPLETED
	return Result.ACCEPTED


func _has_required_tool(equipment: Equipment, deposit: Deposit) -> bool:
	if equipment.matches_tool(deposit.required_tool_id()):
		return true
	var alternate := deposit.alternate_tool_id()
	return not alternate.is_empty() and equipment.matches_tool(alternate)


func _check_context(bag: Bag, deposit: Deposit, distance: float, visible: bool) -> Result:
	if bag == null or deposit == null or deposit.capacity() <= 0:
		return Result.INVALID_CONTEXT
	return _check_reach(distance, visible)


func _check_reach(distance: float, visible: bool) -> Result:
	if not is_finite(distance) or distance < 0.0:
		return Result.INVALID_CONTEXT
	if distance > REACH_METERS:
		return Result.OUT_OF_REACH
	if not visible:
		return Result.BLOCKED
	return Result.ACCEPTED


func _grant(bag: Bag, deposit: Deposit, new_instance_id: int) -> Result:
	if deposit.is_depleted():
		return Result.DEPLETED
	last_inventory_result = bag.grant_resource_unit(deposit.resource_id(), new_instance_id)
	if last_inventory_result != Bag.Result.ACCEPTED:
		return Result.INVENTORY_REFUSED
	# No callbacks or yields occur between the reserve check and this decrement.
	var consumed := deposit.consume(1)
	assert(consumed, "Validated reserve must permit consumption")
	return Result.ACCEPTED
