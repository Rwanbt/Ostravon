extends SceneTree
## Scripted player inputs on a real arena; 180 simulated seconds at fixed 60 Hz.
## Run with isolated user data. Wall clock and navigation timings are measured,
## not a render FPS benchmark. No player or bot is moved by teleport in the loop.
const ARENA := preload("res://labs/arena_lab/arena_training_lab.tscn")
const TICKS := 10800
const SEED := 824

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	seed(SEED)
	var arena := ARENA.instantiate() as ArenaLab
	root.add_child(arena)
	await _frames(20)
	var session := arena.training
	var config := ArenaTrainingConfig.new()
	config.bot_count = 3
	config.difficulty = 4
	config.projectiles = true
	config.arsenal = ArenaTrainingConfig.Arsenal.RANDOM
	session.seed_value = SEED
	session.request_config(config)
	session.pause_menu.resume()
	await _frames(30)
	var navigation := session._navigation
	navigation.profiling_enabled = true
	navigation.reset_profile()
	var player := session.player
	var input := player.get_node("LocalInput") as LocalFpsInput
	input.set_physics_process(false)
	session.player_state.revived.connect(func(_state: ArenaDuelState): input.set_physics_process(false))
	var weapon := player.get_node("GunplayWeapon") as GunplayWeapon
	weapon.select_weapon(GunplayWeapon.Slot.SMG)
	var samples: Array[Dictionary] = []
	for bot: BotController in session.bots:
		samples.append({"last": bot.body.global_position, "distance": bot.distance_traveled,
			"life": bot.combat.life, "stall": 0.0, "max_stall": 0.0, "active_samples": 0,
			"shots": 0, "last_shots": bot.weapon.shots})
	var out_of_bounds := false
	var started := Time.get_ticks_usec()
	var initial_elapsed := session.stats.elapsed
	var yaw := 0.0
	for tick in TICKS:
		await physics_frame
		if tick % 60 == 0:
			# A repeatable input pattern exercises actual acceleration, turns,
			# sprint, jumps, firing, reload and natural respawns.
			var second := tick / 60
			yaw = float(second % 8) * PI * 0.25
			player.set_network_intent(Vector2(0, -1), yaw, 0.0, second % 4 < 2,
				false, false, second % 7 == 0)
			if second % 5 == 0:
				weapon.request_reload()
			for i in session.bots.size():
				var bot := session.bots[i]
				var data := samples[i]
				var position := bot.body.global_position
				out_of_bounds = out_of_bounds or not position.is_finite() or absf(position.x) > 20.0 or absf(position.z) > 15.0 or position.y < -1.0
				var same_life: bool = bot.combat.life == int(data.life)
				var active_route := bot.combat.health > 0.0 and (bot.traversal.active() or bot._has_destination)
				if active_route and same_life:
					data.active_samples += 1
				if active_route and same_life and position.distance_to(data.last) < 0.15:
					data.stall += 1.0
					data.max_stall = maxf(data.max_stall, data.stall)
				else:
					data.stall = 0.0
				data.last = position
				data.life = bot.combat.life
				data.shots += maxi(0, bot.weapon.shots - int(data.last_shots))
				data.last_shots = bot.weapon.shots
		if tick % 12 == 0 and session.player_state.health > 0.0 and weapon.reload_remaining <= 0.0:
			weapon.set_trigger(true)
			weapon.set_trigger(false)
		if tick % 1800 == 0 and tick > 0:
			print("ENDURANCE checkpoint %ds, deaths=%d, damage received=%.1f" % [tick / 60, session.stats.deaths, session.stats.damage_received])
	player.set_move_intent(Vector2.ZERO, false, false)
	weapon.cancel_input()
	var simulated := session.stats.elapsed - initial_elapsed
	var wall := float(Time.get_ticks_usec() - started) / 1000000.0
	var total_shots := 0
	for i in session.bots.size():
		var bot := session.bots[i]
		var data := samples[i]
		total_shots += int(data.shots)
		print("ENDURANCE %s max_route_stall=%.1fs active_samples=%d %s" % [
			bot.body.name, data.max_stall, data.active_samples, bot.diagnostics()])
		_expect(bot.distance_traveled - float(data.distance) > 20.0, "%s moves over the session" % bot.body.name)
		_expect(float(data.max_stall) < 10.0, "%s does not stay blocked on a route for 10s" % bot.body.name)
	var profile := navigation.profile_snapshot()
	print("ENDURANCE elapsed=%.3fs wall=%.3fs shots=%d deaths=%d player_shots=%d" % [
		simulated, wall, total_shots, session.stats.deaths, session.stats.shots])
	print("ENDURANCE navigation ", JSON.stringify(profile))
	_expect(absf(simulated - 180.0) < 0.1, "180 simulated seconds complete")
	_expect(not out_of_bounds, "All bots remain inside arena bounds")
	_expect(total_shots > 0 and session.stats.damage_received > 0.0, "Actual combat occurred")
	_expect(int(profile.cache.path_entries) <= BotNavigation.MAX_CACHED_PATHS, "Path cache is bounded")
	_expect(int(profile.cache.shortcut_entries) <= BotNavigation.MAX_CACHED_SHORTCUTS, "Shortcut cache is bounded")
	print("Arena AI endurance: %d passed, %d failed." % [_checks - _failures, _failures])
	navigation.profiling_enabled = false
	arena.queue_free()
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
