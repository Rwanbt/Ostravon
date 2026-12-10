extends "res://nexus_probe.gd"

const HZ := 60
const GAIN_DB := -36.0
const COUNTERS := ["mix_calls", "blocks_processed", "block_time_total_us", "late_mix_count",
	"output_underrun", "input_dropped", "output_blocked", "reverb_miss_blocks",
	"conv_mix_failed_blocks", "conv_mixer_null_blocks", "passthrough_blocks"]

var count := 0
var warmup := 1
var seconds := 3
var players: Array[AudioStreamPlayer3D] = []
var phases: Array[Array] = []
var camera: Camera3D
var runtime: Node
var server: Object
var capture: AudioEffectCapture
var positions: Array = []
var events := 0
var not_playing_after_submit := 0
var observed_mix_sources: Dictionary = {}
var aggregate: Dictionary = {}
var histogram := PackedInt64Array()
var histogram_upper: Array = []
var max_block_us := 0
var active_source_peak := 0
var playing_peak := 0
var timings: Array[float] = []
var direct_times: Array[float] = []
var reflection_times: Array[float] = []
var wet_times: Array[float] = []
var memory_peak := 0.0
var rss_peak_bytes := 0
var clock_ticks := 0
var cpu_ticks_delta := -1
var rays := 128
var profile := "full"
## Layout of the dynamic profile: "agitated" radial drift (default) or "realistic" slow orbit.
var scenario_name := "agitated"
## Opt-in transient overlap; off keeps the strict budget (never more than K enabled).
var overlap := false
## Dynamic-profile source layouts, extracted to keep this script within its size budget.
var scenarios: LoadScenarios
var direct_simulation := true
var reflections := true
var reflection_source_peak := 0
var realtime_reflection_source_peak := 0
var reflected_budget := -1
var reflected_indices: Array[int] = []
# WHY preload: the throwaway sandbox project is never imported, so class_name is not registered.
const NEXUS_CONFIG_SETTLE_S := 0.3
const Budget := preload("res://reflection_budget.gd")
const LoadScenarios := preload("res://load_scenarios.gd")
var budget_selector: Budget
var player_configs: Array[ResonancePlayerConfig] = []
var dynamic_owner_changes := 0
var dynamic_active_peak := 0
var dynamic_previous_owners: Array = []
var reflection_source_samples: Array[int] = []
var realtime_reflection_source_samples: Array[int] = []
var convolution_apply_times: Array[float] = []
var wet_effect_classes: Array[String] = []
var wet_before: Dictionary = {}


func _run() -> void:
	if not _load_arguments():
		_fail("Expected warehouse reference and valid count, warmup and seconds")
		return
	var rate := int(AudioServer.get_mix_rate())
	if rate != int(_reference.sample_rate_hz) or int(_reference.scenario_index) != 6 or Engine.physics_ticks_per_second != HZ:
		_fail("Wrong warehouse fixture, sample rate or physics rate")
		return
	if not _setup_runtime():
		_fail("Cannot initialise native runtime or wet routing")
		return
	if not _replay_fixtures():
		_fail("Cannot replay warehouse fixtures")
		return
	await create_timer(0.5).timeout
	if int(server.call("get_global_triangle_count")) != _active_fixture_count * 12:
		_fail("Warehouse geometry triangle count mismatch")
		return
	var stimulus := _impulse(rate)
	var pcm := FileAccess.get_file_as_bytes(_reference_dir.path_join("stimulus.s16le"))
	if pcm != stimulus.data:
		_fail("Unexpected reference stimulus")
		return
	_setup_players(stimulus)
	await create_timer(0.5).timeout
	await _phase(warmup * HZ, 0, false)
	for player in players:
		player.call("reset_audio_instrumentation")
	var before: Dictionary = server.call("get_simulation_worker_timing")
	capture.clear_buffer()
	var discarded_before := capture.get_discarded_frames()
	var wet_discarded_before := 0
	if _wet_capture != null:
		_wet_capture.clear_buffer()
		wet_discarded_before = _wet_capture.get_discarded_frames()
		wet_before = server.call("get_convolution_audio_timing")
	var cpu_before := _cpu_ticks()
	var started := Time.get_ticks_usec()
	await _phase(seconds * HZ, warmup * HZ, true)
	var elapsed := Time.get_ticks_usec() - started
	var cpu_after := _cpu_ticks()
	if cpu_before >= 0 and cpu_after >= cpu_before:
		cpu_ticks_delta = cpu_after - cpu_before
	_sample_rss()
	var response := capture.get_buffer(capture.get_frames_available())
	var discarded := capture.get_discarded_frames() - discarded_before
	var wet_response := PackedVector2Array()
	var wet_discarded := 0
	if _wet_capture != null:
		wet_response = _wet_capture.get_buffer(_wet_capture.get_frames_available())
		wet_discarded = _wet_capture.get_discarded_frames() - wet_discarded_before
	for index in count:
		_harvest(index)
	var after: Dictionary = server.call("get_simulation_worker_timing")
	var report := _report(rate, elapsed, discarded, response, before, after)
	if _wet_capture != null:
		report["selective_wet"] = _wet_report(rate, wet_response, wet_discarded)
		report["selective_wet"]["convolution_before"] = wet_before
		report["selective_wet"]["convolution_after"] = server.call("get_convolution_audio_timing")
		report["selective_wet"]["reflection_apply_last_usec"] = _summary(convolution_apply_times)
	var saved := _save("response.f32le", response.to_byte_array()) and _save("report.json", JSON.stringify(report, "  ").to_utf8_buffer())
	if _wet_capture != null:
		saved = _save("wet-response.f32le", wet_response.to_byte_array()) and saved
	runtime.call("prepare_for_shutdown")
	await create_timer(0.2).timeout
	for player in players:
		player.queue_free()
	camera.queue_free()
	runtime.queue_free()
	await process_frame
	print("NEXUS LOAD ", count, " events=", events, " frames=", response.size(),
		" energy=", report.audio.left_energy + report.audio.right_energy, " valid=", report.valid)
	quit(0 if saved and report.valid else 2)


