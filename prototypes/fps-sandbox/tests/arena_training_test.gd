extends SceneTree

const ARENA := preload("res://labs/arena_lab/arena_training_lab.tscn")

var _checks := 0
var _failures := 0
var _arena: ArenaLab
var _session: ArenaTrainingSession


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_arena = ARENA.instantiate() as ArenaLab
	root.add_child(_arena)
	await _frames(20)
	_session = _arena.training
	_expect(is_instance_valid(_session) and _session.pause_menu.is_open(),
		"Training configuration opens before combat")
	var config := ArenaTrainingConfig.new()
	config.bot_count = 3
	config.difficulty = 4
	config.arsenal = ArenaTrainingConfig.Arsenal.PISTOL
	_session.seed_value = 824
	_session.request_config(config)
	_session.pause_menu.resume()
	await _frames(25)
	_expect(_session.bots.size() == 3, "Three authoritative bots spawn")
	_expect(_session.hud.duel == _session.player_state, "HUD reads real player health")
	_expect(root.get_camera_3d() == _session.player.first_person_camera,
		"Bot observer cameras never replace the local camera")
	_expect(&"arena_ai" in _session.calibration.category_ids(), "Arena F1 exposes AI & Combat")
	_session.calibration.set_category_filter(&"arena_ai")
	_expect(_session.calibration._arena_ai_panel.visible, "AI calibration panel can be opened")
	var ai := _session.ai_profile
	ai.set_value("turn_rate", 345.0)
	_expect(is_equal_approx(_session.bots[0].profile.turn_rate, 345.0), "Live AI calibration reaches bots")
	_expect(ai.save_profile() == OK and is_equal_approx(BotDifficulty.load_profile(4).turn_rate, 345.0),
		"AI calibration persists separately by difficulty")
	_session.set_ai_profile(BotDifficulty.from_level(4))
	_session.calibration.set_category_filter(&"all")
	var occupied := [_session.player.global_position]
	for bot: BotController in _session.bots:
		_expect(bot.body.get_node_or_null("GunplayWeapon/Input") == null and bot.combat.health > 0.0,
			"Bot has shared combat but no local keyboard input")
		for position: Vector3 in occupied:
			_expect(bot.body.global_position.distance_to(position) > 2.0, "Spawn is separated")
		occupied.append(bot.body.global_position)
	_expect(_session._navigation.points.size() > 80, "Collision-validated navigation graph exists")
	var route := _session._navigation.path(Vector3(-16, 0, 0), Vector3(0, 3.2, 0))
	_expect(not route.is_empty() and route[-1].y > 2.9, "Navigation connects floor and roof")
	var origins: Array[Vector3] = []
	for bot: BotController in _session.bots:
		origins.append(bot.body.global_position)
	await _frames(180)
	var moved := 0
	for index in _session.bots.size():
		moved += int(_session.bots[index].body.global_position.distance_to(origins[index]) > 1.0)
	_expect(moved >= 2, "At least two bots move independently through the arena")
	_expect(_session.bots.any(func(bot: BotController): return bot.role == BotController.Role.FLANK),
		"Squad assigns a flanker")
	var time_before := _session.stats.elapsed
	_session.pause_menu.open()
	await _frames(30)
	_expect(is_equal_approx(time_before, _session.stats.elapsed), "Pause freezes combat clock")
	_session.pause_menu.resume()
	config.bot_count = 1
	_session.request_config(config)
	await _frames(20)
	_expect(_session.bots.size() == 1 and _arena.get_node_or_null("Bot2") == null,
		"Reconfiguration removes old squad")
	await _test_fire()
	_session.set_projectiles(true)
	_expect(_session.player_state.get_body().get_node("GunplayWeapon").projectile_manager.enabled and _session.bots[0].weapon.projectile_manager.enabled,
		"Projectile mode applies to both sides")
	_session.set_projectiles(false)
	_expect(not _session.bots[0].weapon.projectile_manager.enabled, "Projectile mode can be disabled live")
	var sample_stats := ArenaTrainingStats.new()
	sample_stats.record_attack({"kind": "launched"}, true, 1)
	sample_stats.record_impact({"damage": 40, "zone": &"head", "killed": true}, true, 1)
	_expect(sample_stats.shots == 1 and sample_stats.hits == 1 and sample_stats.kills == 1,
		"Projectile launch and impact are counted separately")
	await _test_rounds(config)
	config.rounds = false
	config.bot_count = 0
	_session.request_config(config)
	await _frames(20)
	_expect(_session.bots.is_empty() and _session.player_state.health > 0.0,
		"Exploration mode is available after combat")
	print("Arena training: %d passed, %d failed." % [_checks - _failures, _failures])
	_arena.queue_free()
	await process_frame
	quit(0 if _failures == 0 else 1)


func _test_fire() -> void:
	var bot := _session.bots[0]
	_session.player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(10, 0.05, 12.5)))
	bot.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(2, 0.05, 12.5)))
	bot.reset_life()
	_session.player_state.protection_remaining = 0.0
	bot.combat.protection_remaining = 0.0
	var original := _session.player_state.health
	var shots := bot.weapon.shots
	var observed := false
	for index in 360:
		await physics_frame
		observed = observed or bot.perception.visible
		if _session.stats.damage_received > 0.0:
			break
	_expect(observed, "Bot perceives a visible player")
	_expect(bot.weapon.shots > shots, "Bot fires through the actual weapon runtime")
	_expect(_session.player_state.health < original or _session.stats.damage_received > 0.0,
		"Bot can damage the player through live hitboxes")
	_session.player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-16.8, 0.05, -5)))
	bot.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-10, 0.05, -5)))
	var perception := BotPerception.new()
	await _frames(2)
	perception.sample(bot.body, _session.player, bot.profile, true)
	_expect(not perception.visible, "Opaque spawn screen occludes direct vision")


func _test_rounds(config: ArenaTrainingConfig) -> void:
	config.rounds = true
	config.full_health = false
	config.respawn_delay = 0.2
	config.protection_time = 0.0
	_session.request_config(config)
	await _frames(20)
	var bot := _session.bots[0]
	_expect(is_equal_approx(bot.combat.health, 100.0), "Fresh session starts at full health")
	var life := bot.combat.life
	bot.combat.receive_hit(1000.0)
	await _frames(35)
	_expect(_session.stats.wins == 1 and bot.combat.life > life and bot.combat.health > 0.0,
		"Winning a round starts a new life and records the result")
	_expect(is_equal_approx(bot.combat.health, 50.0), "Configured subsequent life restoration applies")
	_session.player_state.protection_remaining = 0.0
	_session.player_state.receive_hit(1000.0)
	await _frames(35)
	_expect(_session.stats.losses == 1 and _session.player_state.health > 0.0,
		"Losing a round respawns the player")


func _frames(count: int) -> void:
	for index in count:
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
