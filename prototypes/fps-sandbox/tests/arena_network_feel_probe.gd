extends SceneTree

var _session: ArenaNetworkSession
var _role := ""
var _port := 17310
var _rtt := 0
var _jitter := 0
var _loss := 0.0
var _barrier := ""
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_read_args()
	create_timer(23.0).timeout.connect(_on_timeout)
	var scene := preload("res://network/multiplayer_lab.tscn").instantiate()
	root.add_child(scene)
	_session = scene.get_node("Session") as ArenaNetworkSession
	_session.conditions.configure(_rtt, _jitter, _loss)
	if _role == "server":
		await _server()
	else:
		await _client()
	_session.disconnect_session()
	print("%s network feel: %d failure(s)" % [_role, _failures])
	quit(0 if _failures == 0 else 1)


func _on_timeout() -> void:
	for actor: ArenaNetworkAvatar in _session.players.values():
		var contact := actor.body.get_last_slide_collision()
		var surface := contact.get_collider() if contact != null else null
		print("FEEL timeout actor %s position=%s target=%s velocity=%s collision=%s" % [
			actor.slot, actor.body.global_position, actor._target_position, actor.body.velocity, surface])
	push_error("Network feel scenario timed out: %s (%s)" % [_role, _session.message])
	quit(1)

func _read_args() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.split("=", true, 1)
		if pair.size() != 2:
			continue
		match pair[0]:
			"--probe": _role = pair[1]
			"--test-port": _port = int(pair[1])
			"--probe-rtt": _rtt = int(pair[1])
			"--probe-jitter": _jitter = int(pair[1])
			"--probe-loss": _loss = float(pair[1])
			"--probe-sync": _barrier = pair[1]


func _server() -> void:
	_expect(_session.host("Feel", _port, true) == OK, "ENet server listens")
	await _wait_size(2)
	for actor: ArenaNetworkAvatar in _session.players.values():
		var side := -1.0 if actor.slot == 0 else 1.0
		actor.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, side * PI * 0.5),
			Vector3(side * 15.0, 0.05, 0.0)))
	while not _both_on_roof_at_rail():
		await process_frame
	_expect(_both_on_roof_at_rail(), "Server sees both players climb ramps and stop at solid rails")
	for actor: ArenaNetworkAvatar in _session.players.values():
		_expect(is_equal_approx(actor.body.walk_speed, 4.5) and actor.weapon.shots == 0,
			"Server parameters and combat state are distinct from prediction")
	_write_marker("-roof")
	await _wait_size(0)
	await process_frame
	_expect(_session.get_node("ArenaLab").get_children().filter(
		func(node: Node): return node is ArenaNetworkAvatar).is_empty(),
		"Server clears all actors after the reconnect scenario")


func _both_on_roof_at_rail() -> bool:
	if _session.players.size() != 2:
		return false
	for actor: ArenaNetworkAvatar in _session.players.values():
		var point := actor.body.global_position
		if point.y < 3.08 or absf(point.z) < 3.10 or absf(point.z) > 3.55:
			return false
	return true


func _client() -> void:
	_expect(_session.join(_role, "127.0.0.1", _port) == OK, "Client starts ENet")
	await _wait_size(2)
	var local := _session.players[_session.local_id]
	var rival := _rival()
	var original_id := int(str(rival.name))
	var tracked: WeakRef = weakref(rival)
	var side := -1.0 if local.slot == 0 else 1.0
	var spawn := Vector3(side * 15.0, 0.05, 0.0)
	if not await _wait_actor(local, func(): return local.body.global_position.distance_to(spawn) <= 0.19, "ramp spawn"):
		return
	if not is_instance_valid(rival):
		_expect(false, "Remote actor departed before the ramp start")
		return
	var point := rival.global_position
	if not await _climb(local) or not await _change_direction_and_stop(local):
		return
	if not await _wait_actor(local, func(): return FileAccess.file_exists(_barrier + "-roof"), "roof marker"):
		return
	if not is_instance_valid(rival):
		_expect(false, "Remote actor departed before the roof interpolation check")
		return
	_expect(rival.global_position.distance_to(point) > 3.0
		and rival._pose_buffer != null and rival._pose_buffer._samples.size() <= ArenaSnapshotBuffer.LIMIT,
		"Remote poses move through a bounded interpolation buffer")
	if not await _compare_authority(local):
		return
	if _role == "bravo":
		# Alpha still reads this actor; leaving earlier freed it under alpha.
		if await _wait_actor(local, func(): return FileAccess.file_exists(_barrier + "-alpha-observed"), "observation marker"):
			await _rejoin(local)
	else:
		_write_marker("-alpha-observed")
		await _observe_reconnect(original_id, tracked)


func _climb(local: ArenaNetworkAvatar) -> bool:
	var start := local.body.global_position
	var first_sequence := _session._send_sequence + 1
	var input_ms := Time.get_ticks_msec()
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	if not await _wait_actor(local, func(): return local.body.global_position.distance_to(start) >= 0.016, "initial movement"):
		return false
	var visible := Time.get_ticks_msec() - input_ms
	_expect(local.prediction != null and visible < 115,
		"Client begins predicted movement after %d ms" % visible)
	if _rtt >= 60:
		_expect(local.acknowledged < first_sequence, "Predicted movement precedes the authoritative acknowledgment")
	var reached_roof := func() -> bool:
		return local._target_position.y >= 3.08 and absf(local._target_position.x) <= 4.45
	if not await _wait_actor(local, reached_roof, "ramp exit"):
		return false
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	if not await _settle_actor(local, 0.30, "ramp exit"):
		return false
	_expect(local.body.global_position.y > 3.08, "Client follows the ramp onto the walkable roof")
	return true