func _load_arguments() -> bool:
	var common := PackedStringArray()
	for argument in OS.get_cmdline_user_args():
		var pair := argument.split("=", true, 1)
		if pair.size() != 2:
			return false
		match pair[0]:
			"--sources": count = int(pair[1])
			"--warmup": warmup = int(pair[1])
			"--seconds": seconds = int(pair[1])
			"--clock-ticks": clock_ticks = int(pair[1])
			"--rays": rays = int(pair[1])
			"--profile": profile = pair[1]
			"--reflected-sources": reflected_budget = int(pair[1])
			"--scenario": scenario_name = pair[1]
			"--overlap": overlap = pair[1] == "true"
			_: common.append(argument)
	direct_simulation = profile in ["occlusion", "full", "selective", "dynamic"]
	reflections = profile in ["reflections", "full", "dynamic"] or (profile == "selective" and reflected_budget > 0)
	if profile == "dynamic":
		if count not in [16, 32] or reflected_budget not in [1, 2, 4, 8] or scenario_name not in ["agitated", "realistic"]:
			return false
		if overlap and reflected_budget + 1 > count:
			return false
		# WHY 0.3 s: Nexus re-reads each player's config every 15 frames (resonance_player.h
		# kConfigCacheRefreshInterval) on an independent phase; 18 frames covers that lag.
		budget_selector = Budget.new(reflected_budget, 3.0, 0.5, 0.25, NEXUS_CONFIG_SETTLE_S,
			reflected_budget + int(overlap))
	elif overlap or scenario_name != "agitated":
		return false
	if profile == "selective":
		if count not in [16, 32] or reflected_budget not in [0, 1, 2, 4, 8]:
			return false
		# Nested, equally spaced selections on the circle; fixed for entire run.
		for slot in reflected_budget:
			reflected_indices.append(int(float(slot * count) / reflected_budget))
	elif reflected_budget != -1 and profile != "dynamic":
		return false
	return profile in ["direct", "occlusion", "reflections", "full", "selective", "dynamic"] and count in [8, 16, 32, 64, 128]\
		and rays in [8, 16, 32, 64, 128] and warmup > 0 and seconds > 0 and clock_ticks > 0 and _parse_arguments(common)


