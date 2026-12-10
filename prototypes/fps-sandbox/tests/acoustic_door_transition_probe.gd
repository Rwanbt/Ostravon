extends SceneTree
## Moving geometry, real continuous A2 voice, and a captured return to the
## starting state. This is not a continuous indirect-propagation claim.

const HOLD_TICKS := 60
const MOVE_TICKS := 120
const GAIN_DB := -24.0
const TOTAL_TICKS := HOLD_TICKS * 3 + MOVE_TICKS * 2
var _lab: AcousticLab
var _voice: LabOcclusionVoice
var _capture: AudioEffectCapture
var _output := ""
var _rows: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].begins_with("--out="):
		_fail("Expected --out=/empty/directory")
		return
	_output = args[0].trim_prefix("--out=")
	if not DirAccess.dir_exists_absolute(_output) or not DirAccess.get_files_at(_output).is_empty() \
		or not DirAccess.get_directories_at(_output).is_empty():
		_fail("Output directory must exist and be empty")
		return
	if Engine.physics_ticks_per_second != 60 or change_scene_to_file("res://labs/acoustic_lab/acoustic_lab.tscn") != OK:
		_fail("Expected 60Hz lab")
		return
	await scene_changed
	_lab = current_scene as AcousticLab
	root.audio_listener_enable_3d = true
	_lab.select_scenario(AcousticLabGeometry.Scenario.NARROW_DOOR)
	_lab.select_mode(AcousticLab.Mode.OCCLUSION)
	_lab.camera.position = Vector3(3.0, 1.4, 0.0)
	_lab.geometry.set_door_fraction(0.0)
	_setup_voice()
	await physics_frame
	await physics_frame
	_voice.queue_cue()
	await create_timer(0.6).timeout
	_capture.clear_buffer()
	var discarded_before := _capture.get_discarded_frames()
	var start_frame := _capture.get_pushed_frames()
	var started := Time.get_ticks_usec()
	for tick in TOTAL_TICKS:
		await physics_frame
		_lab.geometry.set_door_fraction(_fraction(tick))
		if tick % 6 == 0:
			_rows.append({"tick": tick, "wall_usec": Time.get_ticks_usec() - started,
				"capture_frame_cursor": _capture.get_pushed_frames() - start_frame,
				"fraction": _fraction(tick), "direct_loss_db": _voice.occlusion_loss_db,
				"occlusion_surface": str(_voice.occlusion_surface)})
	var data := _capture.get_buffer(_capture.get_frames_available())
	var elapsed := Time.get_ticks_usec() - started
	var rate := int(AudioServer.get_mix_rate())
	var discarded := _capture.get_discarded_frames() - discarded_before
	var report := _report(data, rate, discarded, elapsed)
	if not _save("response.f32le", data.to_byte_array()) or not _save("report.json", JSON.stringify(report, "  ").to_utf8_buffer()):
		_fail("Cannot write transition evidence")
		return
	_voice.cancel_cue()
	_lab.queue_free()
	await process_frame
	await create_timer(0.25).timeout
	print("DOOR TRANSITION valid=%s closed/open/reclosed=%s frames=%d" % [report.valid, report.plateau_energy, data.size()])
	quit(int(not report.valid))


func _setup_voice() -> void:
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	var bus := AudioServer.get_bus_index(&"Effects")
	AudioServer.set_bus_volume_db(bus, 0.0)
	for index in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, index) is AudioEffectCapture:
			AudioServer.set_bus_effect_enabled(bus, index, false)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 12.0
	AudioServer.add_bus_effect(bus, _capture, 0)
	_voice = LabOcclusionVoice.new()
	LabSpatialAudio.configure(_voice, &"Gunshots")
	_lab.add_child(_voice)
	_voice.position = Vector3(3.0, 1.4, -10.0)
	_voice.set_nominal_gain(GAIN_DB)
	var rate := int(AudioServer.get_mix_rate())
	var clip := AudioStreamWAV.new()
	clip.mix_rate = rate
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
	clip.loop_end = rate
	var pcm := PackedByteArray()
	pcm.resize(rate * 2)
	for index in rate:
		var time := float(index) / rate
		pcm.encode_s16(index * 2, roundi(2048.0 * (sin(TAU * 500.0 * time) + sin(TAU * 4000.0 * time))))
	clip.data = pcm
	_voice.stream = clip


static func _fraction(tick: int) -> float:
	if tick < HOLD_TICKS:
		return 0.0
	tick -= HOLD_TICKS
	if tick < MOVE_TICKS:
		return float(tick) / MOVE_TICKS
	tick -= MOVE_TICKS
	if tick < HOLD_TICKS:
		return 1.0
	tick -= HOLD_TICKS
	if tick < MOVE_TICKS:
		return 1.0 - float(tick) / MOVE_TICKS
	return 0.0


static func _energy(data: PackedVector2Array, rate: int, from_s: float, to_s: float) -> float:
	var start := clampi(roundi(from_s * rate), 0, data.size())
	var stop := clampi(roundi(to_s * rate), start, data.size())
	var total := 0.0
	for index in range(start, stop):
		var frame := data[index]
		total += frame.length_squared()
	return total / float(stop - start) if stop > start else 0.0


func _report(data: PackedVector2Array, rate: int, discarded: int, elapsed: int) -> Dictionary:
	# Interior of each one-second plateau, excluding motion and smoother settle.
	# The capture clock is not synchronized to the wall clock, so reject
	# appreciable drift instead of silently shifting the windows.
	var closed := _energy(data, rate, 0.35, 0.8)
	var opened := _energy(data, rate, 3.35, 3.8)
	var reclosed := _energy(data, rate, 6.35, 6.8)
	var drift := float(data.size()) / rate - elapsed / 1000000.0
	var valid := discarded == 0 and absf(drift) < 0.25 and closed > 0.0 and opened > closed * 1.5 \
		and reclosed > 0.0 and absf(10.0 * log(reclosed / closed) / log(10.0)) < 1.5
	return {"schema_version": 1, "backend": "gdscript_a3_reference", "valid": valid,
		"scope": "continuous direct A2 only, moving narrow fixture", "capture_bus": "Effects/pre_limiter",
		"sample_rate_hz": rate, "frames": data.size(), "discarded_frames": discarded, "elapsed_usec": elapsed,
		"capture_clock_minus_wall_s": drift, "plateau_energy": [closed, opened, reclosed],
		"geometry_samples": _rows, "fixtures": _lab.geometry.fixture_snapshot(),
		"absolute_latency_valid": false, "note": "capture frame cursors are block-quantized; plateau comparison only"}


func _save(name: String, data: PackedByteArray) -> bool:
	var file := FileAccess.open(_output.path_join(name), FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(data)
	file.flush()
	return file.get_error() == OK


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
