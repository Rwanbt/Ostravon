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
	_session.seed_value = 3481
	_session.request_config(config)
	await _frames(20)
	var bot := _session.bots[0]
	bot.audio_perception = false
	bot.profile.evasion_chance = 1.0
	bot.profile.evasion_cooldown = 2.5
	bot.profile.chain_chance = 1.0
	bot.profile.mobility_preference = 0.0
	bot.profile.elevation_preference = 0.0
	_session.player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-16.8, 0.05, -5)))
	_session.player_state.maximum_health = 10000.0
	_session.player_state.health = 10000.0
	await _check_reactive_roll(bot)
	await _check_slide_combo(bot)
	await _check_mantle(bot)
	await _check_debug(bot)
	print("Arena AI evasion: %d passed, %d failed." % [_checks - _failures, _failures])
	_arena.queue_free()
	await process_frame
	quit(0 if _failures == 0 else 1)


func _place(bot: BotController, position: Vector3, heading: Vector3) -> void:
	bot.set_physics_process(false)
	bot.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, atan2(-heading.x, -heading.z)), position))
	await _frames(8)
	bot.combat.health = bot.combat.maximum_health
	bot.combat.protection_remaining = 0.0
	bot.reset_life()
	bot._decision_timer = 100.0
	bot._perception_timer = 100.0
	bot.set_physics_process(true)


func _check_reactive_roll(bot: BotController) -> void:
	await _place(bot, Vector3(12, 0.05, -2.7), Vector3.FORWARD)
	bot.profile.reaction = Vector2(0.2, 0.2)
	var rolls := bot.evasion.confirmed_rolls
	var stamina := bot.body.stamina.value
	await _frames(20)
	_expect(bot.evasion.confirmed_rolls == rolls, "No spontaneous reactive dodge without damage")
	bot.combat.protection_remaining = 1.0
	var blocked := bot.combat.receive_hit(10.0)
	await _frames(20)
	_expect(blocked.damage == 0.0 and bot.evasion.confirmed_rolls == rolls, "Protected hit triggers no dodge")
	bot.combat.protection_remaining = 0.0
	var hit := bot.combat.receive_hit(10.0)
	await _frames(10)
	_expect(hit.damage == 10.0 and bot.evasion.confirmed_rolls == rolls and not bot.body.is_dodge_rolling(), "Applied hit cannot trigger before reaction delay")
	await _frames(18)
	print("METRIC roll delay=%.3f stamina %.2f -> %.2f pos=%s" % [bot.evasion.last_reaction, stamina, bot.body.stamina.value, bot.body.global_position])
	_expect(bot.evasion.confirmed_rolls == rolls + 1 and bot.evasion.last_reaction >= 0.195, "Damage triggers a physically confirmed roll after delay")
	_expect(bot.body.stamina.value < stamina, "Reactive roll consumes normal stamina")
	bot.combat.receive_hit(8.0)
	await _frames(80)
	_expect(bot.evasion.confirmed_rolls == rolls + 1, "Cooldown prevents immediate repeat roll")
	await _place(bot, Vector3(12, 0.05, -2.7), Vector3.FORWARD)
	bot.advanced_mobility = false
	bot.combat.receive_hit(10.0)
	await _frames(45)
	_expect(bot.evasion.confirmed_rolls == rolls + 1, "Disabling advanced mobility prevents reactive rolls")
	bot.advanced_mobility = true


func _check_slide_combo(bot: BotController) -> void:
	await _place(bot, Vector3(16.5, 0.05, -1.5), Vector3.FORWARD)
	bot.profile.reaction = Vector2(0.05, 0.05)
	bot.tactic = BotController.Tactic.FLANK
	bot.perception.known = true
	bot.perception.visible = false
	bot.perception.source = &"sound"
	bot.perception.age = 0.0
	bot.perception.position = Vector3(0, 0.05, -8)
	bot._route = PackedVector3Array([Vector3(16.5, 0.05, -12)])
	bot._destination = bot._route[0]
	bot._has_destination = true
	var slides := bot.slides_started
	var chains := bot.evasion.confirmed_chains
	var jumps := bot.evasion.confirmed_jumps
	for i in 180:
		await physics_frame
		if bot.body.get_posture() == FpsController.Posture.SLIDING:
			break
	_expect(bot.body.get_posture() == FpsController.Posture.SLIDING, "Bot uses normal sprint-to-slide controls")
	bot.combat.receive_hit(10.0)
	await _frames(32)
	print("METRIC combo slides=%d jumps=%d chains=%d pos=%s" % [bot.slides_started - slides, bot.evasion.confirmed_jumps - jumps, bot.evasion.confirmed_chains - chains, bot.body.global_position])
	_expect(bot.evasion.confirmed_jumps == jumps + 1, "Damage during slide triggers actual slide jump")
	_expect(bot.evasion.confirmed_chains == chains + 1, "Slide jump is followed by a confirmed airborne roll")


func _check_mantle(bot: BotController) -> void:
	bot.profile.mobility_preference = 1.0
	var links := bot.traversal._links.filter(func(link: Dictionary): return link.kind == BotTraversal.Kind.MANTLE)
	_expect(links.size() == 4, "Both utility chests have two directional mantle links")
	var climbs := 0
	var drops := 0
	for link: Dictionary in links:
		await _place(bot, link.entry + Vector3.UP * 0.05, link.heading)
		bot._set_destination(link.landing)
		var before := bot.mantles_completed
		var seen := false
		for i in 600:
			await physics_frame
			seen = seen or bot.body.get_posture() == FpsController.Posture.MANTLING
			if not bot.traversal.active():
				break
		print("METRIC mantle entry=%s reached=%s posture_seen=%s" % [link.entry, bot.body.global_position, seen])
		if seen and bot.mantles_completed == before + 1 and bot.traversal.is_perch(bot.body.global_position):
			climbs += 1
			var prev_drop := bot.drops_completed
			bot._set_destination(link.entry)
			for i in 600:
				await physics_frame
				if not bot.traversal.active():
					break
			if bot.drops_completed == prev_drop + 1 and bot.body.global_position.y < 0.3:
				drops += 1
			print("METRIC descent reached=%s completed=%s" % [bot.body.global_position, bot.drops_completed == prev_drop + 1])
	_expect(climbs == 4, "All four mantle entries use real parkour and reach the chest")
	_expect(drops == 4, "All climbed perches have a verified physical descent")


func _check_debug(bot: BotController) -> void:
	await _place(bot, Vector3(12, 0.05, -2.7), Vector3.FORWARD)
	bot._route = PackedVector3Array([Vector3(12, 0.05, -6)])
	bot._has_destination = true
	bot.perception.reset()
	var overlay := _session.ai_debug
	_expect(not overlay.enabled and not overlay.is_processing(), "AI debug disabled by default")
	_session.set_ai_debug(true)
	overlay.rebuild()
	_expect(overlay.segment_count == 1 and overlay._labels[0].visible, "Debug draws only the planned route without hidden player marker")
	bot.perception.known = true
	bot.perception.position = Vector3(8, 0.05, -6)
	overlay.rebuild()
	_expect(overlay.segment_count == 4, "Last-known marker adds exactly three observation axes")
	_session.set_ai_debug(false)
	_expect(overlay.segment_count == 0 and not overlay.is_processing() and not overlay._labels[0].visible, "Disabled overlay clears lines and labels")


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
