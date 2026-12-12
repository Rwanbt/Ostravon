extends SceneTree
## Real local training scene; no synthetic frame clock or forced combat outcomes.
const ARENA := preload("res://labs/arena_lab/arena_training_lab.tscn")
const SIZE := Vector2i(1280, 720)
const HZ := 60
const WARMUP := 60
const MAX_FRAMES := 100000
var _mode := ""
var _output := ""
var _seconds := 12
var _seed := 42027
var _recording := false
var _tick := 0
var _start_us := 0
var _previous_us := 0
var _intervals := PackedFloat64Array()
var _frame_ticks := PackedInt32Array()
var _actors: Dictionary = {}
var _focus_lost := false
var _size_changed := false
var _overflow := false
var _capture_size := Vector2i.ZERO
var _arena: ArenaLab
var _owned_connections: Array[Dictionary] = []
var _finishing := false


func _initialize() -> void:
	_run.call_deferred()


func _fail(reason: String) -> void:
	push_error(reason)
	_finish.call_deferred(1)


func _connect_owned(source: Signal, callback: Callable) -> void:
	source.connect(callback)
	_owned_connections.append({"signal":source, "callback":callback})


func _disconnect_owned() -> void:
	for connection: Dictionary in _owned_connections:
		var source: Signal = connection["signal"]
		var callback: Callable = connection["callback"]
		if not source.is_null() and is_instance_valid(source.get_object()) and source.is_connected(callback):
			source.disconnect(callback)
	_owned_connections.clear()


## Run outside the measurement and after _run returns, releasing its local refs.
func _finish(exit_code: int) -> void:
	if _finishing:
		return
	_finishing = true
	_recording = false
	if process_frame.is_connected(_record_frame):
		process_frame.disconnect(_record_frame)
	if root.focus_exited.is_connected(_lost_focus):
		root.focus_exited.disconnect(_lost_focus)
	if root.size_changed.is_connected(_changed_size):
		root.size_changed.disconnect(_changed_size)
	_disconnect_owned()
	if is_instance_valid(_arena):
		# Freeze the complete subtree, including bots and projectile processing.
		# ArenaTrainingSession._exit_tree already clears coordinator/bot references.
		_arena.process_mode = Node.PROCESS_MODE_DISABLED
		if is_instance_valid(_arena.training):
			_arena.training.set_physics_process(false)
			var player := _arena.training.player
			if is_instance_valid(player):
				player.set_move_intent(Vector2.ZERO, false, false)
				var weapon := player.get_node_or_null("GunplayWeapon") as GunplayWeapon
				if weapon != null:
					weapon.cancel_input()
		if not _arena.set_candidate_materials_enabled(false) or _arena.candidate_materials_report()["enabled"]:
			push_error("Candidate material restoration failed during teardown")
			exit_code = 1
		_arena.queue_free()
		# Allow queued deletion, exit_tree cleanup and renderer resource retirement.
		for i in 4:
			await process_frame
		if is_instance_valid(_arena):
			push_error("Arena survived deferred teardown")
			exit_code = 1
		_arena = null
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			await process_frame
		print("TRAINING MATERIAL teardown complete")
	quit(exit_code)


func _parse() -> bool:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			_mode = arg.trim_prefix("--mode=")
		elif arg.begins_with("--output="):
			_output = arg.trim_prefix("--output=")
		elif arg.begins_with("--seconds="):
			var value := arg.trim_prefix("--seconds=")
			if not value.is_valid_int():
				return false
			_seconds = int(value)
		elif arg.begins_with("--seed="):
			var value := arg.trim_prefix("--seed=")
			if not value.is_valid_int():
				return false
			_seed = int(value)
		else:
			return false
	_output = _output.trim_prefix("res://")
	if RegEx.create_from_string("^[.]godot/material-gameplay-review/[a-zA-Z0-9_-]+$").search(_output) == null:
		return false
	_output = "res://" + _output
	for arg: String in OS.get_cmdline_args():
		if arg.begins_with("--fixed-fps") or arg == "--disable-render-loop":
			return false
	return _mode in ["baseline","candidate"] and _seconds >= 10 and _seconds <= 15 and _seed >= 0 \
		and not OS.get_environment("XDG_DATA_HOME").is_empty() \
		and DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus" \
		and RenderingServer.get_video_adapter_type() != RenderingDevice.DEVICE_TYPE_CPU \
		and Engine.physics_ticks_per_second == HZ and Engine.time_scale == 1.0


func _physics_frames(count: int) -> void:
	for i in count:
		await physics_frame


func _disable_input(controls: LocalFpsInput, weapon_input: GunplayWeaponInput) -> void:
	controls.set_physics_process(false)
	controls.set_process_unhandled_input(false)
	weapon_input.set_physics_process(false)
	weapon_input.set_process_unhandled_input(false)


