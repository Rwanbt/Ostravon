extends SceneTree

const State = preload("res://systems/interaction/interaction_state.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_test_pickup_and_drop()
	_test_geometry()
	_test_replayed_requests()
	_test_invalid_requests()
	print("Interaction state: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _test_pickup_and_drop() -> void:
	var state := State.new()
	_expect(state.register_target(10), "Register a world object")
	_expect(state.holder_of(10) == State.WORLD_OWNER, "Object starts in the world")
	_expect(state.apply_request(1, 1, State.Action.PICK_UP, 10, 1.0, true)
		== State.Result.ACCEPTED, "First actor picks up object")
	_expect(state.apply_request(2, 1, State.Action.PICK_UP, 10, 1.0, true)
		== State.Result.UNAVAILABLE, "Second actor cannot acquire the same object")
	_expect(state.apply_request(2, 2, State.Action.DROP, 10, 1.0, true)
		== State.Result.NOT_HELD, "Second actor cannot drop another actor's object")
	_expect(state.holder_of(10) == 1, "Rejected actions preserve ownership")
	_expect(state.apply_request(1, 2, State.Action.DROP, 10, 1.0, true)
		== State.Result.ACCEPTED, "Owner can drop object")
	_expect(state.apply_request(2, 3, State.Action.PICK_UP, 10, 1.0, true)
		== State.Result.ACCEPTED and state.holder_of(10) == 2,
		"Another actor can pick up the released object")


func _test_geometry() -> void:
	var state := State.new()
	state.register_target(10)
	_expect(state.apply_request(1, 1, State.Action.PICK_UP, 10, State.MAX_REACH_METERS + 0.01, true)
		== State.Result.OUT_OF_REACH, "Out-of-reach object is rejected")
	_expect(state.apply_request(1, 2, State.Action.PICK_UP, 10, 1.0, false)
		== State.Result.BLOCKED, "Occluded object is rejected")
	_expect(state.apply_request(1, 3, State.Action.PICK_UP, 10, NAN, true)
		== State.Result.INVALID_GEOMETRY, "Non-finite geometry is rejected")
	_expect(state.holder_of(10) == State.WORLD_OWNER, "Invalid geometry never transfers ownership")
	_expect(state.apply_request(1, 4, State.Action.PICK_UP, 10, State.MAX_REACH_METERS, true)
		== State.Result.ACCEPTED, "Reach boundary is inclusive")
	_expect(state.apply_request(1, 5, State.Action.DROP, 10, 1.0, false)
		== State.Result.BLOCKED and state.holder_of(10) == 1,
		"Blocked placement does not release the object")


func _test_replayed_requests() -> void:
	var state := State.new()
	state.register_target(10)
	state.register_target(20)
	_expect(state.apply_request(1, 1, State.Action.PICK_UP, 10, 1.0, true)
		== State.Result.ACCEPTED, "Original request succeeds")
	_expect(state.apply_request(1, 1, State.Action.PICK_UP, 20, 1.0, true)
		== State.Result.REPEATED_REQUEST and state.holder_of(20) == State.WORLD_OWNER,
		"Reused request ID cannot mutate a different target")
	_expect(state.apply_request(1, 3, State.Action.DROP, 10, 1.0, true)
		== State.Result.ACCEPTED, "Later request succeeds")
	_expect(state.apply_request(1, 2, State.Action.PICK_UP, 10, 1.0, true)
		== State.Result.REPEATED_REQUEST and state.holder_of(10) == State.WORLD_OWNER,
		"Out-of-order request cannot undo a later action")
	_expect(state.apply_request(1, 4, State.Action.PICK_UP, 99, 1.0, true)
		== State.Result.UNKNOWN_TARGET, "Failed request receives an explicit result")
	_expect(state.apply_request(1, 4, State.Action.PICK_UP, 20, 1.0, true)
		== State.Result.REPEATED_REQUEST, "Failed request ID cannot be reused")


func _test_invalid_requests() -> void:
	var state := State.new()
	_expect(not state.register_target(0), "Zero is reserved and cannot identify an object")
	state.register_target(10)
	state.apply_request(1, 1, State.Action.PICK_UP, 10, 1.0, true)
	_expect(not state.register_target(10) and state.holder_of(10) == 1,
		"Duplicate registration cannot reset ownership")
	_expect(state.apply_request(0, 1, State.Action.DROP, 10, 1.0, true)
		== State.Result.INVALID_REQUEST, "Invalid actor is rejected")
	_expect(state.apply_request(1, 0, State.Action.DROP, 10, 1.0, true)
		== State.Result.INVALID_REQUEST, "Non-positive request ID is rejected")
	_expect(state.apply_request(1, 2, 999, 10, 1.0, true)
		== State.Result.INVALID_ACTION, "Unknown action is rejected")
	_expect(state.apply_request(1, 3, State.Action.DROP, 10, -1.0, true)
		== State.Result.INVALID_GEOMETRY, "Negative distance is rejected")
	_expect(state.holder_of(10) == 1, "Malformed requests cannot change ownership")


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
