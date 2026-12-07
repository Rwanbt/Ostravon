extends SceneTree

const MENU := preload("res://network/multiplayer_lab.tscn")
const REMOTE_MOVEMENT_TIMEOUT_MS := 4000

var _session: ArenaNetworkSession
var _failures := 0
var _port := 7000
var _role := ""
var _host_mode := false
var _sync_file := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--probe="):
			_role = argument.trim_prefix("--probe=")
		if argument.begins_with("--test-port="):
			_port = int(argument.trim_prefix("--test-port="))
		if argument.begins_with("--probe-sync="):
			_sync_file = argument.trim_prefix("--probe-sync=")
		if argument == "--host-mode":
			_host_mode = true
	create_timer(24.0).timeout.connect(func():
		push_error("Probe timed out: %s (%s)" % [_role, _session.message])
		quit(1))
	var scene := MENU.instantiate()
	root.add_child(scene)
	_session = scene.get_node("Session") as ArenaNetworkSession
	if _role == "server":
		await _server()
	elif _role in ["alpha", "bravo"]:
		await _client()
	else:
		push_error("Use --probe=server, --probe=alpha or --probe=bravo")
		_failures += 1
	print("%s probe: %d failure(s)" % [_role, _failures])
	quit(0 if _failures == 0 else 1)


func _server() -> void:
	if not _expect(_session.host("Hôte", _port, not _host_mode) == OK, "ENet server listens"):
		return
	if _host_mode:
		await _check_listen_host()
		return
	await _wait_for_players(2)
	var actors := _session.players.values()
	var first: ArenaNetworkAvatar = actors[0]
	var second: ArenaNetworkAvatar = actors[1]
	_expect(first.slot != second.slot and first.body != null and second.body != null,
		"Server owns one controller per peer at separate spawns")
	var origin_a := first.body.global_position
	var origin_b := second.body.global_position
	var limit := Time.get_ticks_msec() + 3000
	while is_instance_valid(first) and is_instance_valid(second) and Time.get_ticks_msec() < limit:
		if first.body.global_position.distance_to(origin_a) > 1.0 \
				and second.body.global_position.distance_to(origin_b) > 1.0:
			break
		await process_frame
	var present := is_instance_valid(first) and is_instance_valid(second)
	_expect(present and first.acknowledged > 0 and second.acknowledged > 0,
		"Authoritative simulation consumes both command streams")
	_expect(present and first.body.global_position.distance_to(origin_a) > 1.0
		and second.body.global_position.distance_to(origin_b) > 1.0,
		"Both characters move independently on the server")
	_mark(_sync_file + "-server")
	await _wait_for_players(0)
	await process_frame
	_expect(_session.get_node("ArenaLab").get_children().filter(
		func(node: Node): return node is ArenaNetworkAvatar).is_empty(),
		"Server removes both characters on disconnect")
	_session.disconnect_session()


func _check_listen_host() -> void:
	await _wait_for_players(2)
	var local := _session.players.get(1) as ArenaNetworkAvatar
	var remote: ArenaNetworkAvatar
	for id in _session.players:
		if id != 1:
			remote = _session.players[id]
	_expect(local != null and local.body != null and local.controls != null and remote.visual != null,
		"Listen host reuses local controls and shows the remote character")
	var origin := local.body.global_position
	Input.action_press(&"move_right")
	await create_timer(0.55).timeout
	Input.action_release(&"move_right")
	_expect(local.body.global_position.distance_to(origin) > 1.0 and local.acknowledged > 0,
		"Listen host input runs through the authoritative command path")
	var rounds := local.weapon.ammo.loaded
	var trigger := InputEventAction.new()
	trigger.action = &"fire"
	trigger.pressed = true
	Input.parse_input_event(trigger)
	trigger = InputEventAction.new()
	trigger.action = &"fire"
	Input.parse_input_event(trigger)
	await create_timer(0.25).timeout
	_expect(local.confirmed_shot == 1 and local.weapon.ammo.loaded == rounds - 1,
		"Listen host fires through the same authoritative pistol")
	await _wait_for_players(1)
	_session.disconnect_session()


