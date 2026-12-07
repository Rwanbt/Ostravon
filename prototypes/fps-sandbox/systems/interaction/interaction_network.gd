class_name InteractionNetwork
extends Node

signal request_finished(request_id: int, result: int)

const State = preload("res://systems/interaction/interaction_state.gd")
const Geometry = preload("res://systems/interaction/interaction_geometry.gd")
const Target = preload("res://systems/interaction/interaction_target.gd")
const SERVER_ID: int = 1

var replica_revision: int = -1
var _replica: Dictionary = {}
var _state := State.new()
var _targets: Dictionary[int, Target] = {}
var _actors: Dictionary[int, CharacterBody3D] = {}
var _eyes: Dictionary[int, Node3D] = {}
var _pending: Dictionary[int, Array] = {}
var _last_received: Dictionary[int, int] = {}
var _recovering: Array[int] = []
var _revision: int = 0


func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func register_target(target: Target) -> bool:
	if not multiplayer.is_server() or not _state.register_target(target.target_id):
		return false
	_targets[target.target_id] = target
	return true


# Body and eye must be supplied by the authoritative movement simulation.
func register_actor(peer_id: int, body: CharacterBody3D, eye: Node3D) -> bool:
	if not multiplayer.is_server() or not multiplayer.get_peers().has(peer_id):
		return false
	if _actors.has(peer_id) or _recovering.has(peer_id) or not body.is_ancestor_of(eye):
		return false
	_actors[peer_id] = body
	_eyes[peer_id] = eye
	return true


func holder_of(target_id: int) -> int:
	if multiplayer.is_server():
		return _state.holder_of(target_id)
	var entry: Array = _replica.get(target_id, [State.UNKNOWN_OWNER, Vector3.ZERO])
	return int(entry[0])


func position_of(target_id: int) -> Vector3:
	if multiplayer.is_server():
		var target := _targets.get(target_id) as Target
		return target.global_position if target != null else Vector3.ZERO
	var entry: Array = _replica.get(target_id, [State.UNKNOWN_OWNER, Vector3.ZERO])
	return entry[1]


func submit(request_id: int, action: int, target_id: int) -> void:
	if not multiplayer.is_server():
		_request.rpc_id(SERVER_ID, request_id, action, target_id)


func refresh() -> void:
	if not multiplayer.is_server():
		_request_snapshot.rpc_id(SERVER_ID)


@rpc("any_peer", "call_remote", "reliable")
func _request(request_id: int, action: int, target_id: int) -> void:
	if not multiplayer.is_server():
		return
	var actor_id := multiplayer.get_remote_sender_id()
	if not _actors.has(actor_id) or request_id <= 0:
		_reply.rpc_id(actor_id, request_id, State.Result.INVALID_REQUEST)
		return
	if request_id <= _last_received.get(actor_id, 0):
		_reply.rpc_id(actor_id, request_id, State.Result.REPEATED_REQUEST)
		return
	# Bound ingress to one queued action per peer; busy requests are consumed.
	_last_received[actor_id] = request_id
	if _pending.has(actor_id):
		_reply.rpc_id(actor_id, request_id, State.Result.INVALID_REQUEST)
		return
	_pending[actor_id] = [request_id, action, target_id]


@rpc("any_peer", "call_remote", "reliable")
func _request_snapshot() -> void:
	if multiplayer.is_server():
		var actor_id := multiplayer.get_remote_sender_id()
		if _actors.has(actor_id):
			_receive_snapshot.rpc_id(actor_id, _revision, _snapshot())


func _physics_process(_delta: float) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	for actor_id: int in _pending.keys():
		var request: Array = _pending[actor_id]
		_pending.erase(actor_id)
		var result := _apply(actor_id, int(request[0]), int(request[1]), int(request[2]))
		if multiplayer.get_peers().has(actor_id):
			_reply.rpc_id(actor_id, request[0], result)
	for actor_id: int in _recovering.duplicate():
		_recover(actor_id)