func _setup_runtime() -> bool:
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, &"Effects")
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, _wet_bus)
	runtime = ClassDB.instantiate(&"ResonanceRuntime") as Node
	var config := ResonanceRuntimeConfig.new()
	config.bus = &"Effects"
	config.reverb_bus_name = _wet_bus
	config.direct_binaural = true
	config.pathing_enabled = false
	config.scene_type = 1 if _tracer == "embree" else 0
	config.reflection_type = _reflection_type
	config.realtime_rays = rays if reflections else 0
	config.max_simulation_sources = count
	runtime.set("runtime", config)
	root.add_child(runtime)
	server = Engine.get_singleton("ResonanceServer")
	camera = Camera3D.new()
	camera.position = _vec(_reference.listener_m)
	root.add_child(camera)
	camera.look_at(camera.position + _vec(_reference.listener_forward), _vec(_reference.listener_up))
	camera.current = true
	root.audio_listener_enable_3d = true
	var listener := ClassDB.instantiate(&"ResonanceListener") as Node
	listener.set("apply_reverb", false)
	camera.add_child(listener)
	var bus := AudioServer.get_bus_index(&"Effects")
	var wet := AudioServer.get_bus_index(_wet_bus)
	if server == null or wet <= bus or AudioServer.get_bus_send(wet) != &"Effects":
		return false
	capture = AudioEffectCapture.new()
	capture.buffer_length = float(warmup + seconds + 5)
	AudioServer.add_bus_effect(bus, capture)
	if profile in ["selective", "dynamic"]:
		for index in AudioServer.get_bus_effect_count(wet):
			wet_effect_classes.append(AudioServer.get_bus_effect(wet, index).get_class())
		if wet_effect_classes.is_empty():
			return false
		_wet_capture = AudioEffectCapture.new()
		_wet_capture.buffer_length = capture.buffer_length
		AudioServer.add_bus_effect(wet, _wet_capture)
	return true


func _setup_players(stimulus: AudioStreamWAV) -> void:
	for phase in HZ:
		phases.append([])
	for index in count:
		var player := ClassDB.instantiate(&"ResonancePlayer") as AudioStreamPlayer3D
		var config := ResonancePlayerConfig.new()
		config.direct_binaural_override = 1
		config.reflections_enabled = index in reflected_indices if profile == "selective" else reflections and profile != "dynamic"
		if profile == "dynamic":
			config.reflections_mix_level = 0.0
		player_configs.append(config)
		config.reverb_send = false
		config.simulation_occlusion_enabled = direct_simulation
		config.simulation_transmission_enabled = direct_simulation
		config.air_absorption_enabled = direct_simulation
		player.set("player_config", config)
		player.bus = &"Effects"
		player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		player.volume_db = GAIN_DB
		player.stream = stimulus
		var angle := TAU * index / count
		player.position = Vector3(10.0 * cos(angle), 1.4 if index % 2 == 0 else 3.0, 10.0 * sin(angle))
		root.add_child(player)
		positions.append([player.position.x, player.position.y, player.position.z])
		players.append(player)
		phases[floori(float(index * HZ) / count)].append(index)
	scenarios = LoadScenarios.new(players, camera, count)
	scenarios.scenario = scenario_name


func _phase(length: int, offset: int, record: bool) -> void:
	for tick in length:
		await physics_frame
		var absolute := tick + offset
		var angle := TAU * float(absolute % 240) / 240.0
		camera.position = Vector3(0.7 * cos(angle), 1.4, 0.7 * sin(angle))
		if record:
			for index: int in phases[absolute % HZ]:
				_harvest(index)
				players[index].call("reset_audio_instrumentation")
		if profile == "dynamic":
			_update_dynamic_budget(absolute, record)
		var started := Time.get_ticks_usec()
		for index: int in phases[absolute % HZ]:
			# Native play() has no acceptance return value.
			players[index].call("play")
			if record:
				events += 1
				not_playing_after_submit += int(not players[index].playing)
		if record:
			timings.append(float(Time.get_ticks_usec() - started))
			_sample_runtime(tick)


func _update_dynamic_budget(absolute: int, record: bool) -> void:
	var weights: Dictionary = budget_selector.update(scenarios.scores(absolute), 1.0 / HZ)
	var owners: Array = []
	for index in count:
		var weight: float = weights[index]
		player_configs[index].reflections_enabled = weight > 0.0
		player_configs[index].reflections_mix_level = weight
		if weight > 0.0:
			owners.append(index)
	if record:
		dynamic_active_peak = maxi(dynamic_active_peak, owners.size())
		for owner in owners:
			dynamic_owner_changes += int(owner not in dynamic_previous_owners)
	dynamic_previous_owners = owners


