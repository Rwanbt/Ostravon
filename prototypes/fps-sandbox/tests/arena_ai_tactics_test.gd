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
	config.arsenal = ArenaTrainingConfig.Arsenal.PISTOL
	config.protection_time = 0.0
	config.advanced_mobility = false
	config.audio_perception = false
	_session.seed_value = 361
	_session.request_config(config)
	await _frames(25)
	await _check_observation()
	config.bot_count = 3
	_session.request_config(config)
	await _frames(25)
	await _check_relay()
	await _check_spawn_filter(config)
	print("Arena AI tactics: %d passed, %d failed." % [_checks - _failures, _failures])
	_arena.queue_free()
	await process_frame
	quit(0 if _failures == 0 else 1)


func _check_observation() -> void:
	var bot := _session.bots[0]
	bot.set_physics_process(false)
	var player := _session.player
	var input := player.get_node("LocalInput") as LocalFpsInput
	input.set_physics_process(false)
	player.set_spawn_transform(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(12, 0.05, 12.5)))
	bot.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-3, 0.05, 12.5)))
	await _frames(8)
	bot.reset_life()
	bot.profile.anticipation = 0.75
	player.set_network_intent(Vector2(0, -1), PI * 0.5, 0.0, false, false, false)
	for i in 16:
		await _frames(6)
		bot._perception_timer = 0.0
		bot._sample_perception(0.1)
		bot.opponent.advance(0.1)
	player.set_move_intent(Vector2.ZERO, false, false)
	_expect(bot.perception.visible and bot.opponent.style() == BotOpponentModel.Style.RUSHING,
		"Live player movement produces a rushing observation")
	var last := bot.perception.position
	bot.perception.visible = false
	bot.perception.age = 0.1
	bot._change_tactic(BotController.Tactic.SEARCH)
	bot._search_observation()
	_expect(bot.predicted_searches > 0 and bot._has_destination and bot._destination.distance_to(last) <= 3.001
		and bot._destination.distance_to(last) > 0.75, "Lost contact selects a bounded real navigation hypothesis")
	bot._has_destination = false
	bot._search_wait = 1.0
	bot._search_observation()
	_expect(bot._destination.is_equal_approx(last), "Failed predicted search returns to last visual observation")
	# Place target behind solid spawn screen; no aim or weapon bypass is permitted.
	player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-16.8, 0.05, -5)))
	bot.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-10, 0.05, -5)))
	await _frames(6)
	bot._perception_timer = 0.0
	bot._sample_perception(0.1)
	var before := bot.weapon.shots
	bot.tactic = BotController.Tactic.ATTACK
	bot._reaction_remaining = 0.0
	bot._fire(0.1)
	await _frames(15)
	_expect(not bot.perception.visible and bot.weapon.shots == before, "No shot on a hidden opponent after anticipation")
	# Real life change clears memory, including style and squad orders.
	_session.player_state.life += 1
	bot._physics_process(1.0 / 60.0)
	_expect(bot.opponent.style() == BotOpponentModel.Style.UNKNOWN and bot.squad_order == SquadEngagement.Order.FREE,
		"Player life boundary clears adaptation and attack order")
	input.set_physics_process(true)


func _check_relay() -> void:
	var bots := _session.bots
	_session._coordinator.set_physics_process(false)
	_session.player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(10, 0.05, 12.5)))
	_session.player_state.maximum_health = 10000.0
	_session.player_state.health = 10000.0
	_session.player_state.protection_remaining = 0.0
	for i in 3:
		var bot := bots[i]
		bot.set_physics_process(false)
		bot.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(2 + i * 2.0, 0.05, 12.5 - i * 0.3)))
		bot.body.set_move_intent(Vector2.ZERO, false, false)
		bot.reset_life()
		bot.weapon.restock()
		bot.weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
		bot.weapon.set_equipped(true)
		bot.role = [BotController.Role.PRESSURE, BotController.Role.FLANK, BotController.Role.SUPPORT][i]
		bot.profile.coordination = 1.0
		bot.profile.elevation_preference = 0.0
	await _frames(65)
	for bot: BotController in bots:
		bot._perception_timer = 0.0
		bot._sample_perception(0.1)
	# Support has a clear line. Reload is a real normal weapon request.
	var pressure := bots[0]
	var support := bots[2]
	pressure.weapon.ammo.loaded = 1
	pressure.weapon.request_reload()
	await _frames(2)
	_session._coordinator._coordinate_engagement(bots, 0.4)
	for bot: BotController in bots:
		print("METRIC relay ", bot.body.name, " role=", bot.role, " order=", bot.squad_order, " state=", _session._coordinator._member_snapshot(bot), " eye=", bot.body.first_person_camera.global_position, " yaw=", bot.body.global_rotation.y, " posture=", bot.body.get_posture(), " health=", bot.combat.health)
	_expect(pressure.weapon.reload_remaining > 0.0 and support.squad_order == SquadEngagement.Order.RELAY,
		"Actual reload assigns relay to visible ready support")
	support.tactic = BotController.Tactic.COVER
	support._tactic_age = 0.0
	support._decide()
	_expect(support.tactic == BotController.Tactic.ATTACK and support.relay_engagements == 1,
		"Relay changes support decision rather than being only diagnostic")
	var shots := support.weapon.shots
	support._decision_timer = 0.0
	support.set_physics_process(true)
	await _frames(90)
	_expect(support.weapon.shots > shots, "Support relay fires through the actual weapon")
	_session._coordinator.enabled = false
	_session._coordinator._physics_process(0.5)
	_expect(bots.all(func(bot: BotController): return bot.squad_order == SquadEngagement.Order.FREE),
		"Disabled coordination releases all attack orders")
	_session._coordinator.set_physics_process(true)


func _check_spawn_filter(config: ArenaTrainingConfig) -> void:
	# Regression: this seed previously placed Bot3 wholly inside WestScreen.
	_session.seed_value = 824
	config.advanced_mobility = true
	config.audio_perception = true
	config.projectiles = true
	config.arsenal = ArenaTrainingConfig.Arsenal.RANDOM
	config.protection_time = 2.5
	_session.set_navigation_profiling(true)
	_session.request_config(config)
	await _frames(30)
	var invalid := Vector3(-13.62966, 0.05, -4.803272)
	_expect(not _session._navigation.spawn_reachable(invalid), "Enclosed screen interior is not a valid respawn")
	_expect(_session.bots.size() == 3 and _session._fresh_reset.is_empty(), "Seed 824 produces three initialized opponents")
	_expect(_session.bots.all(func(bot: BotController): return not _session._navigation._inside_solid(bot.body.global_position)),
		"Real ranked respawn selection rejects enclosed geometry")
	var data := _session._navigation.profile_snapshot()
	_expect(data.methods.has(&"spawn_reachable") and int(data.methods[&"spawn_reachable"].calls) >= 4,
		"Navigation profiling counts actual spawn validation calls")
	_session.set_navigation_profiling(false)
	_expect(not _session.navigation_profiling_enabled() and _session.navigation_diagnostics().contains("requêtes physiques"),
		"Profiler can stop and retain the last real measurement")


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
