extends SceneTree
## Standalone real-time probe. Capture pre-limiter Effects in an isolated
## process so that production buses, preferences and sounds are unchanged.

const SCENE := "res://labs/acoustic_lab/acoustic_lab.tscn"
const BASELINE_SECONDS := 1.0
const IMPULSE_AMPLITUDE := 4096
const IMPULSE_OFFSET_SECONDS := 0.05
const CLIP_SECONDS := 0.12
const DEFAULT_CAPTURE_SECONDS := 12.0
var _lab: AcousticLab
var _capture: AudioEffectCapture
var _output := ""
var _scenario := AcousticLabGeometry.Scenario.ROOM
var _mode := AcousticLab.Mode.FULL
var _seconds := DEFAULT_CAPTURE_SECONDS
var _door := "default"
var _door_fraction := -1.0
var _distance_index := 1
var _side := 0
var _listener_yaw_deg := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _read_arguments():
		_fail("Expected --out=/existing/empty/directory [--scene=0..14] [--mode=0..7] [--seconds=2..30] [--door=default|open|closed] [--door-fraction=0..1] [--distance-index=0..5] [--side=-1..1] [--listener-yaw=degrees]")
		return
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	if change_scene_to_file(SCENE) != OK:
		_fail("Cannot load acoustic lab")
		return
	await scene_changed
	_lab = current_scene as AcousticLab
	root.audio_listener_enable_3d = true
	_lab.select_scenario(_scenario)
	_lab.select_mode(_mode)
	_lab.geometry.set_distance_index(_distance_index)
	_lab.geometry.set_source_side(_side)
	_lab._sync_positions()
	_lab.camera.rotation_degrees.y = _listener_yaw_deg
	if _door != "default" or _door_fraction >= 0.0:
		if _lab.geometry.snapshot().door_open == null:
			_fail("Requested door control for a scene without a door")
			return
		if _door_fraction >= 0.0:
			_lab.geometry.set_door_fraction(_door_fraction)
		else:
			_lab.geometry.set_door_open(_door == "open")
	await physics_frame
	await physics_frame
	var effects := AudioServer.get_bus_index(&"Effects")
	AudioServer.set_bus_volume_db(effects, 0.0)
	# Disable the lab's post-limiter capture; this probe owns its capture.
	for index in AudioServer.get_bus_effect_count(effects):
		if AudioServer.get_bus_effect(effects, index) is AudioEffectCapture:
			AudioServer.set_bus_effect_enabled(effects, index, false)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = _seconds + BASELINE_SECONDS + 4.0
	AudioServer.add_bus_effect(effects, _capture, 0)
	await _capture_response()


func _read_arguments() -> bool:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.split("=", true, 1)
		if pair.size() != 2:
			return false
		match pair[0]:
			"--out": _output = pair[1]
			"--scene":
				if not pair[1].is_valid_int(): return false
				_scenario = int(pair[1]) as AcousticLabGeometry.Scenario
			"--mode":
				if not pair[1].is_valid_int(): return false
				_mode = int(pair[1]) as AcousticLab.Mode
			"--seconds":
				if not pair[1].is_valid_float(): return false
				_seconds = float(pair[1])
			"--door": _door = pair[1]
			"--door-fraction":
				if not pair[1].is_valid_float(): return false
				_door_fraction = float(pair[1])
			"--distance-index":
				if not pair[1].is_valid_int(): return false
				_distance_index = int(pair[1])
			"--side":
				if not pair[1].is_valid_int(): return false
				_side = int(pair[1])
			"--listener-yaw":
				if not pair[1].is_valid_float(): return false
				_listener_yaw_deg = float(pair[1])
			_: return false
	return _scenario >= 0 and _scenario < AcousticLabGeometry.LABELS.size() and _mode >= 0 \
		and _mode < AcousticLab.MODES.size() and _seconds >= 2.0 and _seconds <= 30.0 \
		and _door in ["default", "open", "closed"] \
		and (_door_fraction == -1.0 or (_door_fraction >= 0.0 and _door_fraction <= 1.0 and _door == "default")) \
		and _distance_index >= 0 and _distance_index < AcousticLabGeometry.DISTANCES.size() \
		and _side >= -1 and _side <= 1 and is_finite(_listener_yaw_deg) \
		and DirAccess.dir_exists_absolute(_output) \
		and DirAccess.get_files_at(_output).is_empty() and DirAccess.get_directories_at(_output).is_empty()