func _sample_runtime(tick: int) -> void:
	active_source_peak = maxi(active_source_peak, int(server.call("get_active_source_count")))
	var playing := 0
	for player in players:
		playing += int(player.playing)
	playing_peak = maxi(playing_peak, playing)
	memory_peak = maxf(memory_peak, Performance.get_monitor(Performance.MEMORY_STATIC))
	if tick % 6 == 0:
		var stats: Dictionary = server.call("get_simulation_worker_timing")
		var wet: Dictionary = server.call("get_convolution_audio_timing")
		reflection_source_peak = maxi(reflection_source_peak, int(stats.get("active_reflection_sources", 0)))
		realtime_reflection_source_peak = maxi(realtime_reflection_source_peak, int(stats.get("active_realtime_reflection_sources", 0)))
		reflection_source_samples.append(int(stats.get("active_reflection_sources", 0)))
		realtime_reflection_source_samples.append(int(stats.get("active_realtime_reflection_sources", 0)))
		convolution_apply_times.append(float(wet.get("us_reflection_apply_last", 0)))
		direct_times.append(float(stats.get("us_run_direct", 0)))
		reflection_times.append(float(stats.get("us_run_reflections", 0)))
		wet_times.append(float(wet.get("us_reverb_bus_last", 0)))
		_sample_rss()


func _sample_rss() -> void:
	# The sandbox's /proc/self is the native Godot process, not its Python launcher.
	var file := FileAccess.open("/proc/self/status", FileAccess.READ)
	if file == null:
		return
	for index in 128:
		var line := file.get_line()
		if line.is_empty():
			return
		if line.begins_with("VmHWM:"):
			rss_peak_bytes = maxi(rss_peak_bytes, int(line.trim_prefix("VmHWM:").strip_edges().get_slice(" ", 0)) * 1024)
			return


func _cpu_ticks() -> int:
	var file := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if file == null:
		return -1
	var raw := file.get_line()
	var end_name := raw.rfind(")")
	if end_name < 0:
		return -1
	# After the comm field, utime/stime (fields 14/15) are indices 11/12.
	var fields := raw.substr(end_name + 1).strip_edges().split(" ", false)
	if fields.size() < 13:
		return -1
	return int(fields[11]) + int(fields[12])


func _harvest(index: int) -> void:
	var raw: Dictionary = players[index].call("get_audio_instrumentation")
	if int(raw.get("mix_calls", 0)) > 0:
		observed_mix_sources[index] = true
	for key in COUNTERS:
		aggregate[key] = int(aggregate.get(key, 0)) + int(raw.get(key, 0))
	max_block_us = maxi(max_block_us, int(raw.get("max_block_time_us", 0)))
	var bins: Variant = raw.get("block_time_histogram", [])
	if bins.is_empty():
		return
	if histogram.is_empty():
		histogram.resize(bins.size())
		for upper in raw.get("block_time_histogram_upper_us", []):
			histogram_upper.append(upper)
	if bins.size() == histogram.size():
		for bin_index in bins.size():
			histogram[bin_index] += int(bins[bin_index])


func _summary(values: Array[float]) -> Dictionary:
	if values.is_empty():
		return {"valid": false}
	var sorted := values.duplicate()
	sorted.sort()
	var total := 0.0
	for value in sorted:
		total += value
	return {"samples": sorted.size(), "mean": total / sorted.size(),
		"p50": sorted[ceili(sorted.size() * 0.5) - 1], "p95": sorted[ceili(sorted.size() * 0.95) - 1],
		"p99": sorted[ceili(sorted.size() * 0.99) - 1], "max": sorted[-1]}


func _wet_report(rate: int, response: PackedVector2Array, discarded: int) -> Dictionary:
	var left := 0.0
	var right := 0.0
	var peak := 0.0
	for frame in response:
		left += float(frame.x) * float(frame.x)
		right += float(frame.y) * float(frame.y)
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	return {"frames": response.size(), "rate_hz": rate, "discarded_frames": discarded,
		"left_energy": left, "right_energy": right, "peak": peak,
		"capture_bus": str(_wet_bus), "capture_position": "after native wet effects",
		"bus_index": AudioServer.get_bus_index(_wet_bus),
		"destination_index": AudioServer.get_bus_index(&"Effects"),
		"preceding_effect_classes": wet_effect_classes,
		"signal_observed": peak > 0.0, "capture_present": not response.is_empty()}