func _apply(actor_id: int, request_id: int, action: int, target_id: int) -> int:
	var body := _actors.get(actor_id) as CharacterBody3D
	var eye := _eyes.get(actor_id) as Node3D
	if not is_instance_valid(body) or not is_instance_valid(eye):
		return State.Result.INVALID_REQUEST
	var target := _targets.get(target_id) as Target
	if target == null:
		return State.Result.UNKNOWN_TARGET
	if action == State.Action.PICK_UP:
		return _pick_up(actor_id, request_id, target, body, eye)
	if action == State.Action.DROP:
		return _drop(actor_id, request_id, target, body, eye)
	return State.Result.INVALID_ACTION


func _pick_up(actor_id: int, request_id: int, target: Target,
		body: CharacterBody3D, eye: Node3D) -> int:
	if _state.holder_of(target.target_id) != State.WORLD_OWNER:
		return State.Result.UNAVAILABLE
	for item_id: int in _targets:
		if _state.holder_of(item_id) == actor_id:
			return State.Result.UNAVAILABLE
	var origin := eye.global_position
	var hit := Geometry.find_target_hit(body.get_world_3d().direct_space_state,
		origin, -eye.global_basis.z, [body.get_rid()])
	if hit.get("collider") != target:
		return State.Result.BLOCKED
	var point: Vector3 = hit["position"]
	var result := _state.apply_request(actor_id, request_id, State.Action.PICK_UP,
		target.target_id, origin.distance_to(point), true)
	if result == State.Result.ACCEPTED:
		target.set_carried(true)
		_publish()
	return result


func _drop(actor_id: int, request_id: int, target: Target,
		body: CharacterBody3D, eye: Node3D) -> int:
	if _state.holder_of(target.target_id) != actor_id:
		return State.Result.NOT_HELD
	var origin := eye.global_position
	var placement := Geometry.find_placement(body.get_world_3d().direct_space_state,
		origin, -eye.global_basis.z, target, body.get_rid())
	if placement.is_empty():
		return State.Result.BLOCKED
	var center: Vector3 = placement["position"]
	var result := _state.apply_request(actor_id, request_id, State.Action.DROP,
		target.target_id, origin.distance_to(center), true)
	if result == State.Result.ACCEPTED:
		_place(target, center)
		_publish()
	return result


func _on_peer_disconnected(actor_id: int) -> void:
	if not multiplayer.is_server() or not _actors.has(actor_id):
		return
	_actors.erase(actor_id)
	_eyes.erase(actor_id)
	_pending.erase(actor_id)
	_last_received.erase(actor_id)
	_recovering.append(actor_id)


func _recover(actor_id: int) -> void:
	# Lab policy: return to the last world location; retain ownership until safe.
	for target: Target in _targets.values():
		if _state.holder_of(target.target_id) != actor_id:
			continue
		var center := target.global_position + Vector3.UP * Geometry.PLACEMENT_CLEARANCE
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = target.collision.shape
		query.transform = Transform3D(Basis.IDENTITY, center)
		query.collision_mask = Geometry.WORLD_LAYER
		query.margin = 0.005
		if not target.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return
		if _state.recover_target(actor_id, target.target_id):
			_place(target, center)
			_publish()
	if _state.forget_actor(actor_id):
		_recovering.erase(actor_id)


func _place(target: Target, center: Vector3) -> void:
	target.global_transform = Transform3D(Basis.IDENTITY, center)
	target.set_carried(false)


func _snapshot() -> Dictionary:
	var snapshot := {}
	for target_id: int in _targets:
		snapshot[target_id] = [_state.holder_of(target_id), _targets[target_id].global_position]
	return snapshot


func _publish() -> void:
	_revision += 1
	var snapshot := _snapshot()
	for peer_id: int in _actors:
		if multiplayer.get_peers().has(peer_id):
			_receive_snapshot.rpc_id(peer_id, _revision, snapshot)


@rpc("authority", "call_remote", "reliable")
func _receive_snapshot(revision: int, snapshot: Dictionary) -> void:
	if revision >= replica_revision:
		replica_revision = revision
		_replica = snapshot


@rpc("authority", "call_remote", "reliable")
func _reply(request_id: int, result: int) -> void:
	request_finished.emit(request_id, result)
