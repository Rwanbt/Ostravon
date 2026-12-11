extends SceneTree

## Run with --headless --fixed-fps 60. Wall-clock durations use a monotonic
## microsecond clock; 3600 physics ticks constitute 60 simulated seconds.
const TICKS := 3600
const ARENA := preload("res://labs/arena_lab/arena_training_lab.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(824)
	var arena := ARENA.instantiate() as ArenaLab
	root.add_child(arena)
	for i in 20:
		await physics_frame
	var session := arena.training
	var nav := session._navigation
	nav.cache_enabled = not "--baseline" in OS.get_cmdline_user_args()
	var config := ArenaTrainingConfig.new()
	config.bot_count = 3
	config.difficulty = 4
	config.arsenal = ArenaTrainingConfig.Arsenal.PISTOL
	session.seed_value = 824
	nav.profiling_enabled = true
	nav.reset_profile()
	session.request_config(config)
	session.pause_menu.resume()
	for i in 25:
		await physics_frame
	var build_stats := nav.profile_snapshot()
	if session.bots.size() != 3 or not session._fresh_reset.is_empty():
		push_error("Navigation fixture failed to initialize")
		quit(1)
		return
	nav.reset_profile()
	var start := Time.get_ticks_usec()
	var initial_elapsed := session.stats.elapsed
	for tick in TICKS:
		if tick % 600 == 0:
			# Fixed, unobstructed placements stimulate pursuit and relocation
			# without consuming player input or changing the opponent AI.
			var positions := [Vector3(-12, 0.05, 12.5), Vector3(12, 0.05, 12.5),
				Vector3(12, 0.05, -12.5), Vector3(-12, 0.05, -12.5),
				Vector3(0, 0.05, 12.5), Vector3(0, 0.05, -12.5)]
			session.player.set_spawn_transform(Transform3D(Basis.IDENTITY, positions[tick / 600]))
		await physics_frame
	var wall_usec := Time.get_ticks_usec() - start
	var elapsed := session.stats.elapsed - initial_elapsed
	var bots: Array[Dictionary] = []
	for bot: BotController in session.bots:
		bots.append({"id": bot.combat.peer_id, "shots": bot.weapon.shots, "repaths": bot.repaths,
			"blocked": bot.blocked_events, "distance": bot.distance_traveled,
			"position": str(bot.body.global_position), "life": bot.combat.life})
	var report := {"ticks": TICKS, "simulated_seconds": elapsed, "wall_usec": wall_usec,
		"points": nav.points.size(), "build": build_stats, "navigation": nav.profile_snapshot(),
		"bots": bots, "player_deaths": session.stats.deaths}
	print("NAV_PERF ", JSON.stringify(report))
	nav.profiling_enabled = false
	arena.queue_free()
	await process_frame
	quit(0 if absf(elapsed - 60.0) < 0.1 else 1)