func _report(rate: int, elapsed: int, discarded: int, response: PackedVector2Array,
		before: Dictionary, after: Dictionary) -> Dictionary:
	var left_energy := 0.0
	var right_energy := 0.0
	var peak := 0.0
	for frame in response:
		left_energy += float(frame.x) * float(frame.x)
		right_energy += float(frame.y) * float(frame.y)
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	var clock_error := float(response.size()) / rate - elapsed / 1000000.0
	var reasons: Array[String] = []
	if peak <= 0.0 or peak >= 1.0:
		reasons.append("silent_or_clipped")
	if discarded != 0:
		reasons.append("capture_discarded")
	if events != count * seconds or observed_mix_sources.size() != count or not_playing_after_submit != 0:
		reasons.append("source_or_event_count_mismatch")
	if absf(clock_error) >= 0.4:
		reasons.append("capture_clock_differs_from_wall_time")
	return {"schema_version": 1, "backend": "nexus_resonance_1.2.0", "valid": reasons.is_empty(),
		"invalid_reasons": reasons, "workload": "staggered", "scene": 6, "sources": count,
		"positions_m": positions, "fixtures": _reference.fixtures, "triangles": _active_fixture_count * 12,
		"event_gain_db": GAIN_DB, "gain_mapping": "PCM16 unchanged; native player volume_db -36; not SPL calibrated",
		"warmup_seconds": warmup, "requested_measure_seconds": seconds, "elapsed_usec": elapsed,
		"events_submitted": events, "expected_events": count * seconds,
		"not_playing_after_submit": not_playing_after_submit, "observed_mix_sources": observed_mix_sources.size(),
		"active_source_peak": active_source_peak, "playing_peak": playing_peak,
		"ablation_observed": {"reflection_source_peak": reflection_source_peak,
			"realtime_reflection_source_peak": realtime_reflection_source_peak,
			"reflection_source_samples": reflection_source_samples,
			"realtime_reflection_source_samples": realtime_reflection_source_samples,
			"reflection_pass_delta": int(after.get("reflection_passes", 0)) - int(before.get("reflection_passes", 0))},
		"audio": {"capture_bus": "Effects/pre_limiter (includes routed wet bus)",
			"frames": response.size(), "discarded_frames": discarded, "rate_hz": rate,
			"capture_clock_minus_wall_s": clock_error, "peak": peak, "left_energy": left_energy,
			"right_energy": right_energy, "energy_accumulator": "float64", "driver": AudioServer.get_driver_name(),
			"late_fallback_frames": null, "late_fallback_reason": "Nexus exposes late mix gaps, not fallback frames"},
		"engine_timing_usec": {"submission_only": _summary(timings)},
		"native_sampled_usec": {"direct_last": _summary(direct_times), "reflection_last": _summary(reflection_times),
			"wet_bus_last": _summary(wet_times)},
		"native_audio_counters_sampled": aggregate, "max_block_time_us": max_block_us,
		"native_block_histogram": Array(histogram), "native_block_histogram_upper_us": histogram_upper,
		"counter_limit": "Snapshot before retrigger and at end, reset between; not atomic across playback lifetime",
		"counters_before": before, "counters_after": after, "godot_static_memory_peak_bytes": memory_peak,
		"godot_process_rss_high_water_bytes": rss_peak_bytes if rss_peak_bytes > 0 else null,
		"godot_process_cpu_seconds": float(cpu_ticks_delta) / clock_ticks if cpu_ticks_delta >= 0 else null,
		"godot_process_cpu_percent_of_one_core": float(cpu_ticks_delta) * 100000000.0 / (clock_ticks * elapsed) if cpu_ticks_delta >= 0 else null,
		"hardware_latency": {"valid": false, "reason": "Dummy driver"},
		"backend_settings": {"tracer": server.call("get_simulation_tracer_profile"), "realtime_rays": rays if reflections else 0,
			"profile": profile, "reflections_enabled": reflections, "occlusion_enabled": direct_simulation,
			"reflected_budget": reflected_budget if profile in ["selective", "dynamic"] else null,
			"dynamic_budget": {"scenario": scenarios.scenario, "overlap": overlap, "owner_changes": dynamic_owner_changes,
				"active_peak": dynamic_active_peak, "enabled_ceiling": budget_selector.enabled_ceiling,
				"margin_db": budget_selector.margin_db,
				"hold_s": budget_selector.hold_s, "fade_s": budget_selector.fade_s,
				"settle_s": budget_selector.settle_s} if profile == "dynamic" else null,
			"reflected_indices": reflected_indices,
			"transmission_enabled": direct_simulation, "air_absorption_enabled": direct_simulation,
			"listener_reverb_enabled": false, "listener_reverb_send": false,
			"max_simulation_sources": count, "reflection_type": _reflection_type, "pathing_enabled": false,
			"direct_binaural": true, "max_polyphony_per_player": 1,
			"native_library_sha256": FileAccess.get_sha256("res://addons/nexus_resonance/bin/linux/libnexus_resonance.so")},
		"os": OS.get_name(), "cpu": OS.get_processor_name(), "godot": Engine.get_version_info().string}