func _change_direction_and_stop(local: ArenaNetworkAvatar) -> bool:
	var original_side := -1.0 if local.slot == 0 else 1.0
	Input.action_press(&"move_left")
	if not await _wait_actor(local, func(): return local._velocity.z * original_side >= 1.5, "strafe"):
		return false
	var initial_velocity := local._velocity.z
	Input.action_release(&"move_left")
	Input.action_press(&"move_right")
	if not await _wait_actor(local, func(): return local._velocity.z * original_side <= -1.5, "strafe reversal"):
		return false
	_expect(initial_velocity * local._velocity.z < 0.0, "Server acknowledges the new velocity after a rapid direction reversal")
	if not await _wait_actor(local, func(): return absf(local._target_position.z) >= 3.1, "roof rail"):
		return false
	if not await _settle_actor(local, 0.36, "rail contact"):
		return false
	var collision := local.body.global_position
	if not await _settle_actor(local, 0.16, "rail stop"):
		return false
	_expect(absf(collision.z) < 3.55 and local.body.global_position.distance_to(collision) < 0.12,
		"Continuing to move against the rail does not cross it")
	Input.action_release(&"move_right")
	return true


func _compare_authority(local: ArenaNetworkAvatar) -> bool:
	_expect(_session.get_node("ArenaLab").get_node_or_null("FpsSettingsPanel") == null,
		"Client has no F1 control of server rules")
	var prediction := local.prediction
	var count := prediction.corrections
	var reference := local.body.global_position
	local.body.global_position += Vector3.UP * 0.65
	if not await _wait_actor(local, func(): return prediction.corrections > count, "position reconciliation"):
		return false
	if not await _settle_actor(local, 0.22, "reconciliation settle"):
		return false
	_expect(local.body.global_position.distance_to(reference) < 0.20
		and prediction._history.size() <= ArenaMovementPrediction.HISTORY_SIZE
		and prediction.last_replay <= ArenaMovementPrediction.REPLAY_LIMIT,
		"Authoritative state corrects a displaced client with bounded replay")
	if _loss > 0.0:
		_expect(_session.conditions.dropped > 0, "Loss injection drops actual movement or snapshot packets")
	print("FEEL rtt=%d jitter=%d loss=%.0f echo=%d interval=%.1f corrections=%d max=%.3f replay=%d" % [
		_rtt, _jitter, _loss, _session.latency_ms, _session.snapshot_interval_ms,
		prediction.corrections, prediction.max_correction, prediction.last_replay])
	return true


func _wait_actor(actor: ArenaNetworkAvatar, condition: Callable, milestone: String) -> bool:
	while is_instance_valid(actor) and actor.is_inside_tree():
		if condition.call():
			return true
		await process_frame
	_abort_actor_check(milestone)
	return false


func _settle_actor(actor: ArenaNetworkAvatar, duration: float, milestone: String) -> bool:
	await create_timer(duration).timeout
	if is_instance_valid(actor) and actor.is_inside_tree():
		return true
	_abort_actor_check(milestone)
	return false


func _abort_actor_check(milestone: String) -> void:
	for action: StringName in [&"move_forward", &"move_left", &"move_right", &"sprint"]:
		Input.action_release(action)
	_expect(false, "Actor departed before " + milestone)


func _rejoin(original: ArenaNetworkAvatar) -> void:
	var old_ref: WeakRef = weakref(original)
	_session.disconnect_session()
	_expect(_session.players.is_empty() and _session._send_sequence == 0 and old_ref.get_ref() == null,
		"Leaving clears the client and its prediction history")
	while not FileAccess.file_exists(_barrier + "-removed"):
		await process_frame
	_expect(_session.join(_role, "127.0.0.1", _port) == OK, "Client reconnects")
	await _wait_size(2)
	var joined := _session.players[_session.local_id]
	_expect(joined.prediction != null and joined.duel.life == 1, "Reconnection creates a clean local actor")
	await create_timer(0.50).timeout


func _observe_reconnect(id: int, tracked: WeakRef) -> void:
	await _wait_size(1)
	await process_frame
	_expect(not _session.players.has(id) and tracked.get_ref() == null,
		"Departed actor and its visual callbacks are retired")
	_write_marker("-removed")
	await _wait_size(2)
	_expect(int(str(_rival().name)) != id and _rival().controls == null,
		"Returning peer gets a new remote actor without duplicate controls")
	await _wait_size(1)


func _rival() -> ArenaNetworkAvatar:
	for id in _session.players:
		if id != _session.local_id:
			return _session.players[id]
	return null


func _wait_size(size: int) -> void:
	while _session.players.size() != size:
		await process_frame


func _write_marker(suffix: String) -> void:
	var file := FileAccess.open(_barrier + suffix, FileAccess.WRITE)
	_expect(file != null, "Probe synchronization marker written")
	if file != null:
		file.store_line("ok")


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
