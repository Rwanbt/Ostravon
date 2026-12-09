extends SceneTree
## Real-time workload for the frozen reference. The same A2/A3 voices and
## submit/fallback path as the game, without unrelated avatar or VFX nodes.

const COUNTS := [8, 16, 32, 64, 128]
const EVENT_GAIN_DB := -36.0
const IMPULSE_AMPLITUDE := 4096
const IMPULSE_OFFSET_S := 0.05
const IMPULSE_DURATION_S := 0.12
const TICKS_PER_SECOND := 60
var _count := 8
var _scene := AcousticLabGeometry.Scenario.WAREHOUSE
var _warmup := 10
var _duration := 30
var _workload := "staggered"
var _output := ""
var _lab: AcousticLab
var _capture: AudioEffectCapture
var _renderer: LabEarlyReflections
var _sources: Array[Node3D] = []
var _voices: Array[LabOcclusionVoice] = []
var _phases: Array[Array] = []
var _clip: AudioStreamWAV
var _events := 0
var _direct_fallbacks := 0
var _busy_restarts := 0
var _max_active_dry := 0
var _submission_times: Array[float] = []
var _physics_times: Array[float] = []
var _process_times: Array[float] = []
var _memory_peak := 0.0
var _render_memory_peak := 0.0
var _tick_meter: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _read_arguments():
		_fail("Expected --out=/existing/empty/directory --sources=8|16|32|64|128 [--scene=0|6] [--warmup=1..30] [--seconds=2..60] [--workload=staggered|burst|continuous_direct]")
		return
	if Engine.physics_ticks_per_second != TICKS_PER_SECOND:
		_fail("Reference requires 60 Hz physics")
		return
	if change_scene_to_file("res://labs/acoustic_lab/acoustic_lab.tscn") != OK:
		_fail("Cannot load lab")
		return
	await scene_changed
	_lab = current_scene as AcousticLab
	root.audio_listener_enable_3d = true
	_lab.select_scenario(_scene)
	_lab.select_mode(AcousticLab.Mode.OCCLUSION if _workload == "continuous_direct" else AcousticLab.Mode.FULL)
	_setup_audio()
	_setup_sources()
	_tick_meter = _create_tick_meter()
	await physics_frame
	await physics_frame
	await _phase(_warmup * TICKS_PER_SECOND, false, 0)
	var before := _counters()
	_capture.clear_buffer()
	var discarded_before := _capture.get_discarded_frames()
	var started := Time.get_ticks_usec()
	_tick_meter.set("recording", true)
	await _phase(_duration * TICKS_PER_SECOND, true, _warmup * TICKS_PER_SECOND)
	var elapsed := Time.get_ticks_usec() - started
	_tick_meter.set("recording", false)
	var after := _counters()
	var samples := _capture.get_buffer(_capture.get_frames_available())
	var discarded := _capture.get_discarded_frames() - discarded_before
	var report := _report(before, after, samples, discarded, elapsed)
	var file := FileAccess.open(_output.path_join("report.json"), FileAccess.WRITE)
	if file == null:
		_fail("Cannot store report")
		return
	file.store_string(JSON.stringify(report, "  "))
	file.flush()
	if file.get_error() != OK:
		_fail("Cannot write complete report")
		return
	_lab.queue_free()
	await process_frame
	await create_timer(0.25).timeout
	print("REFERENCE LOAD %d %s: %d events, %d frames, %d discarded, valid=%s" %
		[_count, _workload, _events, samples.size(), discarded, report.valid])
	quit(int(not report.valid))


func _read_arguments() -> bool:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.split("=", true, 1)
		if pair.size() != 2:
			return false
		match pair[0]:
			"--out": _output = pair[1]
			"--sources", "--scene", "--warmup", "--seconds":
				if not pair[1].is_valid_int(): return false
				var value := int(pair[1])
				match pair[0]:
					"--sources": _count = value
					"--scene": _scene = value as AcousticLabGeometry.Scenario
					"--warmup": _warmup = value
					"--seconds": _duration = value
			"--workload": _workload = pair[1]
			_: return false
	return _count in COUNTS and _scene in [0, 6] and _warmup >= 1 and _warmup <= 30 \
		and _duration >= 2 and _duration <= 60 and _workload in ["staggered", "burst", "continuous_direct"] \
		and DirAccess.dir_exists_absolute(_output) and DirAccess.get_files_at(_output).is_empty() \
		and DirAccess.get_directories_at(_output).is_empty()