func _capture_response() -> void:
	_lab.feedback.reset()
	await create_timer(0.5).timeout
	_capture.clear_buffer()
	var discarded_before := _capture.get_discarded_frames()
	await create_timer(BASELINE_SECONDS).timeout
	var baseline := _capture.get_buffer(_capture.get_frames_available())
	var rate := int(AudioServer.get_mix_rate())
	var clip := _impulse(rate)
	var bank := AudioStreamRandomizer.new()
	bank.random_pitch = 1.0
	bank.random_volume_offset_db = 0.0
	bank.add_stream(0, clip, 1.0)
	_capture.clear_buffer()
	var started := Time.get_ticks_usec()
	var pushed_before_submit := _capture.get_pushed_frames()
	var mix_since_last := AudioServer.get_time_since_last_mix()
	var mix_to_next := AudioServer.get_time_to_next_mix()
	_lab.feedback._play_reflective_shot(bank, 1.0, 1.0, _lab.geometry.source_position)
	await create_timer(_seconds).timeout
	var samples := _capture.get_buffer(_capture.get_frames_available())
	var elapsed := Time.get_ticks_usec() - started
	var dropped := _capture.get_discarded_frames() - discarded_before
	if baseline.is_empty() or samples.is_empty() or dropped != 0:
		_fail("Capture missing frames (baseline %d, response %d, discarded %d)" % [baseline.size(), samples.size(), dropped])
		return
	var renderer := LabEarlyReflections.existing(_lab)
	var metadata := _metadata(rate, baseline.size(), samples.size(), elapsed)
	metadata["timing"] = {"capture_pushed_before_submit": pushed_before_submit,
		"capture_pushed_after_read": _capture.get_pushed_frames(),
		"audio_server_since_last_mix_s": mix_since_last, "audio_server_to_next_mix_s": mix_to_next,
		"driver_output_latency_s": AudioServer.get_output_latency(), "driver": AudioServer.get_driver_name(),
		"absolute_event_to_output_valid": false, "reason": "not synchronized to hardware or sample clock"}
	metadata["discarded_frames"] = dropped
	metadata["diagnostics"] = renderer.diagnostics() if renderer != null else {}
	metadata["paths"] = renderer.last_paths if renderer != null else []
	metadata["late"] = renderer.last_late if renderer != null else {}
	if not _store("baseline.f32le", baseline.to_byte_array()) \
		or not _store("response.f32le", samples.to_byte_array()) \
		or not _store("stimulus.s16le", clip.data) \
		or not _store("metadata.json", JSON.stringify(metadata, "  ").to_utf8_buffer()):
		_fail("Cannot write complete measurement")
		return
	_lab.queue_free()
	await process_frame
	await create_timer(0.25).timeout
	print("IMPULSE %s — %d frames @ %d Hz, %d discarded" % [_output, samples.size(), rate, dropped])
	quit()


func _impulse(rate: int) -> AudioStreamWAV:
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = rate
	clip.stereo = false
	var pcm := PackedByteArray()
	pcm.resize(roundi(CLIP_SECONDS * rate) * 2)
	pcm.encode_s16(roundi(IMPULSE_OFFSET_SECONDS * rate) * 2, IMPULSE_AMPLITUDE)
	clip.data = pcm
	return clip


func _metadata(rate: int, baseline_frames: int, frames: int, elapsed: int) -> Dictionary:
	return {"schema_version": 1, "backend": "gdscript_a3_reference", "sample_format": "f32le_interleaved_stereo",
		"capture_bus": "Effects/pre_limiter", "sample_rate_hz": rate, "baseline_frames": baseline_frames,
		"response_frames": frames, "requested_capture_seconds": _seconds, "elapsed_usec": elapsed,
		"stimulus_format": "s16le_mono", "stimulus_amplitude_s16": IMPULSE_AMPLITUDE,
		"stimulus_offset_frames": roundi(IMPULSE_OFFSET_SECONDS * rate), "stimulus_frames": roundi(CLIP_SECONDS * rate),
		"scenario_index": _scenario, "mode_index": _mode, "mode_label": AcousticLab.MODES[_mode],
		"geometry": _lab.geometry.snapshot(), "fixtures": _lab.geometry.fixture_snapshot(),
		"source_m": AcousticLabGeometry._xyz(_lab.geometry.source_position),
		"listener_m": AcousticLabGeometry._xyz(_lab.geometry.listener_position()),
		"listener_forward": AcousticLabGeometry._xyz(-_lab.camera.global_basis.z),
		"listener_up": AcousticLabGeometry._xyz(_lab.camera.global_basis.y),
		"mix": LabAudioMix.snapshot(), "os": OS.get_name(), "cpu": OS.get_processor_name(),
		"godot": Engine.get_version_info().string, "logical_cpus": OS.get_processor_count()}


func _store(name: String, data: PackedByteArray) -> bool:
	var file := FileAccess.open(_output.path_join(name), FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(data)
	file.flush()
	return file.get_error() == OK


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
