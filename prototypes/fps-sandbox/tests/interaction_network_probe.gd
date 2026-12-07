extends SceneTree

const Network = preload("res://systems/interaction/interaction_network.gd")
const State = preload("res://systems/interaction/interaction_state.gd")
const Target = preload("res://systems/interaction/interaction_target.gd")
const PORT: int = 17082
const TARGET_POSITION := Vector3(0, 0.18, 0)

class Endpoint:
	var branch: Node3D
	var api: SceneMultiplayer
	var peer: ENetMultiplayerPeer
	var network: InteractionNetwork
	var replies: Dictionary[int, int] = {}

var _server: Endpoint
var _alpha: Endpoint
var _bravo: Endpoint
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_server = _endpoint("Server")
	_server.peer.set_bind_ip("127.0.0.1")
	if not _expect(_server.peer.create_server(PORT, 2) == OK, "Loopback ENet server listens"):
		_finish()
		return
	_server.api.multiplayer_peer = _server.peer
	_build_world()
	_alpha = _endpoint("Alpha")
	if not await _join(_alpha, Vector3(-0.8, 0, 1.3)):
		_finish()
		return
	if not await _pickup_and_late_join():
		_finish()
		return
	if not await _drop_and_compete():
		_finish()
		return
	await _check_disconnect()
	_finish()


func _endpoint(label: String) -> Endpoint:
	var endpoint := Endpoint.new()
	endpoint.branch = Node3D.new()
	endpoint.branch.name = label
	root.add_child(endpoint.branch)
	endpoint.api = SceneMultiplayer.new()
	set_multiplayer(endpoint.api, endpoint.branch.get_path())
	endpoint.peer = ENetMultiplayerPeer.new()
	endpoint.network = Network.new()
	endpoint.network.name = "InteractionNetwork"
	endpoint.branch.add_child(endpoint.network)
	endpoint.network.request_finished.connect(func(id: int, result: int): endpoint.replies[id] = result)
	return endpoint


func _join(endpoint: Endpoint, position: Vector3) -> bool:
	if not _expect(endpoint.peer.create_client("127.0.0.1", PORT) == OK, "Client starts ENet"):
		return false
	endpoint.api.multiplayer_peer = endpoint.peer
	if not await _until(func(): return endpoint.peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED):
		return _expect(false, "Client connects before timeout")
	var id := endpoint.api.get_unique_id()
	if not await _until(func(): return _server.api.get_peers().has(id)):
		return _expect(false, "Server observes client before timeout")
	var body := CharacterBody3D.new()
	body.name = "Actor%d" % id
	_server.branch.add_child(body)
	body.position = position
	var eye := Node3D.new()
	body.add_child(eye)
	eye.position = Vector3.UP * 1.3
	eye.look_at(TARGET_POSITION)
	if not _expect(_server.network.register_actor(id, body, eye), "Authority registers its own actor and eye"):
		return false
	endpoint.network.refresh()
	return _expect(await _until(func(): return endpoint.network.replica_revision >= 0), "Initial snapshot arrives")


func _build_world() -> void:
	var floor_body := StaticBody3D.new()
	_server.branch.add_child(floor_body)
	floor_body.position.y = -0.1
	_add_shape(floor_body, Vector3(16, 0.2, 16))
	var item := Target.new()
	item.target_id = 1
	item.position = TARGET_POSITION
	_add_shape(item, Vector3(0.36, 0.36, 0.36))
	_server.branch.add_child(item)
	_expect(_server.network.register_target(item), "Authority registers target")
	var wall := StaticBody3D.new()
	_server.branch.add_child(wall)
	wall.position = Vector3(3, 1, 0.5)
	_add_shape(wall, Vector3(1.3, 2, 0.2))
	var hidden := Target.new()
	hidden.target_id = 2
	hidden.position = Vector3(3, 0.18, 0)
	_add_shape(hidden, Vector3(0.36, 0.36, 0.36))
	_server.branch.add_child(hidden)
	_expect(_server.network.register_target(hidden), "Authority registers occluded target")


