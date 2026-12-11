class_name ArenaTrainingSession
extends Node

const PLAYER_SCENE := preload("res://player/fps_player.tscn")
const MAX_HEALTH := 100.0
const PLAYER_ID := 1
const BOT_FALLBACKS := [Vector3(16.8, 0.05, 5), Vector3(12, 0.05, -12),
	Vector3(-12, 0.05, 12)]

var config := ArenaTrainingConfig.new()
var stats := ArenaTrainingStats.new()
var player: FpsController
var player_state: ArenaDuelState
var bots: Array[BotController] = []
var seed_value := -1
var pause_menu: PauseMenu
var calibration: FpsSettingsPanel
var hud: PlayerHud

var _arena: Node3D
var _initial_spawn: Transform3D
var _pending_config: ArenaTrainingConfig
var _random := RandomNumberGenerator.new()
var _spawns := ArenaRespawnManager.new()
var _navigation := BotNavigation.new()
var _coordinator: SquadCoordinator
var _paused := false
var _round_timer := -1.0
var _round_reset: Array[ArenaDuelState] = []
var _started := false
var _fresh_reset: Array[ArenaDuelState] = []
var _reset_retry := 0.0
var ai_profile := BotDifficulty.from_level(1)
var _footsteps: LabFootsteps
var ai_debug: ArenaAiDebug
var completed := false
var _rules_signature := ""
var _comparison_valid := true
var _completion_report := ""
var _history_error := OK


func setup(arena: Node3D, local_player: FpsController, spawn: Transform3D,
		player_hud: PlayerHud, pause: PauseMenu, panel: FpsSettingsPanel) -> void:
	_arena = arena
	player = local_player
	_initial_spawn = spawn
	hud = player_hud
	pause_menu = pause
	calibration = panel
	process_physics_priority = -30
	if seed_value >= 0:
		_random.seed = seed_value
	else:
		_random.randomize()
	_spawns.random.seed = _random.randi()
	_coordinator = SquadCoordinator.new()
	_coordinator.name = "SquadCoordinator"
	add_child(_coordinator)
	ai_debug = ArenaAiDebug.new()
	ai_debug.name = "ArenaAiDebug"
	add_child(ai_debug)
	ai_debug.setup(self)
	_footsteps = LabFootsteps.new()
	_footsteps.name = "TrainingFootsteps"
	player.add_child(_footsteps)
	_footsteps.stepped.connect(_on_player_step)
	var weapon := _player_weapon()
	weapon.fired.connect(_on_player_fire)
	weapon.reloading.connect(func(_duration: float): _notify_bots(player.global_position + Vector3.UP, 8.0))


func request_config(value: ArenaTrainingConfig) -> void:
	_pending_config = ArenaTrainingConfig.from_data(value.to_data())


func set_ai_debug(enabled: bool) -> void:
	if is_instance_valid(ai_debug):
		ai_debug.set_enabled(enabled)


func set_navigation_profiling(enabled: bool) -> void:
	if enabled and not _navigation.profiling_enabled:
		_navigation.reset_profile()
	_navigation.profiling_enabled = enabled


func navigation_profiling_enabled() -> bool:
	return _navigation.profiling_enabled


func navigation_diagnostics() -> String:
	var data := _navigation.profile_snapshot()
	var ticks: Dictionary = data.active_ticks
	if int(ticks.calls) == 0:
		return "Aucun échantillon de navigation. Reprendre le jeu pour mesurer."
	var cache: Dictionary = data.cache
	return ("Navigation : %d requêtes physiques · p95 %.2f ms / pic %.2f ms par tick actif\n" +
		"Cache : %d succès / %d demandes · %d trajets stockés") % [
		data.queries, float(ticks.p95_us) / 1000.0, float(ticks.max_us) / 1000.0,
		cache.path_hits, int(cache.path_hits) + int(cache.path_misses), cache.path_entries]


func ai_diagnostics() -> String:
	var rows := PackedStringArray()
	for bot: BotController in bots:
		rows.append("%s · %s" % [bot.body.name, bot.diagnostics()])
	return "\n".join(rows) if not rows.is_empty() else "Aucun bot actif."


