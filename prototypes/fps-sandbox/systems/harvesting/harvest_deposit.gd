class_name HarvestDeposit
extends RefCounted

const Catalog = preload("res://systems/inventory/item_catalog.gd")

var _resource_id: String = ""
var _tool_id: String = ""
var _capacity: int = 0
var _remaining: int = 0


# Configuration is immutable for the lifetime of a deposit.
func configure(catalog: Catalog, resource_id: String, tool_id: String, capacity: int) -> Error:
	if _capacity > 0:
		return ERR_ALREADY_IN_USE
	if catalog == null or capacity <= 0 or capacity > 1000000:
		return ERR_INVALID_PARAMETER
	if catalog.definition(resource_id).get("category", "") != "resource":
		return ERR_INVALID_DATA
	if catalog.definition(tool_id).get("category", "") != "tool":
		return ERR_INVALID_DATA
	_resource_id = resource_id
	_tool_id = tool_id
	_capacity = capacity
	_remaining = capacity
	return OK


func resource_id() -> String:
	return _resource_id


func required_tool_id() -> String:
	return _tool_id


func capacity() -> int:
	return _capacity


func remaining() -> int:
	return _remaining


func is_depleted() -> bool:
	return _capacity > 0 and _remaining == 0


func accepts_tool(item_id: String) -> bool:
	return _capacity > 0 and item_id == _tool_id


# The future harvest transaction must grant the resource before committing this
# synchronous decrement. No UI, physics, or client input should call it directly.
func consume(quantity: int) -> bool:
	if quantity <= 0 or quantity > _remaining:
		return false
	_remaining -= quantity
	return true