func _setup_audio() -> void:
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	var effects := AudioServer.get_bus_index(&"Effects")
	AudioServer.set_bus_volume_db(effects, 0.0)
	for index in AudioServer.get_bus_effect_count(effects):
		if AudioServer.get_bus_effect(effects, index) is AudioEffectCapture:
			AudioServer.set_bus_effect_enabled(effects, index, false)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = float(_duration + _warmup + 5)
	AudioServer.add_bus_effect(effects, _capture, 0)
	_clip = _make_clip(int(AudioServer.get_mix_rate()))
	if _workload != "continuous_direct":
		_renderer = LabEarlyReflections.acquire(_lab)


func _make_clip(rate: int) -> AudioStreamWAV:
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = rate
	var pcm := PackedByteArray()
	if _workload == "continuous_direct":
		# Integer cycles give a seamless loop; this is direct-path-only because
		# the frozen indirect renderer cannot accept looped WAVs.
		pcm.resize(rate * 2)
		for index in rate:
			var time := float(index) / rate
			pcm.encode_s16(index * 2, roundi(2048.0 * (sin(TAU * 500.0 * time) + sin(TAU * 4000.0 * time))))
		clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
		clip.loop_begin = 0
		clip.loop_end = rate
	else:
		pcm.resize(roundi(IMPULSE_DURATION_S * rate) * 2)
		pcm.encode_s16(roundi(IMPULSE_OFFSET_S * rate) * 2, IMPULSE_AMPLITUDE)
	clip.data = pcm
	return clip


func _setup_sources() -> void:
	for phase in TICKS_PER_SECOND:
		_phases.append([])
	for index in _count:
		var source := Node3D.new()
		_lab.add_child(source)
		var angle := TAU * index / _count
		source.position = Vector3(10.0 * cos(angle), 1.4 if index % 2 == 0 else 3.0, 10.0 * sin(angle))
		var voice := LabOcclusionVoice.new()
		LabSpatialAudio.configure(voice, &"Gunshots")
		source.add_child(voice)
		voice.stream = _clip
		voice.set_nominal_gain(EVENT_GAIN_DB)
		_sources.append(source)
		_voices.append(voice)
		var phase := 0 if _workload == "burst" else floori(float(index * TICKS_PER_SECOND) / _count)
		_phases[phase].append(index)


func _phase(ticks: int, record: bool, offset: int) -> void:
	for tick in ticks:
		await physics_frame
		var absolute_tick := tick + offset
		var angle := TAU * float(absolute_tick % 240) / 240.0
		_lab.camera.position = Vector3(0.7 * cos(angle), 1.4, 0.7 * sin(angle))
		var started := Time.get_ticks_usec()
		if _workload == "continuous_direct":
			if absolute_tick == 0:
				for voice in _voices:
					voice.queue_cue()
		else:
			for index: int in _phases[absolute_tick % TICKS_PER_SECOND]:
				_emit(index, record)
		var submission_usec := Time.get_ticks_usec() - started
		if record:
			_record_tick(submission_usec)


func _emit(index: int, record: bool) -> void:
	var voice := _voices[index]
	if record:
		_events += 1
		_busy_restarts += int(voice.is_busy() or LabEarlyReflections.reserved(voice))
	if not _renderer.submit(_sources[index], _sources[index].global_position, _clip, EVENT_GAIN_DB, 1.0, voice):
		voice.queue_cue()
		if record:
			_direct_fallbacks += 1


