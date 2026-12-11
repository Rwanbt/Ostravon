extends SceneTree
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
	_session.pause_menu.resume()
	var config := ArenaTrainingConfig.new()
	config.bot_count = 1
	config.difficulty = 4
	config.protection_time = 0.0
	_session.seed_value = 1209
	_session.request_config(config)
	await _frames(20)
	var bot := _session.bots[0]
	_session.player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(17, 0.05, 12)))
	_session.player_state.maximum_health = 10000.0
	_session.player_state.health = 10000.0
	bot.audio_perception = false
	bot.set_physics_process(false)
	var links := bot.traversal._links.filter(func(link: Dictionary): return link.kind in [BotTraversal.Kind.LIFT, BotTraversal.Kind.VAULT])
	_expect(links.size() == 12, "Four lifts and eight directional vault links are derived from arena geometry")
	var lift_successes := 0
	var vault_successes := 0
	for link: Dictionary in links:
		bot.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, atan2(-link.heading.x, -link.heading.z)), link.entry + Vector3.UP * 0.05))
		await _frames(8)
		bot.reset_life()
		bot._decision_timer = 100.0
		var goal: Vector3 = link.landing
		if link.kind == BotTraversal.Kind.VAULT:
			goal += (link.heading as Vector3) * 0.7
		bot._set_destination(goal)
		var chosen := bot.traversal.kind
		var start_success := bot.mobility_successes
		var start_failure := bot.mobility_failures
		bot.set_physics_process(true)
		var height := bot.body.global_position.y
		var launched := false
		var vaulting := false
		for i in 480:
			await physics_frame
			height = maxf(height, bot.body.global_position.y)
			launched = launched or bot.body.velocity.y > 5.0
			vaulting = vaulting or bot.body.get_posture() == FpsController.Posture.VAULTING
			if not bot.traversal.active():
				break
		bot.set_physics_process(false)
		var success := bot.mobility_successes > start_success
		print("METRIC %s %s chosen=%s success=%s failure=%s max_y=%.2f end=%s launched=%s vaulting=%s" % [
			BotTraversal.Kind.keys()[link.kind], link.entry, BotTraversal.Kind.keys()[chosen], success,
			bot.mobility_failures > start_failure, height, bot.body.global_position, launched, vaulting])
		if link.kind == BotTraversal.Kind.LIFT and success and launched:
			lift_successes += 1
		elif link.kind == BotTraversal.Kind.VAULT and success and vaulting:
			vault_successes += 1
	_expect(lift_successes == 4, "Bot selects and completes all four real lift traversals")
	_expect(vault_successes >= 4, "Bot selects and completes at least four real vault traversals")
	# An observed threat can justify a reachable elevated firing point.
	bot.body.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-12, 0.05, -5.7)))
	await _frames(8)
	var high: Variant = _session._navigation.elevated_point(bot.body, Vector3(12, 1.2, -8), bot.random)
	_expect(high is Vector3 and high.y > 2.8, "Elevation scoring finds a reachable roof position")
	bot.reset_life()
	bot._decision_timer = 100.0
	bot._set_destination(Vector3(0, 3.24, 0))
	var selected := bot.traversal.active()
	bot.set_physics_process(true)
	var start_lifts := bot.lifts_completed
	for i in 540:
		await physics_frame
		if not bot.traversal.active():
			break
	bot.set_physics_process(false)
	print("METRIC approach: selected=%s lifts=%d position=%s" % [selected, bot.lifts_completed - start_lifts, bot.body.global_position])
	_expect(selected and bot.lifts_completed > start_lifts, "Bot approaches a lift from outside its footprint and reaches roof")
	# Disabled option never selects a special link.
	bot.reset_life()
	bot.advanced_mobility = false
	bot.body.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-7.5, 0.05, -5.7)))
	await _frames(5)
	bot._set_destination(Vector3(0, 3.24, 0))
	_expect(not bot.traversal.active(), "Mobility option disables special route selection")
	print("Arena AI mobility: %d passed, %d failed." % [_checks - _failures, _failures])
	_arena.queue_free()
	await process_frame
	quit(0 if _failures == 0 else 1)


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