func _connect_actor(actor: String, state: ArenaDuelState, weapon: GunplayWeapon) -> void:
	_actors[actor] = {"shots":0,"deaths":0,"respawns":0}
	_connect_owned(weapon.fired, func(_result: Dictionary): _count(actor, "shots"))
	_connect_owned(state.died, func(_state: ArenaDuelState): _count(actor, "deaths"))
	_connect_owned(state.revived, func(_state: ArenaDuelState): _count(actor, "respawns"))


func _count(actor: String, key: String) -> void:
	if _recording:
		_actors[actor][key] += 1


func _drive(session: ArenaTrainingSession, weapon: GunplayWeapon, tick: int) -> void:
	if session.player_state.health <= 0.0:
		return
	var second := tick / HZ
	var direction := Vector2.UP if second % 4 < 2 else Vector2.RIGHT
	var yaw := float(second % 8) * PI * 0.25 + sin(float(tick) / HZ * 1.3) * 0.15
	session.player.set_network_intent(direction, yaw, 0.0, second % 6 < 2, false, false, tick % (HZ * 7) == 0)
	weapon.aim_requested = second % 4 >= 2
	if tick % (HZ * 5) == 0:
		weapon.request_reload()
	if tick % 12 == 0 and weapon.reload_remaining <= 0.0:
		weapon.set_trigger(true)
		weapon.set_trigger(false)


func _record_frame() -> void:
	if _intervals.size() >= MAX_FRAMES:
		_overflow = true
		return
	var now := Time.get_ticks_usec()
	_intervals.append(float(now - _previous_us) / 1000.0)
	_frame_ticks.append(_tick)
	_previous_us = now


func _lost_focus() -> void:
	_focus_lost = true


func _changed_size() -> void:
	_size_changed = true


func _summary() -> Dictionary:
	var sorted := _intervals.duplicate()
	sorted.sort()
	if sorted.is_empty():
		return {}
	var result := {"frames":sorted.size(),"max_ms":sorted[-1]}
	for q: float in [0.5, 0.95, 0.99]:
		result["p%d_ms" % roundi(q*100.0)] = sorted[ceili(q*sorted.size())-1]
	return result


func _capture(name: String) -> Dictionary:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := _output.path_join(name + ".png")
	if image == null or image.is_empty():
		return {}
	if name == "start":
		_capture_size = image.get_size()
	if image.get_size() != _capture_size or image.save_png(path) != OK:
		return {}
	return {"file":name+".png","sha256":FileAccess.get_sha256(path)}


