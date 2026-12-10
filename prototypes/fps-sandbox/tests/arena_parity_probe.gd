extends SceneTree

## Solo/network movement parity: a jump, a vault and the prone toggle must be
## predicted by the client, confirmed by the server and seen by the rival.

const OPEN_LANE := Vector3(0.0, 0.05, 12.5)
const VAULT_RUN_UP := Vector3(4.0, 0.05, -9.35)
const VAULT_LANDING_Z := -7.87
const FACING_POSITIVE_Z := PI

var _session: ArenaNetworkSession
var _role := ""
var _port := 17320
var _rtt := 0
var _jitter := 0
var _loss := 0.0
var _barrier := ""
var _failures := 0
var _rival_states: Dictionary[int, bool] = {}
var _rival_lean_seen := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_read_args()
	create_timer(25.0).timeout.connect(func():
		push_error("Parity scenario timed out: %s (%s)" % [_role, _session.message])
		quit(1))
	var scene := preload("res://network/multiplayer_lab.tscn").instantiate()
	root.add_child(scene)
	_session = scene.get_node("Session") as ArenaNetworkSession
	_session.conditions.configure(_rtt, _jitter, _loss)
	if _role == "server":
		await _server()
	else:
		await _client()
	_session.disconnect_session()
	print("%s parity: %d failure(s)" % [_role, _failures])
	quit(0 if _failures == 0 else 1)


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
	_expect(_session.host("Parity", _port, true) == OK, "ENet server listens")
	await _wait_size(2)
	for actor: ArenaNetworkAvatar in _session.players.values():
		var start := VAULT_RUN_UP if actor.slot == 0 else OPEN_LANE
		actor.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, FACING_POSITIVE_Z), start))
	await _wait_size(0)
	await process_frame


func _client() -> void:
	_expect(_session.join(_role, "127.0.0.1", _port) == OK, "Client starts ENet")
	await _wait_size(2)
	var local := _session.players[_session.local_id]
	var start := VAULT_RUN_UP if local.slot == 0 else OPEN_LANE
	while local.body.global_position.distance_to(start) > 0.05 or local._target_position.distance_to(start) > 0.05:
		await process_frame
	# The client owns its look direction; face the course like the server spawn.
	local.body.global_rotation.y = FACING_POSITIVE_Z
	await create_timer(0.3).timeout
	var corrections := local.prediction.corrections
	# The server placed both players on their course; measure from here.
	local.prediction.max_correction = 0.0
	if local.slot == 0:
		await _vault(local)
	else:
		await _jump(local)
	# The prone round trip needs the clearance the course gave it: the roll travels
	# several metres, so it runs last.
	await _prone_round_trip(local)
	await _lean(local)
	await _roll(local)
	_expect(local.prediction.corrections - corrections <= 10 and local.prediction.max_correction < 0.5,
		"Prediction agrees with the server through jump, vault, prone and roll (%d corrections, max %.2f m)" % [
			local.prediction.corrections - corrections, local.prediction.max_correction])
	_write_marker("-%s-done" % _role)
	var rival_role := "bravo" if _role == "alpha" else "alpha"
	while not FileAccess.file_exists(_barrier + "-%s-done" % rival_role):
		_track_rival()
		await process_frame
	var rival_moves := [FpsController.State.PRONE]
	rival_moves.append(FpsController.State.AIRBORNE if local.slot == 0 else FpsController.State.VAULTING)
	for state in rival_moves:
		_expect(_rival_states.has(state), "Rival replica shows the other player's %s" %
			FpsController.State.keys()[state])
	_expect(_rival_lean_seen, "Rival replica receives signed physical lean")
	# Leave one after the other, as two players would.
	if _role == "bravo":
		await _wait_size(1)


func _jump(local: ArenaNetworkAvatar) -> void:
	var ground := local.body.global_position.y
	Input.action_press(&"jump")
	await _physics_frames(2)
	Input.action_release(&"jump")
	var predicted_peak := ground
	var confirmed_peak := ground
	for frame in 50:
		await physics_frame
		_track_rival()
		predicted_peak = maxf(predicted_peak, local.body.global_position.y)
		confirmed_peak = maxf(confirmed_peak, local._target_position.y)
	_expect(predicted_peak - ground > 0.5, "Client predicts its jump (%.2f m)" % (predicted_peak - ground))
	_expect(confirmed_peak - ground > 0.5, "Server applies the networked jump (%.2f m)" % (confirmed_peak - ground))
	await _settle(local)