func report() -> String:
	if not _started or config.bot_count == 0:
		return ""
	var heading: String = ArenaTrainingConfig.EXERCISE_LABELS[config.exercise]
	if completed:
		heading += " · TERMINÉ"
	elif config.timed():
		heading += " · %d s restantes" % ceili(remaining_seconds())
	var lines := [heading, stats.summary()]
	var weapons := stats.weapon_summary()
	if not weapons.is_empty():
		lines.append(weapons)
	if not _completion_report.is_empty():
		lines.append(_completion_report)
	return "\n".join(lines)


func results_snapshot() -> Dictionary:
	if not _started or config.bot_count == 0:
		return {}
	return {"metrics": stats.snapshot(), "completed": completed,
		"comparison": _completion_report, "wins": stats.wins, "losses": stats.losses,
		"remaining_seconds": remaining_seconds(), "pending": stats.pending_projectile_count()}


func remaining_seconds() -> float:
	return maxf(0.0, float(config.duration_seconds) - stats.elapsed) if config.timed() else 0.0


func can_resume() -> bool:
	return not completed or _pending_config != null


func _refresh_training_notice() -> void:
	if not config.timed():
		hud.training_notice = ""
		return
	var seconds := ceili(remaining_seconds())
	hud.training_notice = "Exercice terminé" if completed else "%s · %02d:%02d" % [
		ArenaTrainingConfig.EXERCISE_LABELS[config.exercise], seconds / 60, seconds % 60]


func _calibration_signature() -> String:
	var calibration_values := {"ai": ai_profile.to_data(), "movement": {}, "weapons": [],
		"infinite_ammo": _player_weapon().infinite_ammo}
	var movement: Dictionary = calibration_values.movement
	for spec: Dictionary in FpsSettingsPanel.MOVEMENT_ROWS + FpsSettingsPanel.MOBILITY_ROWS:
		var key: StringName = spec.key
		match spec.target:
			&"player": movement[String(key)] = player.get(key)
			&"stamina": movement[String(key)] = player.stamina.get(key)
			&"lean": movement[String(key)] = player.lean.get(key)
	for slot in 3:
		var definition := _player_weapon().config_for(slot as GunplayWeapon.Slot)
		if definition == null:
			continue
		var values := {}
		for spec: Dictionary in GunplayTuning.ROWS:
			if spec.target == &"gunplay":
				values[String(spec.key)] = definition.get(spec.key)
		var projectile := definition.projectile_profile
		for key: String in ["initial_speed", "gravity", "damping", "maximum_distance", "maximum_age"]:
			values["projectile_" + key] = projectile.get(key)
		calibration_values.weapons.append(values)
	return ArenaTrainingHistory.fingerprint(config, calibration_values)


func _check_comparability() -> void:
	if config.timed() and not _rules_signature.is_empty() and _comparison_valid:
		_comparison_valid = _rules_signature == _calibration_signature()


func _finish_exercise() -> void:
	if completed:
		return
	stats.elapsed = float(config.duration_seconds)
	_check_comparability()
	stats.finish()
	completed = true
	_player_weapon().cancel_input()
	_player_weapon().projectile_manager.clear()
	for bot: BotController in bots:
		bot.weapon.cancel_input()
		bot.weapon.projectile_manager.clear()
	if _comparison_valid and not _rules_signature.is_empty():
		var previous := ArenaTrainingHistory.previous(_rules_signature)
		_completion_report = ArenaTrainingHistory.comparison(stats, previous)
		_history_error = ArenaTrainingHistory.archive(_rules_signature, stats, config)
		if _history_error != OK:
			_completion_report += "\nImpossible d’enregistrer ce résultat localement."
		else:
			_completion_report += "\nRésultat enregistré localement."
	else:
		_completion_report = "Réglages modifiés en cours d’exercice : résultat non comparé et non archivé."
	_refresh_training_notice()
	_apply_actor_processing()
	pause_menu.open_training.call_deferred()


