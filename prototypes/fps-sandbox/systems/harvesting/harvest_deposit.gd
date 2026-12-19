class_name HarvestDeposit
extends RefCounted

const Catalog = preload("res://systems/inventory/item_catalog.gd")

var _resource_id: String = ""
var _tool_id: String = ""
var _alternate_tool_id: String = ""
var _capacity: int = 0
var _remaining: int = 0
var _regeneration_seconds: float = 0.0
var _regeneration_left: float = 0.0


# Configuration is immutable for the lifetime of a deposit.
func configure(catalog: Catalog, resource_id: String, tool_id: String, capacity: int,
		regeneration_seconds: float = 0.0, alternate_tool_id: String = "") -> Error:
	if _capacity > 0:
		return ERR_ALREADY_IN_USE
	if catalog == null or capacity <= 0 or capacity > 1000000:
		return ERR_INVALID_PARAMETER
	if not is_finite(regeneration_seconds) or regeneration_seconds < 0.0:
		return ERR_INVALID_PARAMETER
	if catalog.definition(resource_id).get("category", "") != "resource":
		return ERR_INVALID_DATA
	if catalog.definition(tool_id).get("category", "") != "tool":
		return ERR_INVALID_DATA
	if not alternate_tool_id.is_empty() \
			and catalog.definition(alternate_tool_id).get("category", "") != "tool":
		return ERR_INVALID_DATA
	_resource_id = resource_id
	_tool_id = tool_id
	_alternate_tool_id = alternate_tool_id
	_capacity = capacity
	_remaining = capacity
	_regeneration_seconds = regeneration_seconds
	return OK


func resource_id() -> String:
	return _resource_id


func required_tool_id() -> String:
	return _tool_id


func alternate_tool_id() -> String:
	return _alternate_tool_id


func capacity() -> int:
	return _capacity


func remaining() -> int:
	return _remaining


func is_depleted() -> bool:
	return _capacity > 0 and _remaining == 0


func accepts_tool(item_id: String) -> bool:
	if _capacity <= 0:
		return false
	return item_id == _tool_id \
		or (not _alternate_tool_id.is_empty() and item_id == _alternate_tool_id)


# The harvest transaction must grant the resource before committing this
# synchronous decrement. No UI, physics, or client input should call it directly.
func consume(quantity: int) -> bool:
	if quantity <= 0 or quantity > _remaining:
		return false
	_remaining -= quantity
	if _remaining == 0:
		_regeneration_left = _regeneration_seconds
	return true


# Zero duration disables automatic regeneration. The authority owns elapsed
# simulation time; no wall clock or client-provided timestamp enters this model.
func regeneration_enabled() -> bool:
	return _regeneration_seconds > 0.0


func regeneration_left() -> float:
	return _regeneration_left


# Returns true exactly on transition from exhausted to available.
# Partially harvested deposits do not refill in this prototype.
func advance(delta: float) -> bool:
	if not is_depleted() or not regeneration_enabled():
		return false
	if not is_finite(delta) or delta <= 0.0:
		return false
	_regeneration_left = maxf(0.0, _regeneration_left - delta)
	if _regeneration_left > 0.0:
		return false
	_remaining = _capacity
	return true