func _add_shape(body: CollisionObject3D, size: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.add_child(collision)


func _aim(endpoint: Endpoint, position: Vector3, target: Vector3) -> void:
	var body := _server.branch.get_node("Actor%d" % endpoint.api.get_unique_id()) as CharacterBody3D
	body.global_position = position
	(body.get_child(0) as Node3D).look_at(target)
	await physics_frame
	await physics_frame


func _pickup_and_late_join() -> bool:
	await _aim(_alpha, Vector3(3, 0, 1.4), Vector3(3, 0.18, 0))
	if not await _action(_alpha, 1, State.Action.PICK_UP, 2, State.Result.BLOCKED):
		return false
	await _aim(_alpha, Vector3(0, 0, 5), TARGET_POSITION)
	if not await _action(_alpha, 2, State.Action.PICK_UP, 1, State.Result.BLOCKED):
		return false
	await _aim(_alpha, Vector3(-0.8, 0, 1.3), TARGET_POSITION)
	if not await _action(_alpha, 3, State.Action.PICK_UP, 1, State.Result.ACCEPTED):
		return false
	var id := _alpha.api.get_unique_id()
	if not _expect(await _until(func(): return _alpha.network.holder_of(1) == id), "Pickup replicates to the client"):
		return false
	if not await _action(_alpha, 3, State.Action.DROP, 1, State.Result.REPEATED_REQUEST):
		return false
	_bravo = _endpoint("Bravo")
	if not await _join(_bravo, Vector3(0.8, 0, 1.3)):
		return false
	_expect(_bravo.network.holder_of(1) == id, "Late client sees existing ownership")
	return await _action(_bravo, 1, State.Action.DROP, 1, State.Result.NOT_HELD)


func _drop_and_compete() -> bool:
	await _aim(_alpha, Vector3(-0.8, 0, 1.3), Vector3.ZERO)
	if not await _action(_alpha, 4, State.Action.DROP, 1, State.Result.ACCEPTED):
		return false
	if not _expect(await _until(func(): return _bravo.network.holder_of(1) == State.WORLD_OWNER),
		"Drop replicates to other client"):
		return false
	var center := _server.network.position_of(1)
	_expect(_bravo.network.position_of(1).is_equal_approx(center), "Drop position matches authority")
	await _aim(_alpha, Vector3(-0.8, 0, 1.3), center)
	await _aim(_bravo, Vector3(0.8, 0, 1.3), center)
	_alpha.network.submit(5, State.Action.PICK_UP, 1)
	_bravo.network.submit(2, State.Action.PICK_UP, 1)
	if not _expect(await _until(func(): return _alpha.replies.has(5) and _bravo.replies.has(2)),
		"Both competing requests receive results"):
		return false
	var alpha_result: int = _alpha.replies[5]
	var bravo_result: int = _bravo.replies[2]
	if not _expect((alpha_result == State.Result.ACCEPTED and bravo_result == State.Result.UNAVAILABLE)
		or (bravo_result == State.Result.ACCEPTED and alpha_result == State.Result.UNAVAILABLE),
		"Exactly one competing client wins the object"):
		return false
	var owner := _server.network.holder_of(1)
	return _expect(await _until(func(): return _alpha.network.holder_of(1) == owner
		and _bravo.network.holder_of(1) == owner), "All peers agree on one owner")


func _check_disconnect() -> void:
	var owner := _server.network.holder_of(1)
	var winner := _alpha if owner == _alpha.api.get_unique_id() else _bravo
	var survivor := _bravo if winner == _alpha else _alpha
	winner.peer.disconnect_peer(1)
	_expect(await _until(func(): return not _server.api.get_peers().has(owner)), "Authority observes departure")
	_expect(await _until(func(): return _server.network.holder_of(1) == State.WORLD_OWNER
		and survivor.network.holder_of(1) == State.WORLD_OWNER), "Departing actor's item returns once to a safe world position")


func _action(endpoint: Endpoint, id: int, action: int, target: int, expected: int) -> bool:
	endpoint.replies.erase(id)
	endpoint.network.submit(id, action, target)
	return _expect(await _until(func(): return endpoint.replies.has(id)) and endpoint.replies.get(id) == expected,
		"Request %d / target %d returns %s" % [id, target, State.Result.keys()[expected]])


func _until(predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 4000
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return bool(predicate.call())


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
	return condition


func _finish() -> void:
	for endpoint: Endpoint in [_alpha, _bravo, _server]:
		if endpoint != null:
			endpoint.peer.close()
			endpoint.api.multiplayer_peer = null
	print("Interaction network: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)