func _vault(local: ArenaNetworkAvatar) -> void:
	Input.action_press(&"move_forward")
	await _physics_frames(7)
	Input.action_press(&"jump")
	await _physics_frames(3)
	Input.action_release(&"jump")
	Input.action_release(&"move_forward")
	var predicted := false
	var confirmed := false
	for frame in 60:
		await physics_frame
		_track_rival()
		predicted = predicted or local.body.get_movement_state() == FpsController.State.VAULTING
		confirmed = confirmed or local._state == FpsController.State.VAULTING
	_expect(predicted, "Client predicts the vault")
	_expect(confirmed, "Server confirms the vault")
	_expect(local._target_position.z > VAULT_LANDING_Z and local.body.global_position.z > VAULT_LANDING_Z,
		"Client and server both land past the obstacle (%.2f / %.2f)" % [
			local.body.global_position.z, local._target_position.z])
	await _settle(local)
	# Lying down needs room for the whole body: step away from the obstacle.
	Input.action_press(&"move_forward")
	await _physics_frames(15)
	Input.action_release(&"move_forward")
	await _settle(local)


## The roll is the newest replicated move: its frozen heading, its timer and its
## dive flags have to reach the server, or the client would keep travelling while
## the replay stood still.
func _roll(local: ArenaNetworkAvatar) -> void:
	await _press(&"dodge_roll")
	var predicted := false
	var confirmed := false
	for frame in 60:
		await physics_frame
		_track_rival()
		predicted = predicted or local.body.get_movement_state() == FpsController.State.DODGE_ROLL
		confirmed = confirmed or local._state == FpsController.State.DODGE_ROLL
	_expect(predicted, "Client predicts the dodge roll")
	_expect(confirmed, "Server confirms the dodge roll")
	_expect(local.body.global_position.distance_to(local._target_position) < 0.12,
		"A rolled body stays reconciled (%.3f m apart)" %
			local.body.global_position.distance_to(local._target_position))
	await _settle(local)


func _lean(local: ArenaNetworkAvatar) -> void:
	Input.action_press(&"lean_right")
	var predicted := false
	var confirmed := false
	for frame in 50:
		await physics_frame
		_track_rival()
		predicted = predicted or local.body.lean.amount > 0.6
		confirmed = confirmed or local._target_lean > 0.6
	Input.action_release(&"lean_right")
	_expect(predicted and confirmed, "Client predicts lean and server confirms it")
	for frame in 35:
		await physics_frame
		_track_rival()
	_expect(absf(local.body.lean.amount) < 0.05 and absf(local._target_lean) < 0.05, "Releasing lean returns both simulations to neutral")


func _prone_round_trip(local: ArenaNetworkAvatar) -> void:
	await _press(&"toggle_prone")
	var down := await _wait_state(local, FpsController.State.PRONE, 90)
	_expect(down and local.body.get_movement_state() == FpsController.State.PRONE,
		"Client and server agree the player is prone")
	Input.action_press(&"move_forward")
	await _physics_frames(40)
	Input.action_release(&"move_forward")
	# Compare once the server has acknowledged every crawling command.
	var last_sent := _session._send_sequence
	for frame in 90:
		await physics_frame
		if local.acknowledged >= last_sent + 5:
			break
	_expect(local.body.global_position.distance_to(local._target_position) < 0.12,
		"Crawling stays reconciled (%.3f m apart)" % local.body.global_position.distance_to(local._target_position))
	await _press(&"toggle_prone")
	var up := await _wait_state(local, FpsController.State.IDLE, 120)
	_expect(up and local.body.get_posture() == FpsController.Posture.UPRIGHT,
		"Client and server agree the player stood up")


func _wait_state(local: ArenaNetworkAvatar, state: FpsController.State, frames: int) -> bool:
	for frame in frames:
		await physics_frame
		_track_rival()
		if local._state == state:
			return true
	return false


func _settle(local: ArenaNetworkAvatar) -> void:
	for frame in 120:
		await physics_frame
		_track_rival()
		if local.body.is_on_floor() and local._state == FpsController.State.IDLE:
			return


func _press(action: StringName) -> void:
	Input.action_press(action)
	await _physics_frames(2)
	Input.action_release(action)


func _track_rival() -> void:
	for id in _session.players:
		if id == _session.local_id:
			continue
		var buffer := _session.players[id]._pose_buffer
		if buffer != null and buffer.after != null and not buffer.after.is_empty():
			_rival_states[int(buffer.after[4])] = true
			_rival_lean_seen = _rival_lean_seen or float(buffer.after[12]) > 0.6


func _physics_frames(count: int) -> void:
	for frame in count:
		await physics_frame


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