func _record_tick(submission_usec: int) -> void:
	_submission_times.append(float(submission_usec))
	_physics_times.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000000.0)
	_process_times.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000000.0)
	_memory_peak = maxf(_memory_peak, Performance.get_monitor(Performance.MEMORY_STATIC))
	_render_memory_peak = maxf(_render_memory_peak, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	var active := 0
	for voice in _voices:
		active += int(voice.playing)
	_max_active_dry = maxi(_max_active_dry, active)


func _counters() -> Dictionary:
	var indirect := _renderer.diagnostics() if _renderer != null else {}
	var direct := LabAcousticDirectBudget.existing(root)
	var ray_usec := 0
	for voice in _voices:
		ray_usec += voice.ray_time_usec
	return {"indirect": indirect, "direct": {"rays": direct.rays_total if direct != null else 0,
		"deferred": direct.deferred_samples if direct != null else 0, "ray_usec": ray_usec}}


static func _summary(values: Array[float]) -> Dictionary:
	var sorted := values.duplicate()
	sorted.sort()
	if sorted.is_empty():
		return {"valid": false, "reason": "no_samples"}
	var total := 0.0
	for value in sorted:
		total += value
	return {"valid": true, "samples": sorted.size(), "mean": total / sorted.size(),
		"p50": sorted[ceili(sorted.size() * 0.5) - 1], "p95": sorted[ceili(sorted.size() * 0.95) - 1],
		"p99": sorted[ceili(sorted.size() * 0.99) - 1], "max": sorted[-1]}


func _report(before: Dictionary, after: Dictionary, samples: PackedVector2Array, discarded: int, elapsed: int) -> Dictionary:
	var energy := Vector2.ZERO
	var peak := 0.0
	for frame in samples:
		energy += frame * frame
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	var positions: Array[Array] = []
	for source in _sources:
		positions.append(AcousticLabGeometry._xyz(source.global_position))
	var rate := int(AudioServer.get_mix_rate())
	var expected_events := 0 if _workload == "continuous_direct" else _count * _duration
	var invalid_reasons: Array[String] = []
	if samples.is_empty() or peak <= 0.0:
		invalid_reasons.append("missing_or_silent_capture")
	if discarded != 0:
		invalid_reasons.append("capture_buffer_overflow")
	if peak >= 1.0:
		invalid_reasons.append("over_full_scale")
	if _events != expected_events:
		invalid_reasons.append("event_count_mismatch")
	var duration_error_s := float(samples.size()) / rate - elapsed / 1000000.0
	if absf(duration_error_s) >= 0.4:
		invalid_reasons.append("capture_clock_differs_from_wall_time")
	var valid := invalid_reasons.is_empty()
	return {"schema_version": 1, "backend": "gdscript_a3_reference", "valid": valid,
		"invalid_reasons": invalid_reasons, "workload": _workload, "scene": _scene, "sources": _count, "positions_m": positions,
		"fixtures": _lab.geometry.fixture_snapshot(), "event_gain_db": EVENT_GAIN_DB,
		"warmup_seconds": _warmup, "requested_measure_seconds": _duration, "elapsed_usec": elapsed,
		"events_submitted": _events, "expected_events": expected_events, "direct_fallbacks": _direct_fallbacks,
		"busy_restarts": _busy_restarts, "max_active_dry_sampled": _max_active_dry,
		"audio": {"capture_bus": "Effects/pre_limiter", "frames": samples.size(), "discarded_frames": discarded,
			"rate_hz": rate, "capture_clock_minus_wall_s": duration_error_s,
			"peak": peak, "left_energy": energy.x, "right_energy": energy.y,
			"driver": AudioServer.get_driver_name(), "reported_output_latency_s": AudioServer.get_output_latency()},
		"engine_timing_usec": {"submission_only": _summary(_submission_times), "physics_frame_monitor": _summary(_physics_times),
			"process_frame_monitor": _summary(_process_times),
			"script_physics_callback_span": _summary(_tick_meter.get("durations"))}, "counters_before": before, "counters_after": after,
		"godot_static_memory_peak_bytes": _memory_peak,
		"godot_render_memory_peak_bytes": _render_memory_peak if _render_memory_peak > 0 else null,
		"dsp_thread_occupancy": {"valid": false, "reason": "reference exposes no mixer DSP timing"},
		"hardware_latency": {"valid": false, "reason": "Dummy driver, no synchronized loopback"},
		"os": OS.get_name(), "cpu": OS.get_processor_name(), "godot": Engine.get_version_info().string}


# Scope: elapsed span of script callbacks in physics priority order, not the
# entire engine physics step. The Godot Performance monitor is sampled too,
# but it may repeat its last published value across several ticks.
class TickStart extends Node:
	var started := 0
	var recording := false
	var durations: Array[float] = []

	func _physics_process(_delta: float) -> void:
		started = Time.get_ticks_usec() if recording else 0


class TickEnd extends Node:
	var meter: TickStart

	func _physics_process(_delta: float) -> void:
		if meter.recording and meter.started > 0:
			meter.durations.append(float(Time.get_ticks_usec() - meter.started))


func _create_tick_meter() -> Node:
	var start := TickStart.new()
	start.process_physics_priority = -10000
	var finish := TickEnd.new()
	finish.meter = start
	finish.process_physics_priority = 10000
	_lab.add_child(start)
	_lab.add_child(finish)
	return start


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
