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
	if bag == null or equipment == null or deposit == null:
		return Result.INVALID_CONTEXT
	if not equipment.belongs_to(bag) or deposit.capacity() <= 0:
		return Result.INVALID_CONTEXT
	if not is_finite(distance) or distance < 0.0:
		return Result.INVALID_CONTEXT
	if distance > REACH_METERS:
		return Result.OUT_OF_REACH
	if not visible:
		return Result.BLOCKED
	if not equipment.matches_tool(deposit.required_tool_id()):
		return Result.WRONG_TOOL
	if deposit.is_depleted():
		return Result.DEPLETED
	last_inventory_result = bag.grant_resource_unit(deposit.resource_id(), new_instance_id)
	if last_inventory_result != Bag.Result.ACCEPTED:
		return Result.INVENTORY_REFUSED
	# No callbacks or yields occur between the reserve check and this decrement.
	var consumed := deposit.consume(1)
	assert(consumed, "Validated reserve must permit consumption")
	return Result.ACCEPTED
