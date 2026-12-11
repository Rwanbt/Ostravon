extends SceneTree

## Optional CPU-only probe. Run with a fresh XDG_DATA_HOME, --headless,
## --fixed-fps 60 --script res://tests/arena_respawn_perf_probe.gd.
## Samples player spawn selection against a fixed snapshot of living enemies in the
## real arena, including navigation validation. No selected spawn is applied.
const ARENA := preload("res://labs/arena_lab/arena_training_lab.tscn")
const FIXTURE_SEED := 824
const SELECTION_SEED := 42027
const SAMPLES := 100
const MAX_READY_TICKS := 120


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		push_error("Respawn probe requires --headless and isolated user data.")
		quit(1)
		return
	for count: int in [1, 3]:
		var success := await _run_fixture(count)
		if not success:
			quit(1)
			return
	quit(0)


func _run_fixture(count: int) -> bool:
	seed(FIXTURE_SEED)
	var arena := ARENA.instantiate() as ArenaLab
	root.add_child(arena)
	var session := arena.training
	var config := ArenaTrainingConfig.new()
	config.bot_count = count
	config.arsenal = ArenaTrainingConfig.Arsenal.PISTOL
	session.seed_value = FIXTURE_SEED
	session.request_config(config)
	# Let the production session initialize the real graph and collision shapes.
	await process_frame
	session.pause_menu.resume()
	var ready := false
	for tick in MAX_READY_TICKS:
		await physics_frame
		if session.bots.size() == count and session._fresh_reset.is_empty() \
				and not session._navigation.points.is_empty():
			ready = true
			break
	var success := false
	if ready:
		# Keep normal collision participation; do not pause/disable actors.
		# The synchronous sample loop itself holds the physics snapshot fixed.
		await physics_frame
		success = _sample(session, count)
	else:
		push_error("Respawn probe fixture failed to initialize (%d bots)." % count)
	arena.queue_free()
	await process_frame
	await process_frame
	return success


func _sample(session: ArenaTrainingSession, count: int) -> bool:
	var enemies: Array[ArenaDuelState] = []
	var positions: Array[String] = []
	for bot: BotController in session.bots:
		if bot.combat.health <= 0.0:
			push_error("Respawn probe requires all enemies alive.")
			return false
		enemies.append(bot.combat)
		positions.append(str(bot.body.global_position))
	var manager := ArenaRespawnManager.new()
	manager.random.seed = SELECTION_SEED
	var timings := PackedInt64Array()
	var allies: Array[ArenaDuelState] = []
	var valid := 0
	var null_count := 0
	var filter := session._navigation.spawn_reachable
	# No await between calls: all samples see one stationary physics snapshot.
	# The manager's real bounded history evolves across selections.
	for index in SAMPLES:
		var started := Time.get_ticks_usec()
		var selected: Variant = manager.choose_spawn(session.player_state, enemies, true, allies, filter)
		timings.append(Time.get_ticks_usec() - started)
		if selected is Transform3D:
			valid += 1
		elif selected == null:
			null_count += 1
		else:
			push_error("Unexpected spawn selection result.")
			return false
	timings.sort()
	print("RESPAWN_PERF ", JSON.stringify({"bots": count, "samples": timings.size(),
		"valid": valid, "null": null_count, "fixture_seed": FIXTURE_SEED,
		"selection_seed": SELECTION_SEED, "enemy_positions": positions,
		"player_position": str(session.player.global_position),
		"nav_points": session._navigation.points.size(),
		"p50_us": _percentile(timings, 0.50), "p95_us": _percentile(timings, 0.95),
		"p99_us": _percentile(timings, 0.99), "max_us": timings[-1]}))
	return valid + null_count == SAMPLES and valid > 0


func _percentile(sorted: PackedInt64Array, fraction: float) -> int:
	return sorted[clampi(ceili(sorted.size() * fraction) - 1, 0, sorted.size() - 1)]
