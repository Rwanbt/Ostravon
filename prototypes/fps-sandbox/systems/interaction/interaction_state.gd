class_name InteractionState
extends RefCounted

# Lab values, not the final inventory or gameplay rules.
const MAX_REACH_METERS: float = 2.5
const WORLD_OWNER: int = 0
const UNKNOWN_OWNER: int = -1

enum Action { PICK_UP, DROP }
enum Result {
	ACCEPTED,
	INVALID_REQUEST,
	REPEATED_REQUEST,
	INVALID_ACTION,
	UNKNOWN_TARGET,
	INVALID_GEOMETRY,
	OUT_OF_REACH,
	BLOCKED,
	UNAVAILABLE,
	NOT_HELD,
}

var _holders: Dictionary[int, int] = {}
var _last_request: Dictionary[int, int] = {}


func register_target(target_id: int) -> bool:
	if target_id <= 0 or _holders.has(target_id):
		return false
	_holders[target_id] = WORLD_OWNER
	return true


func holder_of(target_id: int) -> int:
	return _holders.get(target_id, UNKNOWN_OWNER)


# Only the authority may call this. Actor identity comes from the connection;
# distance and visibility come from authoritative geometry. For DROP, they
# describe the proposed placement, which must also be validated by the caller.
# Request IDs increase per actor for the lifetime of this state instance.
func apply_request(actor_id: int, request_id: int, action: int, target_id: int,
		distance: float, visible: bool) -> Result:
	if actor_id <= 0 or request_id <= 0:
		return Result.INVALID_REQUEST
	if request_id <= _last_request.get(actor_id, 0):
		return Result.REPEATED_REQUEST
	_last_request[actor_id] = request_id
	if action != Action.PICK_UP and action != Action.DROP:
		return Result.INVALID_ACTION
	if not _holders.has(target_id):
		return Result.UNKNOWN_TARGET
	if not is_finite(distance) or distance < 0.0:
		return Result.INVALID_GEOMETRY
	if distance > MAX_REACH_METERS:
		return Result.OUT_OF_REACH
	if not visible:
		return Result.BLOCKED
	var holder: int = _holders[target_id]
	if action == Action.PICK_UP:
		if holder != WORLD_OWNER:
			return Result.UNAVAILABLE
		_holders[target_id] = actor_id
	else:
		if holder != actor_id:
			return Result.NOT_HELD
		_holders[target_id] = WORLD_OWNER
	return Result.ACCEPTED


# Authority-only lifecycle operation, after a safe world placement was found.
func recover_target(actor_id: int, target_id: int) -> bool:
	if actor_id <= 0 or holder_of(target_id) != actor_id:
		return false
	_holders[target_id] = WORLD_OWNER
	return true


func forget_actor(actor_id: int) -> bool:
	if _holders.values().has(actor_id):
		return false
	_last_request.erase(actor_id)
	return true
