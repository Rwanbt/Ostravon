extends SceneTree
## Actual bot, weapon and physics ticks. Fixed seed and isolated user data in runner.
const ARENA := preload("res://labs/arena_lab/arena_training_lab.tscn")
var _arena: ArenaLab
var _session: ArenaTrainingSession
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_arena = ARENA.instantiate() as ArenaLab
	root.add_child(_arena)
	await _frames(20)
	_session = _arena.training
	_session.seed_value = 901
	_session.pause_menu.resume()
	var config := ArenaTrainingConfig.new()
	config.arsenal = ArenaTrainingConfig.Arsenal.PISTOL
	config.protection_time = 0.0
	config.bot_count = 1
	var delays: Array[float] = []
	for level in 5:
		config.difficulty = level
		_session.request_config(config)
		await _frames(18)
		var bot := _session.bots[0]
		_session.set_ai_profile(BotDifficulty.from_level(level))
		_session.player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(10, 0.05, 12.5)))
		bot.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(2, 0.05, 12.5)))
		_session.player_state.maximum_health = 10000.0
		_session.player_state.health = 10000.0
		_session.player_state.protection_remaining = 0.0
		bot.combat.protection_remaining = 0.0
		bot.reset_life()
		bot.weapon.restock()
		bot.weapon.reset_statistics()
		bot._last_shots = 0
		await _frames(300)
		var delay := bot.last_reaction_seconds
		delays.append(delay)
		print("METRIC %s: reaction %.3fs, shots %d, hits %d, movement %.1fm, blocks %d" % [
			BotDifficulty.LABELS[level], delay, bot.weapon.shots, bot.weapon.hits,
			bot.distance_traveled, bot.blocked_events])
		_expect(bot.weapon.shots > 0 and delay >= bot.profile.reaction.x - 0.035,
			"Level %d uses real trigger and respects minimum reaction" % level)
		_expect(bot.weapon.shots <= 30, "Level %d respects weapon cadence" % level)
	_expect(delays[4] > 0.0 and delays[0] > delays[4], "Elite reacts faster than beginner in controlled fixture")
	await _check_perception()
	await _check_squad(config)
	print("Arena AI behavior: %d passed, %d failed." % [_checks - _failures, _failures])
	_arena.queue_free()
	await process_frame
	quit(0 if _failures == 0 else 1)


func _check_perception() -> void:
	var bot := _session.bots[0]
	bot.set_physics_process(false)
	var player := _session.player
	player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-16.8, 0.05, -5)))
	bot.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-10, 0.05, -5)))
	await _frames(3)
	var sense := BotPerception.new()
	sense.sample(bot.body, player, bot.profile, true)
	_expect(not sense.visible and not sense.known, "Solid cover hides a player with no prior knowledge")
	sense.hear(bot.body, player.global_position, 1.0, bot.profile, bot.random)
	_expect(not sense.known, "Weak occluded sound is not detected")
	sense.hear(bot.body, player.global_position, 34.0, bot.profile, bot.random)
	_expect(sense.known and not sense.visible and sense.source == &"sound", "Loud occluded sound gives uncertain memory, not vision")
	var relay := BotPerception.new()
	relay.share_observation(sense)
	var chained := BotPerception.new()
	chained.share_observation(relay)
	_expect(relay.known and not relay.visible and not chained.known, "Squad relays do not invent or recursively amplify observations")
	sense.advance(bot.profile.memory + 0.1, bot.profile.memory)
	_expect(not sense.known, "Memory expires")
	bot.perception.known = true
	bot.perception.visible = true
	bot.perception.source = &"vision"
	bot.perception.position = player.global_position
	bot._target_life = _session.player_state.life
	_session.player_state.life += 1
	bot.set_physics_process(true)
	await _frames(2)
	_expect(not bot.perception.visible and not bot.perception.known, "Respawn invalidates previous-life knowledge")


func _check_squad(config: ArenaTrainingConfig) -> void:
	config.bot_count = 3
	config.difficulty = 3
	config.arsenal = ArenaTrainingConfig.Arsenal.RANDOM
	config.restore_ammo = true
	_session.request_config(config)
	await _frames(20)
	_session.player_state.maximum_health = 100.0
	# 45 simulated seconds, ordinary respawn rules; no teleportation or direct AI input.
	var start := _session.stats.elapsed
	var start_positions: Array[Vector3] = []
	for bot: BotController in _session.bots:
		start_positions.append(bot.body.global_position)
	var out_of_bounds := false
	var role_changes := 0
	var roles: Array[int] = []
	for bot: BotController in _session.bots:
		roles.append(bot.role)
	for i in 2700:
		await physics_frame
		if i % 60 != 0:
			continue
		for j in _session.bots.size():
			var bot := _session.bots[j]
			var p := bot.body.global_position
			out_of_bounds = out_of_bounds or not p.is_finite() or absf(p.x) > 20.0 or absf(p.z) > 15.0 or p.y < -1.0
			if roles[j] != bot.role:
				role_changes += 1
				roles[j] = bot.role
	_expect(_session.stats.elapsed - start >= 44.9, "45 simulated seconds complete")
	_expect(not out_of_bounds, "Bots remain within finite arena bounds")
	var total_shots := 0
	for bot: BotController in _session.bots:
		print("METRIC long-run %s: %s" % [bot.body.name, bot.diagnostics()])
		_expect(bot.distance_traveled > 10.0, "%s moves through the arena" % bot.body.name)
		total_shots += bot.weapon.shots
	_expect(total_shots > 0, "Squad engages in real combat during long run")
	print("METRIC long-run: shots %d, player deaths %d, role changes %d" % [total_shots, _session.stats.deaths, role_changes])
	_expect(role_changes < 60, "Squad roles do not churn every decision tick")


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
