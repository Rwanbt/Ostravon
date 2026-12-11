extends SceneTree
## Real Forward+ probe. Use a fresh XDG_DATA_HOME and close competing GPU workloads.
## godot --path . --rendering-method forward_plus --windowed --script res://tests/arena_ai_render_probe.gd -- --seconds=35 --size=1280x720 --output=user://render_probe
## Frame intervals measure main-loop cadence, not GPU execution or physics tick cost.
const ARENA := preload("res://labs/arena_lab/arena_training_lab.tscn")
const DEFAULT_SEED := 42027
const DEFAULT_SECONDS := 35
const MAX_FRAMES := 1000000
const MAX_EVENTS := 20000
const PEAK_COUNT := 10
const PEAK_CONTEXT_US := 100000

var _seconds := DEFAULT_SECONDS
var _seed := DEFAULT_SEED
var _size := Vector2i(1280, 720)
var _output := ""
var _reverse := false
var _tick := 0
var _started_us := 0
var _previous_us := 0
var _previous_physics := 0
var _previous_drawn := 0
var _recording := false
var _overflow := false
var _resolution_changed := false
var _focus_lost := false
var _timestamps := PackedInt64Array()
var _intervals := PackedFloat64Array()
var _physics_counts := PackedInt32Array()
var _draw_counts := PackedInt32Array()
var _events: Array[Dictionary] = []
var _first_shots: Dictionary = {}
const PIPELINE_NAMES := ["canvas", "mesh", "surface", "draw", "specialization"]
const PIPELINE_INFO := [
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]
var _pipeline_previous := PackedInt64Array()
var _pipeline_deltas := PackedInt64Array()
var _process_ms := PackedFloat64Array()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if OS.get_cmdline_user_args() == PackedStringArray(["--self-test"]):
		quit(0 if _self_test() else 1)
		return
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		push_error("RENDER_PROBE requires real Forward+ rendering.")
		quit(1)
		return
	if not _parse_options():
		quit(1)
		return
	if Engine.physics_ticks_per_second != 60 or Engine.time_scale != 1.0:
		push_error("RENDER_PROBE requires real-time 60 Hz physics.")
		quit(1)
		return
	if "--fixed-fps" in OS.get_cmdline_args() or "--disable-render-loop" in OS.get_cmdline_args():
		push_error("RENDER_PROBE cannot use a synthetic frame clock or a disabled render loop.")
		quit(1)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _physics_frames(30)
	var display := _display_snapshot()
	print("RENDER_PROBE effective display ", JSON.stringify(display))
	if not _display_matches_request(display):
		push_error("RENDER_PROBE requested size not applied: %s" % JSON.stringify(display))
		quit(1)
		return
	var config := ArenaTrainingConfig.new()
	config.bot_count = 3
	config.difficulty = 4
	config.projectiles = true
	config.protection_time = 1.0
	var blocks: Array[Dictionary] = []
	var order: Array[bool] = []
	order.append(false)
	order.append(true)
	if _reverse:
		order.reverse()
	for debug: bool in order:
		var result := await _run_condition(config, debug)
		blocks.append(result)
		if not bool(result.valid):
			break
	var valid := blocks.size() == 2 and bool(blocks[0].valid) and bool(blocks[1].valid)
	if valid:
		valid = blocks[0].display_start == blocks[1].display_start
	var report := {"version": 2, "valid": valid, "seed": _seed, "requested_seconds": _seconds,
		"physics_hz": Engine.physics_ticks_per_second, "config": config.to_data(),
		"measurement": "monotonic process_frame intervals; not GPU timings",
		"pipeline_measurement": "RenderingServer cumulative compilation counter differences between process_frame samples; -1 means counter decreased. Background specialization and delayed publication do not establish causality.",
		"process_measurement": "Performance.TIME_PROCESS converted to ms; engine-reported frame processing context, may lag, not exclusive CPU utilization.",
		"order": order, "warmup_ticks": 60,
		"limitations": "Fresh scenes share renderer caches; use --reverse in a separate run to assess order effects. Input schedule is fixed by physics tick, not frame rate. Combat may diverge due to live physics and presentation.",
		"renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"adapter": RenderingServer.get_video_adapter_name(), "conditions": blocks}
	if not _write_json(_output + "/summary.json", report):
		valid = false
	print("RENDER_PROBE complete valid=%s output=%s" % [valid, ProjectSettings.globalize_path(_output)])
	quit(0 if valid else 1)


func _parse_options() -> bool:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--seconds="):
			var value := argument.trim_prefix("--seconds=")
			if not value.is_valid_int() or int(value) < 30 or int(value) > 300:
				return _option_error("--seconds must be an integer from 30 to 300")
			_seconds = int(value)
		elif argument.begins_with("--seed="):
			var value := argument.trim_prefix("--seed=")
			if not value.is_valid_int() or int(value) < 0:
				return _option_error("--seed must be a nonnegative integer")
			_seed = int(value)
		elif argument.begins_with("--size="):
			var parts := argument.trim_prefix("--size=").split("x")
			if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
				return _option_error("--size must be WIDTHxHEIGHT")
			_size = Vector2i(int(parts[0]), int(parts[1]))
			if _size.x < 320 or _size.y < 240 or _size.x > 7680 or _size.y > 4320:
				return _option_error("--size outside supported probe range")
		elif argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
		elif argument == "--reverse":
			_reverse = true
		else:
			return _option_error("Unknown option: " + argument)
	if _output.is_empty():
		_output = "user://render_probe_%d" % int(Time.get_unix_time_from_system())
	var absolute := ProjectSettings.globalize_path(_output)
	if DirAccess.dir_exists_absolute(absolute):
		return _option_error("Output directory already exists: " + absolute)
	if DirAccess.make_dir_recursive_absolute(absolute) != OK:
		return _option_error("Cannot create output directory: " + absolute)
	return true


func _option_error(message: String) -> bool:
	push_error("RENDER_PROBE " + message)
	return false


func _display_snapshot() -> Dictionary:
	var window := DisplayServer.window_get_size()
	var viewport := Vector2i(root.get_texture().get_size())
	return {"window": [window.x, window.y], "viewport": [viewport.x, viewport.y],
		"root_size": [root.size.x, root.size.y], "render_scale": root.scaling_3d_scale,
		"msaa_3d": int(root.msaa_3d), "vsync": int(DisplayServer.window_get_vsync_mode()),
		"max_fps": Engine.max_fps}


func _display_matches_request(display: Dictionary) -> bool:
	return display.window == [_size.x, _size.y] and display.root_size == [_size.x, _size.y] \
		and int(display.viewport[0]) > 0 and int(display.viewport[1]) > 0 \
		and display.vsync == DisplayServer.VSYNC_DISABLED \
		and display.max_fps == 0


func _run_condition(config: ArenaTrainingConfig, debug: bool) -> Dictionary:
	seed(_seed)
	var arena := ARENA.instantiate() as ArenaLab
	root.add_child(arena)
	var session := arena.training
	session.seed_value = _seed
	await _physics_frames(25)
	session.request_config(config)
	session.pause_menu.resume()
	await physics_frame
	await physics_frame
	var player := session.player
	var weapon := player.get_node("GunplayWeapon") as GunplayWeapon
	var presentation := player.get_node("Presentation") as FpsPresentation
	var controls := player.get_node("LocalInput") as LocalFpsInput
	var weapon_input := weapon.get_node("Input") as GunplayWeaponInput
	_disable_live_input(controls, weapon_input)
	session.player_state.revived.connect(func(state: ArenaDuelState):
		_disable_live_input(controls, weapon_input)
		_event("respawn", {"actor": "player", "life": state.life}))
	_connect_combat_events(session.player_state, weapon, "player")
	for bot: BotController in session.bots:
		var actor := String(bot.body.name)
		bot.combat.revived.connect(func(state: ArenaDuelState):
			_event("respawn", {"actor": actor, "life": state.life}))
		_connect_combat_events(bot.combat, bot.weapon, actor)
	weapon.spread_random.seed = _seed
	session.set_ai_debug(debug)
	presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	weapon.select_weapon(GunplayWeapon.Slot.SMG)
	await _physics_frames(60)
	await process_frame
	# Reset the probe's counters after the common warmup; gameplay remains live.
	var initial_elapsed := session.stats.elapsed
	var initial_shots := session.stats.shots
	var initial_deaths := session.stats.deaths
	var display_start := _display_snapshot()
	print("RENDER_PROBE condition debug=%s effective display=%s" % [debug, JSON.stringify(display_start)])
	_begin_recording()
	var render_look := func(): _drive_render_look(session)
	process_frame.connect(render_look)
	var ticks := _seconds * Engine.physics_ticks_per_second
	for tick in ticks:
		await physics_frame
		_tick = tick
		_drive_tick(session, presentation, weapon, tick, ticks)
		if _overflow:
			break
	await process_frame
	process_frame.disconnect(render_look)
	_end_recording()
	var wall_seconds := float(_previous_us - _started_us) / 1000000.0
	player.set_move_intent(Vector2.ZERO, false, false)
	weapon.cancel_input()
	var display_end := _display_snapshot()
	var statistics := _summarize()
	var simulated := session.stats.elapsed - initial_elapsed
	var valid := not _overflow and not _resolution_changed and not _focus_lost \
		and _display_matches_request(display_start) and display_start == display_end \
		and int(statistics.get("drawn_frames", 0)) > 0 and session.bots.size() == config.bot_count \
		and _tick + 1 == ticks and wall_seconds >= 30.0 and absf(simulated - _seconds) < 0.1 \
		and _first_shots.has("player") and session.ai_debug.enabled == debug
	var result := {"debug": debug, "valid": valid, "display_start": display_start, "display_end": display_end,
		"resolution_changed": _resolution_changed, "focus_lost": _focus_lost, "overflow": _overflow,
		"scenario_ticks": _tick + 1, "wall_seconds": wall_seconds,
		"sim_seconds": simulated,
		"player_shots": session.stats.shots - initial_shots, "player_deaths": session.stats.deaths - initial_deaths,
		"debug_segments_end": session.ai_debug.segment_count, "frame_statistics": statistics,
		"events": _events.duplicate(true), "peaks": _peak_context()}
	var label := "debug_on" if debug else "debug_off"
	result["frames_csv"] = label + ".csv"
	if not _write_frames(_output + "/" + String(result.frames_csv)):
		result.valid = false
	print("RENDER_PROBE %s %s" % [label, JSON.stringify(statistics)])
	for peak: Dictionary in result.peaks:
		print("RENDER_PROBE peak %s %s" % [label, JSON.stringify(peak)])
	for bot: BotController in session.bots:
		print("RENDER_PROBE %s %s %s" % [label, bot.body.name, bot.diagnostics()])
	arena.queue_free()
	await process_frame
	await process_frame
	return result


func _disable_live_input(controls: LocalFpsInput, weapon_input: GunplayWeaponInput) -> void:
	controls.set_physics_process(false)
	controls.set_process_unhandled_input(false)
	weapon_input.set_physics_process(false)
	weapon_input.set_process_unhandled_input(false)


func _connect_combat_events(state: ArenaDuelState, weapon: GunplayWeapon, actor: String) -> void:
	state.died.connect(func(dead: ArenaDuelState):
		_event("death", {"actor": actor, "life": dead.life}))
	weapon.fired.connect(func(_result: Dictionary): _on_shot(actor, weapon.current_slot))
	weapon.weapon_changed.connect(func(slot: GunplayWeapon.Slot):
		_event("weapon_changed", {"actor": actor, "slot": int(slot)}))
	weapon.reloading.connect(func(duration: float):
		_event("reload", {"actor": actor, "seconds": duration}))


func _drive_tick(session: ArenaTrainingSession, presentation: FpsPresentation,
		weapon: GunplayWeapon, tick: int, total_ticks: int) -> void:
	var hz := Engine.physics_ticks_per_second
	var second := tick / hz
	var third_person := tick >= total_ticks / 2
	var view := FpsPresentation.CameraView.THIRD_PERSON if third_person else FpsPresentation.CameraView.FIRST_PERSON
	if tick == 0 or presentation.get_camera_view() != view:
		presentation.set_camera_view(view)
		_event("camera", {"view": int(view)})
	if tick == 0 or tick == total_ticks / 2:
		var slot := GunplayWeapon.Slot.PISTOL if third_person else GunplayWeapon.Slot.SMG
		weapon.select_weapon(slot)
		_event("weapon_select", {"slot": int(slot)})
	if session.player_state.health <= 0.0:
		return
	var direction := Vector2(0, -1) if second % 4 < 2 else Vector2(1, 0)
	var yaw := _yaw_at_tick(tick)
	session.player.set_network_intent(direction, yaw, 0.0, second % 6 < 2,
		false, false, tick % (hz * 7) == 0)
	weapon.aim_requested = second % 4 >= 2
	if tick % (hz * 5) == 0:
		weapon.request_reload()
	if tick % 12 == 0 and weapon.reload_remaining <= 0.0:
		weapon.set_trigger(true)
		weapon.set_trigger(false)


func _yaw_at_tick(tick: int) -> float:
	var hz := Engine.physics_ticks_per_second
	return float((tick / hz) % 8) * PI * 0.25 + sin(float(tick) / hz * 1.3) * 0.15


func _drive_render_look(session: ArenaTrainingSession) -> void:
	if session.player_state.health <= 0.0:
		return
	# Preserve the immediate look path between physics ticks. The absolute target
	# depends on the scripted tick, so extra render frames cannot accumulate yaw.
	var target := _yaw_at_tick(_tick) + sin(float(_tick) * 0.1) * 0.01
	var difference := wrapf(target - session.player.global_rotation.y, -PI, PI)
	session.player.apply_look(difference, 0.0)


func _begin_recording() -> void:
	_timestamps.clear()
	_intervals.clear()
	_physics_counts.clear()
	_draw_counts.clear()
	_pipeline_deltas.clear()
	_process_ms.clear()
	_pipeline_previous = _pipeline_snapshot()
	_events.clear()
	_tick = 0
	_overflow = false
	_resolution_changed = false
	_first_shots.clear()
	_focus_lost = not root.has_focus()
	_started_us = Time.get_ticks_usec()
	_previous_us = _started_us
	_previous_physics = Engine.get_physics_frames()
	_previous_drawn = Engine.get_frames_drawn()
	_recording = true
	process_frame.connect(_record_frame)
	root.size_changed.connect(_on_size_changed)
	root.focus_exited.connect(_on_focus_exited)
	_event("start", {})


func _end_recording() -> void:
	_event("end", {})
	_recording = false
	process_frame.disconnect(_record_frame)
	root.size_changed.disconnect(_on_size_changed)
	root.focus_exited.disconnect(_on_focus_exited)


func _record_frame() -> void:
	if _intervals.size() >= MAX_FRAMES:
		_overflow = true
		return
	var now := Time.get_ticks_usec()
	var physics := Engine.get_physics_frames()
	var drawn := Engine.get_frames_drawn()
	_timestamps.append(now - _started_us)
	_intervals.append(float(now - _previous_us) / 1000.0)
	_physics_counts.append(physics - _previous_physics)
	_draw_counts.append(drawn - _previous_drawn)
	var pipeline_now := _pipeline_snapshot()
	_pipeline_deltas.append_array(_pipeline_difference(_pipeline_previous, pipeline_now))
	_pipeline_previous = pipeline_now
	_process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_previous_us = now
	_previous_physics = physics
	_previous_drawn = drawn


func _pipeline_snapshot() -> PackedInt64Array:
	var counts := PackedInt64Array()
	for info in PIPELINE_INFO:
		counts.append(RenderingServer.get_rendering_info(info))
	return counts


func _pipeline_difference(previous: PackedInt64Array, current: PackedInt64Array) -> PackedInt64Array:
	var result := PackedInt64Array()
	for index in PIPELINE_NAMES.size():
		var delta := current[index] - previous[index]
		result.append(delta if delta >= 0 else -1)
	return result


func _pipeline_at(frame: int) -> Dictionary:
	var result: Dictionary = {}
	for index in PIPELINE_NAMES.size():
		result[PIPELINE_NAMES[index]] = _pipeline_deltas[frame * PIPELINE_NAMES.size() + index]
	return result


func _pipeline_summary() -> Dictionary:
	var result: Dictionary = {}
	for index in PIPELINE_NAMES.size():
		var total := 0
		var resets := 0
		var active_samples := 0
		for frame in _intervals.size():
			var delta := _pipeline_deltas[frame * PIPELINE_NAMES.size() + index]
			if delta < 0:
				resets += 1
			else:
				total += delta
				if delta > 0:
					active_samples += 1
		result[PIPELINE_NAMES[index]] = {"observed_delta_total": total,
			"positive_samples": active_samples, "counter_decrease_samples": resets}
	return result


func _on_size_changed() -> void:
	_resolution_changed = true
	_event("size_changed", {"root_size": [root.size.x, root.size.y]})


func _on_focus_exited() -> void:
	_focus_lost = true
	_event("focus_lost", {})


func _on_shot(actor: String, slot: GunplayWeapon.Slot) -> void:
	if not _recording:
		return
	var data := {"actor": actor, "slot": int(slot)}
	if not _first_shots.has(actor):
		_first_shots[actor] = true
		_event("first_shot", data)
	_event("shot", data)


func _event(kind: String, data: Dictionary) -> void:
	if not _recording:
		return
	if _events.size() >= MAX_EVENTS:
		_overflow = true
		return
	_events.append({"us": Time.get_ticks_usec() - _started_us, "tick": _tick,
		"event": kind, "data": data})


func _summarize() -> Dictionary:
	if _intervals.is_empty():
		return {"frames": 0}
	var sorted := _intervals.duplicate()
	sorted.sort()
	var count := sorted.size()
	var total := 0.0
	var drawn := 0
	var physics := 0
	for index in count:
		drawn += _draw_counts[index]
		physics += _physics_counts[index]
	var thresholds := [16.67, 33.33, 50.0]
	var long_counts := [0, 0, 0]
	for duration: float in _intervals:
		total += duration
		for index in thresholds.size():
			if duration > thresholds[index]:
				long_counts[index] += 1
	var long_frames: Dictionary = {}
	for index in thresholds.size():
		var key := str(thresholds[index])
		long_frames[key] = {"count": long_counts[index],
			"percent": 100.0 * long_counts[index] / count,
			"per_second": 1000.0 * long_counts[index] / maxf(total, 0.001)}
	return {"frames": count, "avg_fps": 1000.0 * count / maxf(total, 0.001),
		"drawn_frames": drawn, "physics_ticks": physics,
		"p50_ms": _percentile(sorted, 0.50), "p95_ms": _percentile(sorted, 0.95),
		"p99_ms": _percentile(sorted, 0.99), "max_ms": sorted[-1],
		"long_frames": long_frames, "pipeline_compilations": _pipeline_summary()}


func _percentile(sorted: PackedFloat64Array, fraction: float) -> float:
	return sorted[clampi(ceili(sorted.size() * fraction) - 1, 0, sorted.size() - 1)]


func _peak_context() -> Array[Dictionary]:
	var indices: Array[int] = []
	for index in _intervals.size():
		if indices.size() < PEAK_COUNT or _intervals[index] > _intervals[indices[-1]]:
			indices.append(index)
			indices.sort_custom(func(a: int, b: int): return _intervals[a] > _intervals[b])
			if indices.size() > PEAK_COUNT:
				indices.pop_back()
	var peaks: Array[Dictionary] = []
	for index: int in indices:
		var end := _timestamps[index]
		var start := end - roundi(_intervals[index] * 1000.0)
		var nearby: Array[Dictionary] = []
		for event: Dictionary in _events:
			if int(event.us) >= start - PEAK_CONTEXT_US and int(event.us) <= end + PEAK_CONTEXT_US:
				nearby.append(event)
		peaks.append({"frame": index, "start_us": start, "end_us": end, "ms": _intervals[index],
			"physics_ticks": _physics_counts[index], "drawn_frames": _draw_counts[index],
				"engine_process_ms": _process_ms[index], "pipeline_delta": _pipeline_at(index),
			"nearby_events": nearby})
	return peaks


func _write_frames(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return _option_error("Cannot write " + path)
	file.store_line("frame,end_us,interval_ms,physics_ticks,drawn_frames,engine_process_ms,pipeline_canvas_delta,pipeline_mesh_delta,pipeline_surface_delta,pipeline_draw_delta,pipeline_specialization_delta")
	for index in _intervals.size():
		var line := "%d,%d,%.3f,%d,%d,%.3f" % [index, _timestamps[index], _intervals[index],
			_physics_counts[index], _draw_counts[index], _process_ms[index]]
		for source in PIPELINE_NAMES.size():
			line += ",%d" % _pipeline_deltas[index * PIPELINE_NAMES.size() + source]
		file.store_line(line)
	var error := file.get_error()
	file.close()
	return error == OK or _option_error("CSV write failed: " + path)


func _write_json(path: String, data: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return _option_error("Cannot write " + path)
	file.store_string(JSON.stringify(data, "\t"))
	var error := file.get_error()
	file.close()
	return error == OK or _option_error("JSON write failed: " + path)


func _self_test() -> bool:
	_intervals = PackedFloat64Array([10.0, 20.0, 40.0, 60.0])
	_timestamps = PackedInt64Array([10000, 30000, 70000, 130000])
	_physics_counts = PackedInt32Array([0, 1, 2, 4])
	_draw_counts = PackedInt32Array([1, 1, 1, 1])
	_process_ms = PackedFloat64Array([8.0, 15.0, 30.0, 45.0])
	_pipeline_deltas = PackedInt64Array([0, 0, 0, 0, 0, 1, 0, 0, 0, 0,
		0, 0, 0, -1, 1, 0, 0, 2, 3, 0])
	_events = [{"us": 120000, "tick": 7, "event": "shot", "data": {}}]
	var result := _summarize()
	var peaks := _peak_context()
	var valid: bool = result.p50_ms == 20.0 and result.p95_ms == 60.0 \
		and result.p99_ms == 60.0 and result.max_ms == 60.0 \
		and result.long_frames["16.67"].count == 3 and result.long_frames["33.33"].count == 2 \
		and result.long_frames["50.0"].count == 1 and result.physics_ticks == 7 \
		and result.drawn_frames == 4 and peaks[0].frame == 3 and peaks[0].nearby_events.size() == 1
	valid = valid and _pipeline_difference(PackedInt64Array([10, 4, 3, 2, 1]),
		PackedInt64Array([11, 4, 5, 0, 8])) == PackedInt64Array([1, 0, 2, -1, 7])
	valid = valid and result.pipeline_compilations.draw.observed_delta_total == 3 \
		and result.pipeline_compilations.draw.counter_decrease_samples == 1 \
		and peaks[0].pipeline_delta.surface == 2 and peaks[0].engine_process_ms == 45.0
	print("RENDER_PROBE self-test valid=%s %s" % [valid, JSON.stringify(result)])
	return valid


func _physics_frames(count: int) -> void:
	for i in count:
		await physics_frame
