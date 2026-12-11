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
	_session.seed_value = 251
	var cfg := ArenaTrainingConfig.new()
	cfg.exercise = ArenaTrainingConfig.Exercise.AIM
	cfg.duration_seconds = 30
	cfg.bot_count = 1
	cfg.difficulty = 4
	cfg.protection_time = 0.0
	cfg.arsenal = ArenaTrainingConfig.Arsenal.PISTOL
	_session.request_config(cfg)
	_session.pause_menu.resume()
	await _frames(25)
	var bot := _session.bots[0]
	var player := _session.player
	player.set_spawn_transform(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(10, 0.05, 12.5)))
	bot.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(2, 0.05, 12.5)))
	bot.reset_life()
	await _frames(180)
	_expect(bot.distance_traveled > 1.0 and not bot.fire_enabled and bot.weapon.shots == 0,
		"Aim exercise uses moving bots without return fire")
	_expect(_session.stats.damage_received == 0.0 and _session.player_state.health == 100.0,
		"Aim exercise does not damage player")
	_expect(_session.hud.training_notice.contains("Aim"), "Countdown appears in existing HUD notice")
	var time := _session.stats.elapsed
	_session.pause_menu.open()
	await _frames(30)
	_expect(is_equal_approx(time, _session.stats.elapsed), "Menu pause suspends exercise clock")
	_session.pause_menu.resume()
	await _frames(10)
	# Complete the whole 30 second exercise through actual fixed-rate ticks.
	var weapon := player.get_node("GunplayWeapon") as GunplayWeapon
	weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	for tick in 1800:
		if _session.completed:
			break
		if tick % 18 == 0:
			weapon.set_trigger(true)
			weapon.set_trigger(false)
		await physics_frame
	_expect(_session.stats.shots > 0, "Complete exercise records actual weapon shots")
	_expect(_session.completed and _session.stats.finalized and _session.stats.elapsed == 30.0,
		"Timed session reaches exact deadline and seals results")
	_expect(_session.pause_menu.is_open() and _session.pause_menu._training.visible and not _session.can_resume(),
		"Completed exercise opens result menu and cannot resume")
	var end_pos := bot.body.global_position
	await _frames(60)
	_expect(bot.body.global_position.is_equal_approx(end_pos) and _session.stats.elapsed == 30.0,
		"Completed session freezes actual actor physics and timer")
	_expect(ArenaTrainingHistory.entries().size() == 1 and _session.report().contains("Résultat enregistré"),
		"Completed exercise is archived exactly once")
	_session.pause_menu.resume()
	_expect(_session.pause_menu._training.visible, "Resume cannot unfreeze completed session")
	_session.request_config(cfg)
	_session.pause_menu.resume()
	await _frames(20)
	_expect(not _session.completed and not _session.stats.finalized and _session.stats.elapsed < 1.0,
		"Restart creates new active exercise")
	# The same unmodified drill compares with the first recorded run.
	_session.stats.elapsed = 29.95
	await _frames(10)
	_expect(_session.completed and ArenaTrainingHistory.entries().size() == 2 and _session.report().contains("Session comparable précédente"),
		"Second equivalent exercise compares against the previous completed run")
	_session.request_config(cfg)
	_session.pause_menu.resume()
	await _frames(20)
	# Changed calibration invalidates comparison, even if changed back later.
	_session.pause_menu.open()
	await _frames(2)
	_session.ai_profile.set_value("turn_rate", 355.0)
	_session.pause_menu.resume()
	await _frames(2)
	_expect(not _session._comparison_valid, "Changing gameplay calibration invalidates comparable run")
	_session.stats.elapsed = 29.95
	await _frames(10)
	_expect(_session.completed and ArenaTrainingHistory.entries().size() == 2 and _session.report().contains("non archivé"),
		"Modified exercise completes but does not pollute comparable history")
	cfg.exercise = ArenaTrainingConfig.Exercise.DUEL
	cfg.bot_count = 3
	cfg.rounds = true
	_session.request_config(cfg)
	_session.pause_menu.resume()
	await _frames(20)
	_expect(_session.bots.size() == 1 and _session.bots[0].fire_enabled and not _session.config.rounds,
		"Duel forces one active adversary and continuous format")
	cfg.exercise = ArenaTrainingConfig.Exercise.SURVIVAL
	cfg.bot_count = 0
	_session.request_config(cfg)
	await _frames(20)
	_expect(_session.bots.size() == 3 and _session.bots.all(func(b: BotController): return b.fire_enabled),
		"Survival forces three active opponents")
	cfg.exercise = ArenaTrainingConfig.Exercise.FREE
	cfg.bot_count = 0
	_session.request_config(cfg)
	await _frames(20)
	_expect(_session.bots.is_empty() and not _session.config.timed() and _session.hud.training_notice.is_empty(),
		"Legacy exploration has no exercise timer")
	var panel := _session.pause_menu._training
	panel.open(cfg, _session.report())
	var exercise := panel._fields["exercise"] as OptionButton
	exercise.select(ArenaTrainingConfig.Exercise.SURVIVAL)
	panel._exercise_changed(exercise.selected)
	_expect((panel._fields["bot_count"] as OptionButton).selected == 3 and (panel._fields["bot_count"] as OptionButton).disabled,
		"Survival UI locks the adversary count to three")
	exercise.select(ArenaTrainingConfig.Exercise.FREE)
	panel._exercise_changed(exercise.selected)
	_expect(not (panel._fields["bot_count"] as OptionButton).disabled and not (panel._fields["duration_seconds"] as SpinBox).editable,
		"Free mode unlocks opponent count and disables duration")
	var legacy := ArenaTrainingConfig.from_data({"bot_count": 2, "rounds": true})
	_expect(legacy.exercise == ArenaTrainingConfig.Exercise.FREE and legacy.bot_count == 2 and legacy.rounds,
		"Old saved configuration retains free combat behavior")
	var loaded := ArenaTrainingConfig.from_data({"exercise": 3, "duration_seconds": 999, "bot_count": 0})
	_expect(loaded.bot_count == 3 and loaded.duration_seconds == 300, "Exercise parameters are normalized and bounded")
	print("Arena training exercises: %d passed, %d failed." % [_checks - _failures, _failures])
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