func _client() -> void:
	if not _expect(_session.join(_role, "127.0.0.1", _port) == OK, "Client starts ENet connection"):
		return
	await _wait_for_players(2)
	var local := _session.players[_session.local_id]
	var remote: ArenaNetworkAvatar
	for id in _session.players:
		if id != _session.local_id:
			remote = _session.players[id]
	var spawn_side := -1.0 if local.slot == 0 else 1.0
	_expect(is_equal_approx(local.body.position.x, 0.0)
		and is_equal_approx(local.global_position.x, spawn_side * 16.8),
		"Local controller starts at the assigned arena spawn")
	_expect(local.controls != null and remote != null and not remote.body.is_physics_processing() and remote.controls == null
		and remote.visual != null and remote.visual.is_visible_in_tree()
		and not local.body.is_physics_processing(), "One local controller and one visible remote mannequin")
	var local_start := local.body.global_position
	var remote_start := remote.global_position
	var remote_id := int(str(remote.name))
	var tracked: WeakRef = weakref(remote)
	if _role == "bravo":
		await create_timer(0.60).timeout
	Input.action_press(&"move_right")
	Input.action_press(&"sprint")
	var minimum_sequence := _session._send_sequence + 1
	var start_sprint := Time.get_ticks_msec()
	while not _sprint_is_current(local, minimum_sequence) and Time.get_ticks_msec() - start_sprint < 1400:
		await process_frame
	_expect(_sprint_is_current(local, minimum_sequence), "Sprint comes from a recent acknowledged snapshot")
	_key_c(true)
	var start_slide := Time.get_ticks_msec()
	while local._state != FpsController.State.SLIDING and Time.get_ticks_msec() - start_slide < 400:
		await process_frame
	_expect(local._state == FpsController.State.SLIDING, "C in sprint produces a replicated slide")
	_key_c(false)
	Input.action_release(&"sprint")
	Input.action_release(&"move_right")
	await create_timer(1.05).timeout
	_expect(local.acknowledged > 0 and _session.latency_ms >= 0
		and local.body.global_position.distance_to(local_start) > 1.2,
		"Local movement is driven by acknowledged snapshots")
	# The other client may start moving later (bravo joins second and waits
	# 0.6 s), so wait for its displacement instead of sampling it once.
	var remote_deadline := Time.get_ticks_msec() + REMOTE_MOVEMENT_TIMEOUT_MS
	while not _remote_moved(remote_id, remote_start) and Time.get_ticks_msec() < remote_deadline:
		await process_frame
	_expect(_remote_moved(remote_id, remote_start),
		"Remote mannequin interpolates the other player's movement")
	if _role == "bravo":
		_mark(_sync_file)
		await _wait_for_players(1)
		await process_frame
		_expect(_session.players.has(_session.local_id) and tracked.get_ref() == null,
			"Remote departure removes the actor while preserving the local character")
	elif not _host_mode:
		while not FileAccess.file_exists(_sync_file) or not FileAccess.file_exists(_sync_file + "-server"):
			await process_frame
	_session.disconnect_session()
	_expect(_session.players.is_empty() and _session.local_id == 0, "Client clears the session on disconnect")


func _remote_moved(remote_id: int, remote_start: Vector3) -> bool:
	var current_remote := _session.players.get(remote_id) as ArenaNetworkAvatar
	return current_remote != null and current_remote.global_position.distance_to(remote_start) > 1.2


func _mark(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_line("checked")
		file.close()


func _sprint_is_current(actor: ArenaNetworkAvatar, minimum_sequence: int) -> bool:
	return actor.acknowledged >= minimum_sequence and Time.get_ticks_msec() - _session._received_at < 100 \
		and actor._state == FpsController.State.SPRINTING and actor._velocity.length() >= 6.5


func _key_c(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_C
	event.physical_keycode = KEY_C
	event.pressed = pressed
	Input.parse_input_event(event)


func _wait_for_players(count: int) -> void:
	while _session.players.size() != count:
		await process_frame


func _expect(condition: bool, label: String) -> bool:
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
	return condition
