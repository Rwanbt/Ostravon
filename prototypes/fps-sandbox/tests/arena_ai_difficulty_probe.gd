extends SceneTree

## Optional headless screening of the five default AI profiles, using real
## movement, perception, hitboxes and pistol fire against a passive target.
## Run with isolated XDG_DATA_HOME, --headless --fixed-fps 60 --script ...
## Optional arguments: -- --seconds=10 --seed=824 (5–30 simulated seconds).
## This controlled fixture is not a full gameplay balance or FPS benchmark.
const ARENA := preload("res://labs/arena_lab/arena_training_lab.tscn")
const TICKS_PER_SECOND := 60
const DEFAULT_SECONDS := 5
const DEFAULT_SEED := 901
const MAX_READY_TICKS := 120
const TARGET_HEALTH := 10000.0
const TARGET_SPAWN := Vector3(10, 0.05, 12.5)
const BOT_SPAWN := Vector3(2, 0.05, 12.5)

var _seconds := DEFAULT_SECONDS
var _seed := DEFAULT_SEED


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless" or Engine.physics_ticks_per_second != TICKS_PER_SECOND:
		push_error("Difficulty probe requires headless physics at 60 Hz.")
		quit(1)
		return
	if not _read_arguments():
		quit(1)
		return
	for moving: bool in [false, true]:
		for level in BotDifficulty.LABELS.size():
			if not await _fixture(level, moving):
				quit(1)
				return
	quit(0)


func _read_arguments() -> bool:
	for argument: String in OS.get_cmdline_user_args():
		var parts := argument.split("=", false, 1)
		if parts.size() != 2 or not parts[1].is_valid_int():
			push_error("Expected --seconds=5..30 or --seed=nonnegative_integer.")
			return false
		var value := parts[1].to_int()
		if parts[0] == "--seconds" and value >= 5 and value <= 30:
			_seconds = value
		elif parts[0] == "--seed" and value >= 0:
			_seed = value
		else:
			push_error("Invalid difficulty probe argument: " + argument)
			return false
	return true


func _fixture(level: int, moving: bool) -> bool:
	seed(_seed)
	var arena := ARENA.instantiate() as ArenaLab
	root.add_child(arena)
	var session := arena.training
	var config := ArenaTrainingConfig.new()
	config.bot_count = 1
	config.difficulty = level
	config.arsenal = ArenaTrainingConfig.Arsenal.PISTOL
	config.protection_time = 0.0
	config.projectiles = false
	session.seed_value = _seed
	session.request_config(config)
	await process_frame
	var ready := false
	for tick in MAX_READY_TICKS:
		await physics_frame
		if session.bots.size() == 1 and session._fresh_reset.is_empty() and not session._navigation.points.is_empty():
			ready = true
			break
	var success := false
	if ready:
		var bot := session.bots[0]
		if await _warm_weapon(session, bot):
			_prepare(session, bot, level)
			success = await _sample(session, bot, level, moving)
		else:
			push_error("Difficulty probe pistol failed to finish drawing.")
	else:
		push_error("Difficulty probe fixture did not initialize.")
	arena.queue_free()
	await process_frame
	await process_frame
	return success


func _warm_weapon(session: ArenaTrainingSession, bot: BotController) -> bool:
	# Let the real draw timer run before exposing the bot to measured contact.
	# Keep AI disabled only during warmup; no fire or perception is synthesized.
	bot.set_physics_process(false)
	session.pause_menu.resume()
	session._set_paused(false)
	var input := session.player.get_node("LocalInput") as LocalFpsInput
	input.set_physics_process(false)
	session.player.set_move_intent(Vector2.ZERO, false, false)
	bot.body.set_move_intent(Vector2.ZERO, false, false)
	bot.weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	for tick in MAX_READY_TICKS:
		await physics_frame
		if not bot.weapon.is_drawing() and bot.weapon.can_act():
			return true
	return false


func _prepare(session: ArenaTrainingSession, bot: BotController, level: int) -> void:
	session.set_ai_profile(BotDifficulty.from_level(level))
	var player := session.player
	player.set_spawn_transform(Transform3D(Basis.IDENTITY, TARGET_SPAWN))
	bot.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, -PI * 0.5), BOT_SPAWN))
	# Keep contact continuous instead of conflating aim with random respawns.
	session.player_state.maximum_health = TARGET_HEALTH
	session.player_state.health = TARGET_HEALTH
	session.player_state.protection_remaining = 0.0
	bot.combat.protection_remaining = 0.0
	bot.weapon.restock()
	bot.weapon.reset_statistics()
	bot.weapon.spread_random.seed = _seed
	bot.random.seed = _seed
	bot.reset_life()
	bot.last_reaction_seconds = -1.0
	bot.distance_traveled = 0.0
	bot.observed_seconds = 0.0
	bot._last_shots = 0
	bot._perception_timer = 0.0
	bot._decision_timer = 0.0
	bot.set_physics_process(true)


func _sample(session: ArenaTrainingSession, bot: BotController, level: int, moving: bool) -> bool:
	var player := session.player
	var total_ticks := _seconds * TICKS_PER_SECOND
	var first_contact := -1
	var first_shot := -1
	var visible_ticks := 0
	var distance := 0.0
	var previous := player.global_position
	var started := session.stats.elapsed
	var initial_damage := session.stats.damage_received
	for tick in total_ticks:
		# Alternate approach and retreat in the open southern lane, using actual
		# controller movement/acceleration and collisions, not position writes.
		var direction := Vector2.ZERO
		if moving:
			direction.x = -1.0 if (tick / TICKS_PER_SECOND) % 2 == 0 else 1.0
		player.set_move_intent(direction, false, false)
		await physics_frame
		if bot.perception.visible:
			visible_ticks += 1
			if first_contact < 0:
				first_contact = tick + 1
		if first_shot < 0 and bot.weapon.shots > 0:
			first_shot = tick + 1
		var position := player.global_position
		distance += Vector2(position.x - previous.x, position.z - previous.z).length()
		previous = position
	player.set_move_intent(Vector2.ZERO, false, false)
	var elapsed := session.stats.elapsed - started
	var damage := session.stats.damage_received - initial_damage
	var reaction: Variant = float(first_shot - first_contact) / TICKS_PER_SECOND if first_contact >= 0 and first_shot >= first_contact else null
	var shots := bot.weapon.shots
	var hits := bot.weapon.hits
	print("AI_DIFFICULTY ", JSON.stringify({"level": level, "label": BotDifficulty.LABELS[level],
		"target": "moving" if moving else "static", "seed": _seed, "seconds": elapsed,
		"weapon": "pistol_hitscan", "draw_warmup": true,
		"first_contact_s": float(first_contact) / TICKS_PER_SECOND if first_contact >= 0 else null,
		"first_shot_s": float(first_shot) / TICKS_PER_SECOND if first_shot >= 0 else null,
		"reaction_s": reaction, "visible_s": float(visible_ticks) / TICKS_PER_SECOND,
		"shots": shots, "hits": hits, "damage": damage,
		"accuracy_pct": 100.0 * hits / shots if shots > 0 else null,
		"bot_distance_m": bot.distance_traveled, "target_distance_m": distance,
		"target_health": session.player_state.health, "blocks": bot.blocked_events}))
	var valid := absf(elapsed - _seconds) < 0.05 and session.player_state.health > 0.0 \
		and hits <= shots and (distance > 1.0 if moving else distance < 0.1)
	if not valid:
		push_error("Difficulty probe failed duration, target motion or hit consistency checks.")
	return valid