func _physics_process(delta: float) -> void:
	if _pending_config != null:
		var requested := _pending_config
		_pending_config = null
		_start(requested)
	if not _started:
		return
	var menu_open := is_instance_valid(pause_menu) and pause_menu.is_open()
	var calibration_open := is_instance_valid(calibration) and calibration.is_open()
	_set_paused(menu_open or calibration_open)
	if _paused or completed:
		return
	if not _fresh_reset.is_empty():
		_tick_fresh_reset(delta)
		return
	if config.timed():
		if _rules_signature.is_empty():
			_rules_signature = _calibration_signature()
		if remaining_seconds() <= 0.00001:
			_finish_exercise()
			return
	stats.elapsed += delta
	if config.timed():
		stats.elapsed = minf(stats.elapsed, float(config.duration_seconds))
		_refresh_training_notice()
	if player_state.health > 0.0 and _round_timer < 0.0 and _round_reset.is_empty():
		stats.sample_motion(player.get_real_velocity(), delta)
	if _round_timer >= 0.0 or not _round_reset.is_empty():
		_tick_round(delta)
	else:
		_ensure_bot_ammunition()


func _start(value: ArenaTrainingConfig) -> void:
	_clear_bots()
	_set_paused(false)
	config = value
	config.normalize()
	stats = ArenaTrainingStats.new()
	completed = false
	_rules_signature = ""
	_comparison_valid = true
	_completion_report = ""
	_history_error = OK
	_refresh_training_notice()
	_round_timer = -1.0
	_round_reset.clear()
	_fresh_reset.clear()
	_reset_retry = 0.0
	if seed_value >= 0:
		_random.seed = seed_value
	_spawns = ArenaRespawnManager.new()
	_spawns.random.seed = _random.randi()
	ai_profile = BotDifficulty.load_profile(config.difficulty)
	_coordinator.enabled = config.squad_coordination
	if player_state == null:
		player_state = _create_state(player, _player_weapon(), PLAYER_ID, _initial_spawn)
		player_state.died.connect(_on_death)
		player_state.revived.connect(_on_revive)
		player_state.attack_committed.connect(func(result: Dictionary):
			stats.record_attack(result, true, PLAYER_ID))
		player_state.impact_committed.connect(func(result: Dictionary):
			stats.record_impact(result, true, PLAYER_ID))
		hud.duel = player_state
	player_state.enable_solo_projectiles(config.projectiles)
	_navigation.build(player)
	for index in config.bot_count:
		_create_bot(index)
	_coordinator.members.assign(bots)
	for bot: BotController in bots:
		bot.allies.assign(bots)
	_fresh_reset.append(player_state)
	for bot: BotController in bots:
		_fresh_reset.append(bot.combat)
	_tick_fresh_reset(0.0)
	_started = true
	_set_paused((is_instance_valid(pause_menu) and pause_menu.is_open())
		or (is_instance_valid(calibration) and calibration.is_open()))


func _create_state(body: FpsController, weapon: GunplayWeapon, id: int,
		spawn: Transform3D) -> ArenaDuelState:
	var state := ArenaDuelState.new()
	state.name = "CombatState"
	state.peer_id = id
	body.add_child(state)
	state.setup(body, weapon, spawn, true, _rules())
	state.configure_solo(_select_spawn, config.restore_ammo, _health_fraction(), not config.rounds)
	state.set_solo_team(1 if id == PLAYER_ID else 2)
	state.enable_solo_projectiles(config.projectiles)
	if id != PLAYER_ID:
		state.enable_protection_visual()
	return state


func _create_bot(index: int) -> void:
	var body := PLAYER_SCENE.instantiate() as FpsController
	body.name = "Bot%d" % (index + 1)
	var weapon := body.get_node("GunplayWeapon") as GunplayWeapon
	weapon.config = weapon.config.duplicate(true) as GunplayConfig
	weapon.arena_sniper = true
	var input := weapon.get_node("Input")
	weapon.remove_child(input)
	input.queue_free()
	(weapon.get_node("Visual") as GunplayWeaponVisual).observer = true
	body.collision_layer = 0
	var spawn := Transform3D(Basis.IDENTITY, BOT_FALLBACKS[index])
	body.transform = spawn
	_arena.add_child(body)
	body.set_spawn_transform(spawn)
	(body.get_node("Presentation") as FpsPresentation).configure_network(true, false)
	var footsteps := LabFootsteps.new()
	footsteps.name = "TrainingFootsteps"
	body.add_child(footsteps)
	var state := _create_state(body, weapon, index + 2, spawn)
	state.died.connect(_on_death)
	state.revived.connect(_on_revive)
	state.attack_committed.connect(func(result: Dictionary):
		stats.record_attack(result, false, PLAYER_ID))
	state.impact_committed.connect(func(result: Dictionary):
		stats.record_impact(result, false, PLAYER_ID))
	var bot := BotController.new()
	bot.name = "BotController"
	bot.setup(body, weapon, state, player_state, _navigation, config.difficulty, _random.randi())
	weapon.spread_random.seed = _random.randi()
	_sync_bot_calibration(bot)
	bot.profile = ai_profile
	bot.advanced_mobility = config.advanced_mobility
	bot.fire_enabled = config.exercise != ArenaTrainingConfig.Exercise.AIM
	bot.audio_perception = config.audio_perception
	body.add_child(bot)
	bots.append(bot)


