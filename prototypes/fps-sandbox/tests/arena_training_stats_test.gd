extends SceneTree
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_stats()
	_check_history()
	print("Arena training statistics: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_stats() -> void:
	var stats := ArenaTrainingStats.new()
	_expect(stats.summary().contains("K/D —") and stats.summary().contains("Précision —"),
		"Undefined ratios are displayed without artificial denominators")
	stats.record_attack({"weapon_slot": 0, "damage": 20.0, "zone": &"head"}, true, 1)
	stats.record_attack({"weapon_slot": 1, "blocked": true}, true, 1)
	stats.record_attack({"weapon_slot": 2, "kind": &"launched", "projectile_id": 41}, true, 1)
	stats.record_attack({"weapon_slot": 0, "damage": 30.0, "killed": true}, true, 1)
	stats.record_impact({"projectile_id": 41, "damage": 50.0, "zone": &"head", "killed": true}, true, 1)
	stats.record_impact({"projectile_id": 41, "damage": 50.0, "zone": &"head", "killed": true}, true, 1)
	_expect(stats.shots == 4 and stats.hits == 3 and stats.head_hits == 2 and stats.kills == 2,
		"Hitscan and asynchronous results counted once")
	_expect(stats.weapon_stats[2].hits == 1 and stats.weapon_stats[2].kills == 1 and stats.weapon_stats[0].hits == 2,
		"Delayed projectile is attributed to its launch weapon, not the current weapon")
	_expect(is_equal_approx(stats.accuracy(), 75.0) and is_equal_approx(stats.headshot_rate(), 200.0 / 3.0),
		"Accuracy and headshot share use real denominators")
	stats.record_attack({"melee": true, "damage": 10.0, "killed": true}, true, 1)
	_expect(stats.melee_hits == 1 and stats.melee_kills == 1 and stats.shots == 4 and stats.hits == 3 and stats.kills == 3,
		"Melee damage and kills do not inflate firearm accuracy")
	stats.record_impact({"damage": 10.0, "target": 2}, false, 1)
	stats.record_impact({"damage": 15.0, "target": 1}, false, 1)
	_expect(stats.damage_received == 15.0 and stats.damage_dealt == 110.0,
		"Only received player damage is counted")
	stats.sample_motion(Vector3(3, 10, 4), 2.0)
	_expect(is_equal_approx(stats.distance_traveled, 10.0) and stats.moving_seconds == 2.0,
		"Horizontal movement is measured without vertical inflation")
	stats.elapsed = 12.0
	stats.record_attack({"weapon_slot": 0, "kind": &"launched", "projectile_id": 42}, true, 1)
	stats.record_death()
	stats.record_death()
	stats.record_impact({"projectile_id": 42, "damage": 40.0}, true, 1)
	_expect(stats.deaths == 1 and stats.best_streak == 3 and stats.streak == 0 and stats.unresolved_projectiles == 1,
		"Death resets streak and abandons in-flight projectiles")
	_expect(stats.hits == 3 and stats.survival_mean() == 12.0,
		"Old-life impact cannot change accuracy or survival")
	stats.elapsed = 15.0
	stats.record_revive()
	stats.elapsed = 30.0
	stats.finish()
	stats.record_attack({"damage": 100.0}, true, 1)
	stats.sample_motion(Vector3(10, 0, 0), 1.0)
	_expect(stats.shots == 5 and stats.distance_traveled == 10.0 and stats.survival_best() == 15.0,
		"Finished report is sealed and best survival includes active life")
	_expect(stats.damage_per_minute() == 220.0, "Damage per minute uses full exercise time")


func _check_history() -> void:
	var cfg := ArenaTrainingConfig.new()
	cfg.exercise = ArenaTrainingConfig.Exercise.DUEL
	cfg.duration_seconds = 30
	cfg.normalize()
	var signature := ArenaTrainingHistory.fingerprint(cfg, {"a": 1.0, "b": 2.0})
	_expect(signature == ArenaTrainingHistory.fingerprint(cfg, {"b": 2.0, "a": 1.0}),
		"Signature is stable for equivalent calibrated rules")
	var different := ArenaTrainingHistory.fingerprint(cfg, {"a": 1.1, "b": 2.0})
	_expect(signature != different, "Different calibration does not compare")
	var stats := ArenaTrainingStats.new()
	stats.elapsed = 29.0
	stats.finish()
	_expect(ArenaTrainingHistory.archive(signature, stats, cfg) == ERR_INVALID_PARAMETER,
		"Incomplete exercise is not archived")
	stats.elapsed = 30.0
	_expect(ArenaTrainingHistory.archive(signature, stats, cfg) == OK, "Complete result persists locally")
	var old := ArenaTrainingHistory.previous(signature)
	_expect(not old.is_empty() and float(old.metrics.elapsed) == 30.0 and ArenaTrainingHistory.previous(different).is_empty(),
		"Only matching history entry is returned")
	var next := ArenaTrainingStats.new()
	next.record_attack({"weapon_slot": 0, "damage": 20.0}, true, 1)
	next.elapsed = 30.0
	next.finish()
	_expect(ArenaTrainingHistory.comparison(next, old).contains("précision —"),
		"Comparison does not invent precision when previous session has no shots")
	for i in 45:
		if ArenaTrainingHistory.archive(signature, next, cfg) != OK:
			_expect(false, "All bounded history writes succeed")
			break
	_expect(ArenaTrainingHistory.entries().size() == ArenaTrainingHistory.LIMIT, "History is bounded")
	_expect(int(ArenaTrainingHistory.previous(signature).metrics.shots) == 1, "Newest comparable result wins")
	var saved := ArenaTrainingHistory.previous(signature)
	_expect(int(saved.metrics.weapons["0"].shots) == 1, "History preserves per-weapon metrics")
	var file := FileAccess.open(ArenaTrainingHistory.PATH, FileAccess.WRITE)
	file.store_string('{"version":999,"sessions":[]}')
	file.close()
	_expect(ArenaTrainingHistory.archive(signature, next, cfg) == ERR_FILE_CORRUPT,
		"Unsupported future history is preserved")
	_expect(FileAccess.get_file_as_string(ArenaTrainingHistory.PATH).contains('"version":999'),
		"Failed archive leaves future history unchanged")


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