func _run() -> void:
	if not _parse():
		_fail("Expected real local Forward+ 60Hz, isolated XDG_DATA_HOME, --mode=baseline|candidate --output=.godot/material-gameplay-review/<fresh>")
		return
	var parent := DirAccess.open(_output.get_base_dir())
	if parent == null or parent.is_link(_output.get_file()) or parent.dir_exists(_output.get_file()) \
			or parent.file_exists(_output.get_file()) or parent.make_dir(_output.get_file()) != OK:
		_fail("Expected fresh output directory")
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(SIZE)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	seed(_seed)
	var arena := ARENA.instantiate() as ArenaLab
	_arena = arena
	root.add_child(arena)
	var requested := _mode == "candidate"
	if not arena.set_candidate_materials_enabled(requested):
		_fail(str(arena.candidate_materials_report()))
		return
	var material_report := arena.candidate_materials_report()
	if material_report["enabled"] != requested or (requested and (material_report["mapped_surface_count"] != 34 or material_report["material_count"] != 6)):
		_fail("Unexpected material activation state")
		return
	var session := arena.training
	var config := ArenaTrainingConfig.new()
	config.bot_count = 3
	config.difficulty = 4
	config.projectiles = true
	config.protection_time = 1.0
	session.seed_value = _seed
	await _physics_frames(25)
	session.request_config(config)
	session.pause_menu.resume()
	await _physics_frames(2)
	if session.bots.size() != 3 or session.player_state == null:
		_fail("Training did not start with three bots")
		return
	var player := session.player
	var weapon := player.get_node("GunplayWeapon") as GunplayWeapon
	var presentation := player.get_node("Presentation") as FpsPresentation
	var controls := player.get_node("LocalInput") as LocalFpsInput
	var weapon_input := weapon.get_node("Input") as GunplayWeaponInput
	_disable_input(controls, weapon_input)
	_connect_owned(session.player_state.revived, func(_state: ArenaDuelState): _disable_input(controls, weapon_input))
	_connect_actor("player", session.player_state, weapon)
	for bot: BotController in session.bots:
		_connect_actor(String(bot.body.name), bot.combat, bot.weapon)
	weapon.spread_random.seed = _seed
	session.set_ai_debug(false)
	presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	weapon.select_weapon(GunplayWeapon.Slot.SMG)
	await _physics_frames(WARMUP)
	# Preferences may apply their default resolution during scene initialization.
	DisplayServer.window_set_size(SIZE)
	await _physics_frames(12)
	await process_frame
	_capture_size = Vector2i(root.get_texture().get_size())
	if root.size != SIZE or _capture_size.x < 1 or _capture_size.y < 1:
		_fail("Requested resolution unavailable: %s / %s" % [root.size,root.get_texture().get_size()])
		return
	# Capture outside timed interval; this is a live scene, not a frozen replay.
	var captures: Array[Dictionary] = []
	var start_capture := await _capture("start")
	if start_capture.is_empty():
		_fail("Initial capture failed")
		return
	captures.append(start_capture)
	var elapsed_before := session.stats.elapsed
	var player_distance_before := session.stats.distance_traveled
	var player_shots_before := session.stats.shots
	var bot_before := {}
	for bot: BotController in session.bots:
		bot_before[String(bot.body.name)] = bot.distance_traveled
	_start_us = Time.get_ticks_usec()
	_previous_us = _start_us
	var drawn_before := Engine.get_frames_drawn()
	var physics_before := Engine.get_physics_frames()
	process_frame.connect(_record_frame)
	root.focus_exited.connect(_lost_focus)
	root.size_changed.connect(_changed_size)
	_recording = true
	var target_ticks := _seconds * HZ
	for tick in target_ticks:
		await physics_frame
		if _overflow or Time.get_ticks_usec()-_start_us > 20000000:
			break
		_tick = tick + 1
		_drive(session, weapon, tick)
	await process_frame
	_recording = false
	process_frame.disconnect(_record_frame)
	root.focus_exited.disconnect(_lost_focus)
	root.size_changed.disconnect(_changed_size)
	var wall_seconds := float(_previous_us-_start_us)/1000000.0
	var physics_ticks := Engine.get_physics_frames()-physics_before
	var drawn_frames := Engine.get_frames_drawn()-drawn_before
	var simulated := session.stats.elapsed-elapsed_before
	var player_distance := session.stats.distance_traveled-player_distance_before
	var player_shots := session.stats.shots-player_shots_before
	var bots: Array[Dictionary] = []
	var bot_shots := 0
	var active_bots := 0
	for bot: BotController in session.bots:
		var actor := String(bot.body.name)
		var distance := bot.distance_traveled-float(bot_before[actor])
		bot_shots += int(_actors[actor]["shots"])
		active_bots += int(distance > 0.1)
		bots.append({"actor":actor,"distance_m":distance,"events":_actors[actor].duplicate()})
	player.set_move_intent(Vector2.ZERO, false, false)
	weapon.cancel_input()
	var stats := _summary()
	var valid: bool = _tick == target_ticks and absf(simulated-_seconds) < 0.15 and wall_seconds <= 20.0 \
		and not _overflow and not _size_changed and root.size == SIZE \
		and drawn_frames > 0 and not stats.is_empty() and player_distance > 0.1 and player_shots > 0 \
		and active_bots == 3 and bot_shots > 0 and arena.candidate_materials_report()["enabled"] == requested
	var end_capture := await _capture("end")
	if end_capture.is_empty():
		_fail("Final capture failed")
		return
	captures.append(end_capture)
	var csv := FileAccess.open(_output.path_join("frames.csv"), FileAccess.WRITE)
	if csv == null:
		_fail("Cannot write frame CSV")
		return
	csv.store_line("frame,scenario_tick,interval_ms")
	for i in _intervals.size():
		csv.store_line("%d,%d,%.6f" % [i,_frame_ticks[i],_intervals[i]])
	csv.close()
	var report := {"completed":valid,"mode":_mode,"seed":_seed,"config":config.to_data(),
		"scene":ARENA.resource_path,"adapter":RenderingServer.get_video_adapter_name(),
		"renderer":RenderingServer.get_current_rendering_method(),"resolution":[_capture_size.x,_capture_size.y],"logical_window_size":[SIZE.x,SIZE.y],
		"physics_hz":HZ,"warmup_ticks":WARMUP,"target_ticks":target_ticks,"scenario_ticks":_tick,
		"engine_physics_ticks":physics_ticks,"wall_seconds":wall_seconds,"sim_seconds":simulated,
		"drawn_frames":drawn_frames,"frame_statistics":stats,"focus_at_end":root.has_focus(),"focus_lost":_focus_lost,"size_changed":_size_changed,
		"player_distance_m":player_distance,"player_shots":player_shots,"actor_events":_actors,
		"bots":bots,"bot_shots":bot_shots,"active_bots":active_bots,"material_review":material_report,
		"captures":captures,"qualification":"Live solo training, actual 3 bots, physics and projectile combat. Monotonic process-frame intervals, not exclusive GPU time. Seed/input schedule fixed, not a deterministic replay; outcomes may diverge. Respawns observed, not forced. Captures outside measurement. Window focus is reported, not required; background scheduling may affect intervals."}
	var file := FileAccess.open(_output.path_join("report.json"),FileAccess.WRITE)
	if file == null:
		_fail("Cannot write report")
		return
	file.store_string(JSON.stringify(report,"\t")+"\n")
	file.close()
	print("TRAINING MATERIAL ",_mode," valid=",valid," ",stats," bot_shots=",bot_shots)
	_finish.call_deferred(0 if valid else 1)