func _sync_bot_calibration(bot: BotController) -> void:
	for spec: Dictionary in FpsSettingsPanel.MOVEMENT_ROWS + FpsSettingsPanel.MOBILITY_ROWS:
		var key: StringName = spec["key"]
		match spec["target"]:
			&"player": bot.body.set(key, player.get(key))
			&"stamina": bot.body.stamina.set(key, player.stamina.get(key))
			&"lean": bot.body.lean.set(key, player.lean.get(key))
	var source := _player_weapon()
	for slot in 3:
		var from := source.config_for(slot as GunplayWeapon.Slot)
		var to := bot.weapon.config_for(slot as GunplayWeapon.Slot)
		if from == null or to == null:
			continue
		to.projectile_profile = from.projectile_profile.duplicate(true)
		for spec: Dictionary in GunplayTuning.ROWS:
			if spec["target"] == &"gunplay":
				to.set(spec["key"], from.get(spec["key"]))


func _exit_tree() -> void:
	if is_instance_valid(_coordinator):
		_coordinator.members.clear()
	for bot: BotController in bots:
		if is_instance_valid(bot):
			bot.allies.clear()
	bots.clear()
	_round_reset.clear()
	_fresh_reset.clear()


func _clear_bots() -> void:
	if is_instance_valid(ai_debug):
		ai_debug.clear()
	_coordinator.members.clear()
	_coordinator.reset_engagement()
	for bot: BotController in bots:
		bot.allies.clear()
	for bot: BotController in bots:
		if is_instance_valid(bot):
			var body := bot.body
			_arena.remove_child(body)
			body.queue_free()
	bots.clear()


func _rules() -> Vector3:
	return Vector3(MAX_HEALTH, config.respawn_delay, config.protection_time)


func _health_fraction() -> float:
	return 1.0 if config.full_health else 0.5


func _player_weapon() -> GunplayWeapon:
	return player.get_node("GunplayWeapon") as GunplayWeapon


func _select_spawn(state: ArenaDuelState) -> Variant:
	if state == player_state and config.bot_count == 0:
		return _initial_spawn
	var enemies: Array[ArenaDuelState] = []
	var allies: Array[ArenaDuelState] = []
	if state != player_state and player_state != null:
		enemies.append(player_state)
	for bot: BotController in bots:
		if bot.combat == state:
			continue
		if state == player_state:
			enemies.append(bot.combat)
		else:
			allies.append(bot.combat)
	return _spawns.choose_spawn(state, enemies, config.safe_random_spawn, allies, _navigation.spawn_reachable)


func _choose_weapon(bot: BotController) -> void:
	var slot := GunplayWeapon.Slot.PISTOL
	match config.arsenal:
		ArenaTrainingConfig.Arsenal.RANDOM:
			slot = _random.randi_range(0, 2) as GunplayWeapon.Slot
		ArenaTrainingConfig.Arsenal.MIRROR:
			slot = _player_weapon().current_slot
		_:
			slot = (int(config.arsenal) - 1) as GunplayWeapon.Slot
	bot.weapon.select_weapon(slot)


func _on_death(state: ArenaDuelState) -> void:
	if state == player_state:
		stats.record_death()
		var controls := player.get_node("LocalInput") as LocalFpsInput
		controls.set_physics_process(false)
		controls.set_process_unhandled_input(false)
	else:
		state.get_body().hide()
	if not config.rounds or config.bot_count == 0 or _round_timer >= 0.0:
		return
	if player_state.health <= 0.0:
		stats.losses += 1
		_round_timer = config.respawn_delay
	elif _all_bots_dead():
		stats.wins += 1
		_round_timer = config.respawn_delay


