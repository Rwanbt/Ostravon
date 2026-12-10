extends SceneTree

## Server-side command intake: time budget, duplicates, reordering, large gaps
## and neutralisation (death, suspension, timeout), driven tick by tick.

const PEER := 42
const PORT := 17690
const TICK := 1.0 / 60.0

var _failures: int = 0
var _checks: int = 0
var _session: ArenaNetworkSession
var _actor: ArenaNetworkAvatar
var _command: ArenaNetworkSession.Command
var _sequence := 0
var _presses := Vector4i.ZERO
var _clock_ms := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func():
		push_error("Network command test timed out.")
		quit(1))
	_session = ArenaNetworkSession.new()
	root.add_child(_session)
	_session.host("server", PORT, true)
	_session._spawn_peer(PEER, "probe", 0)
	_session._commands[PEER] = ArenaNetworkSession.Command.new()
	_session.set_physics_process(false)
	_actor = _session.players[PEER]
	_command = _session._commands[PEER]
	await physics_frame
	_settle()
	_check_flood_is_capped_by_time()
	_check_catch_up_after_gap()
	_check_duplicates_and_reordering()
	_check_large_gap_is_bounded()
	_check_suspended_input_is_neutral()
	_check_timeout_does_not_replay_presses()
	_check_dodge_press_edge()
	_check_lean_authority()
	_check_death_drops_input()
	_session.disconnect_session()
	print("Network commands: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _send(direction := Vector2.ZERO, jump := false, captured := true, sequence := -1, lean_side := 0, shoulder_side := 1) -> void:
	if sequence < 0:
		_sequence += 1
		sequence = _sequence
	if jump:
		_presses.y += 1
	_session._accept_command(PEER, sequence, direction, Vector2.ZERO, false, false, _presses,
		_actor.duel.life, false, captured, false, false, lean_side, shoulder_side)


func _tick() -> void:
	_clock_ms += roundi(TICK * 1000.0)
	_session._simulate_player(_actor, _command, _clock_ms, TICK)


func _settle() -> void:
	for step in 90:
		_send()
		_command.arrival_ms = _clock_ms
		_tick()


## A client streaming three commands per tick must not run three times faster
## than real time: speed comes from the server clock, not the client's rate.
func _check_flood_is_capped_by_time() -> void:
	var start := _command.simulated
	var ticks := 120
	for step in ticks:
		for burst in 3:
			_send(Vector2(0.0, -1.0))
		_command.arrival_ms = _clock_ms
		_tick()
	var consumed := _command.simulated - start
	_expect(consumed <= ticks + ArenaNetworkSession.CATCH_UP_TICKS,
		"A flooding client is simulated at most once per server tick plus the catch-up allowance (%d for %d ticks)"
		% [consumed, ticks])
	_command.pending.clear()
	_sequence = _command.received_sequence


func _check_catch_up_after_gap() -> void:
	for step in 10:
		_tick()
	var start := _command.simulated
	for missed in 10:
		_send()
	_command.arrival_ms = _clock_ms
	for step in 4:
		_tick()
	_expect(_command.simulated - start >= 10, "After a short delivery gap the server catches up the late commands")


func _check_duplicates_and_reordering() -> void:
	_drain()
	var before := _command.received_sequence
	_send(Vector2.ZERO, false, true, before)
	_send(Vector2.ZERO, false, true, before - 3)
	_expect(_command.pending.is_empty(), "Duplicate and older sequences are ignored")
	_send(Vector2.ZERO, false, true, before + 3)
	_send(Vector2.ZERO, false, true, before + 2)
	_expect(_command.received_sequence == before + 3 and _command.pending.size() == 3,
		"A reordered packet fills the hole once and is not applied twice")
	_sequence = before + 3
	_drain()


func _check_large_gap_is_bounded() -> void:
	var jumps := _presses.y
	_send(Vector2.ZERO, false, true, _sequence + 5000)
	_sequence += 5000
	_expect(_command.pending.size() <= ArenaNetworkSession.COMMAND_BACKLOG,
		"A huge sequence gap queues at most the backlog (%d)" % _command.pending.size())
	_expect(_presses.y == jumps, "Gap fillers never invent a press")
	_drain()


func _check_suspended_input_is_neutral() -> void:
	_actor.body.global_transform = (_session._arena.get_node("Spawns/West") as Marker3D).global_transform
	for step in 20:
		_send(Vector2(0.0, -1.0))
		_command.arrival_ms = _clock_ms
		_tick()
	var moving := Vector2(_actor.body.velocity.x, _actor.body.velocity.z).length()
	_expect(moving > 1.0, "Control: a captured forward command moves the avatar (%.2f m/s)" % moving)
	for step in 20:
		_send(Vector2(0.0, -1.0), false, false)
		_command.arrival_ms = _clock_ms
		_tick()
	var horizontal := Vector2(_actor.body.velocity.x, _actor.body.velocity.z)
	_expect(horizontal.length() < 0.3,
		"A command sent while suspended does not move the avatar (%.2f m/s)" % horizontal.length())
	_drain()


## The client kept ticking while its packets were lost: the first command after
## a gap longer than the timeout carries a press of unknown age, which must not
## be replayed; a press made after the recovery still works.
func _check_timeout_does_not_replay_presses() -> void:
	_drain()
	var lost := 40
	for step in lost:
		_tick()
	var resumed := _sequence + lost
	_send(Vector2.ZERO, true, true, resumed + 1)
	_send(Vector2.ZERO, false, true, resumed + 2)
	_sequence = resumed + 2
	_expect(not _ticks_jump(_command.pending.size() + 4), "A press of unknown age across a command timeout is not replayed")
	_send(Vector2.ZERO, true)
	_expect(_ticks_jump(6), "A fresh press after the recovery still jumps")
	_drain()


func _ticks_jump(count: int) -> bool:
	var jumped := false
	for step in count:
		_command.arrival_ms = _clock_ms
		_tick()
		jumped = jumped or _actor.body.velocity.y > 1.0
	return jumped


## The press counter carries a fourth edge for the dodge roll: a rise must reach
## the authoritative body, and the torso of the command must stay intact on the
## wire (a type mismatch would drop every command silently).
func _check_dodge_press_edge() -> void:
	_actor.body.global_transform = (_session._arena.get_node("Spawns/West") as Marker3D).global_transform
	_actor.body.velocity = Vector3.ZERO
	_drain()
	_expect(not _actor.body.is_dodge_rolling(), "The avatar is not rolling before the press")
	_presses.w += 1
	_send()
	_command.arrival_ms = _clock_ms
	_tick()
	_expect(_actor.body.is_dodge_rolling(),
		"A raised dodge press reaches the authoritative body as a roll")
	_expect(_command.received_presses.w == _presses.w,
		"The wire command keeps its fourth press counter")
	_drain()


func _check_lean_authority() -> void:
	_actor.body.set_spawn_transform((_session._arena.get_node("Spawns/West") as Marker3D).global_transform)
	_drain()
	var before := _command.received_sequence
	_send(Vector2.ZERO, false, true, before + 1, 50, 1)
	_expect(_command.received_sequence == before, "Server rejects lean outside signed intent bounds")
	_send(Vector2.ZERO, false, true, before + 1, 0, 0)
	_expect(_command.received_sequence == before, "Server rejects invalid shoulder")
	for step in 20:
		_send(Vector2.ZERO, false, true, -1, 1, -1)
		_command.arrival_ms = _clock_ms
		_tick()
	_expect(_actor.body.lean.amount > 0.9 and _actor.weapon.aim_shoulder == -1.0, "Authoritative body accepts bounded lean and shoulder")
	var head_offset := 0.0
	for child in _actor.duel.get_children():
		if child is GunplayHitbox and child.zone == &"head":
			head_offset = child.position.x
	_expect(absf(head_offset - _actor.body.lean.offset()) < 0.001, "Authoritative head hitbox follows physical lean")
	var snapshot := _actor.snapshot(PEER)
	_expect(absf(float(snapshot[12]) - _actor.body.lean.amount) < 0.001 and snapshot[13] == -1, "Snapshot replicates lean and shoulder")
	for step in 20:
		_send(Vector2.ZERO, false, false, -1, 1, -1)
		_command.arrival_ms = _clock_ms
		_tick()
	_expect(is_zero_approx(_actor.body.lean.amount), "Suspended network commands cannot sustain lean")


func _check_death_drops_input() -> void:
	_actor.duel.health = 0.0
	_send(Vector2(0.0, -1.0), true)
	_tick()
	_expect(_command.pending.is_empty() and _command.last_consumed == _command.received_presses,
		"Input received while dead is discarded with its presses")


func _drain() -> void:
	for step in 40:
		if _command.pending.is_empty():
			break
		_command.arrival_ms = _clock_ms
		_tick()
	for step in 30:
		_send()
		_command.arrival_ms = _clock_ms
		_tick()


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + label)
	else:
		print("PASS: ", label)
	return condition