func _on_revive(state: ArenaDuelState) -> void:
	if state == player_state:
		var controls := player.get_node("LocalInput") as LocalFpsInput
		controls.set_physics_process(true)
		controls.set_process_unhandled_input(true)
		stats.record_revive()
	else:
		state.get_body().show()
		for bot: BotController in bots:
			if bot.combat == state:
				_choose_weapon(bot)
				break


func _all_bots_dead() -> bool:
	for bot: BotController in bots:
		if bot.combat.health > 0.0:
			return false
	return not bots.is_empty()


func _tick_fresh_reset(delta: float) -> void:
	_reset_retry = maxf(0.0, _reset_retry - delta)
	if _reset_retry > 0.0:
		return
	while not _fresh_reset.is_empty():
		var state := _fresh_reset[0]
		if not state.reset_solo(_rules(), _select_spawn, config.restore_ammo,
				_health_fraction(), not config.rounds, state.get_initial_spawn()):
			_reset_retry = 0.15
			break
		_fresh_reset.pop_front()
	if config.bot_count == 0 and _fresh_reset.is_empty():
		player_state.protection_remaining = 0.0
	_apply_actor_processing()


func set_projectiles(enabled: bool) -> void:
	if config.projectiles != enabled and config.timed() and not _rules_signature.is_empty():
		_comparison_valid = false
	if not enabled:
		stats.discard_pending()
	config.projectiles = enabled
	if is_instance_valid(player_state):
		player_state.enable_solo_projectiles(enabled)
	for bot: BotController in bots:
		bot.combat.enable_solo_projectiles(enabled)


func set_ai_profile(value: BotDifficulty) -> void:
	ai_profile = value
	for bot: BotController in bots:
		bot.profile = value


func _tick_round(delta: float) -> void:
	if _round_timer >= 0.0:
		_apply_actor_processing()
		_round_timer = maxf(0.0, _round_timer - delta)
		if _round_timer > 0.0:
			return
		_round_timer = -1.0
		_round_reset = [player_state]
		for bot: BotController in bots:
			_round_reset.append(bot.combat)
	_reset_retry = maxf(0.0, _reset_retry - delta)
	if _reset_retry > 0.0:
		return
	while not _round_reset.is_empty():
		if not _round_reset[0].respawn_now():
			_reset_retry = 0.15
			break
		_round_reset.pop_front()
	_apply_actor_processing()


func _set_paused(value: bool) -> void:
	if _paused == value:
		return
	_paused = value
	if not value:
		_check_comparability()
		for bot: BotController in bots:
			_sync_bot_calibration(bot)
	_apply_actor_processing()


func _apply_actor_processing() -> void:
	var frozen := completed or _paused or _round_timer >= 0.0 or not _round_reset.is_empty() or not _fresh_reset.is_empty()
	var mode := Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT
	player.process_mode = mode
	_coordinator.process_mode = mode
	for bot: BotController in bots:
		bot.body.process_mode = mode


func _notify_bots(origin: Vector3, range_m: float) -> void:
	if player_state == null or player_state.health <= 0.0:
		return
	for bot: BotController in bots:
		bot.hear(origin, range_m)


func _on_player_step(_surface: StringName, posture: int) -> void:
	var range_m := 12.0 if posture == FpsController.State.SPRINTING else 6.0
	if posture == FpsController.State.CROUCHED:
		range_m = 3.0
	_notify_bots(player.global_position + Vector3.UP * 0.35, range_m)


func _on_player_fire(result: Dictionary) -> void:
	_notify_bots(player.global_position + Vector3.UP * 1.2, 5.0 if result.get("melee", false) else 34.0)


func _ensure_bot_ammunition() -> void:
	# Exhausted bots retain the same reload rules; they can switch to another
	# carried weapon instead of silently refilling ammunition mid-life.
	for bot: BotController in bots:
		if bot.combat.health <= 0.0 or bot.weapon.ammo.loaded > 0 or bot.weapon.ammo.reserve > 0:
			continue
		for slot in 3:
			var magazine := bot.weapon.ammo_for(slot as GunplayWeapon.Slot)
			if magazine.loaded > 0 or magazine.reserve > 0:
				bot.weapon.request_weapon(slot as GunplayWeapon.Slot)
				break
