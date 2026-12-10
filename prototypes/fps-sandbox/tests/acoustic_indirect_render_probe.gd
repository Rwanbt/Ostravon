extends SceneTree
## Real-time Dummy capture of indirect sound through an offset doorway.

var _checks := 0
var _failed := 0
var _feedback: GunplayFeedback
var _source: Node3D
var _capture: AudioEffectCapture
var _bank: AudioStreamRandomizer
var _door: StaticBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.audio_listener_enable_3d = true
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 1.4, 0)
	camera.current = true
	_source = Node3D.new()
	root.add_child(_source)
	_source.position = Vector3(0, 0, -10)
	_feedback = GunplayFeedback.new()
	root.add_child(_feedback)
	_feedback.attach_observed_source(_source)
	_bank = AudioStreamRandomizer.new()
	_bank.add_stream(0, RecordedAudio.BANKS[&"pistol_shot"][0], 1.0)
	_bank.random_pitch = 1.0
	_bank.random_volume_offset_db = 0.0
	var left := _box(Vector3(-3.75, 1.4, -5), Vector3(12.5, 20, 0.3))
	var right := _box(Vector3(6.75, 1.4, -5), Vector3(6.5, 20, 0.3))
	_door = _box(Vector3(3, 26.4, -5), Vector3(1.05, 20, 0.4))
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	LabEarlyReflections.set_enabled(_feedback, false)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 2.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Effects"), _capture)
	var dry := await _measure(false)
	var opened := await _measure(true)
	var renderer := LabEarlyReflections.existing(_feedback)
	_expect(renderer.last_paths.size() == 1 and renderer.last_paths[0].kind == &"detour",
		"Only the indirect path contributes with reflections disabled")
	if not renderer.last_paths.is_empty():
		var path := renderer.last_paths[0]
		print("DOOR length=%.6f delay_ms=%.4f bend=%.4f cutoff=%s factor=%.5f" %
			[path.length_m, path.extra_delay_s * 1000, path.bend_rad, path.cutoff_hz, path.factor])
		_expect(path.point.is_equal_approx(Vector3(3, 1.4, -5)), "Sound arrives from the open doorway")
	_expect(opened.peak > dry.peak * 1.2 and opened.right > opened.left * 1.1,
		"Indirect sound increases level and arrives from the right-hand opening")
	_door.position.y = 1.4
	var closed := await _measure(true)
	_expect(renderer.last_paths.is_empty() and absf(closed.peak - dry.peak) < 0.003,
		"Closing the doorway removes the additional captured sound")
	_door.position.y = 26.4
	var reopened := await _measure(true)
	_expect(absf(reopened.peak - opened.peak) < 0.003,
		"Reopening the doorway restores the indirect sound")
	print("CAPTURE dry=%.6f open=%.6f closed=%.6f reopened=%.6f L=%.6f R=%.6f" %
		[dry.peak, opened.peak, closed.peak, reopened.peak, opened.left, opened.right])
	await _check_filter()
	_feedback.reset()
	LabEarlyReflections.set_detours_enabled(_feedback, false)
	_expect(not LabEarlyReflections.any_enabled(_feedback) and renderer.last_paths.is_empty(),
		"Independent bypass removes indirect paths")
	_feedback.free()
	_source.free()
	left.free()
	right.free()
	_door.free()
	camera.free()
	renderer.free()
	await create_timer(0.2).timeout
	print("Indirect render: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _measure(enabled: bool) -> Dictionary:
	_feedback.reset()
	LabEarlyReflections.set_detours_enabled(_feedback, enabled)
	await create_timer(0.15).timeout
	_capture.clear_buffer()
	_feedback._play_reflective_shot(_bank, 1.0, 1.0, _feedback._world_audio.global_position)
	await create_timer(0.85).timeout
	var samples := _capture.get_buffer(_capture.get_frames_available())
	var peak := 0.0
	var energy := Vector2.ZERO
	for sample in samples:
		peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
		energy += sample * sample
	_expect(not samples.is_empty() and peak <= db_to_linear(-1.0) + 0.015,
		"Output remains within the existing Effects limiter")
	return {"peak": peak, "left": sqrt(energy.x), "right": sqrt(energy.y)}


func _check_filter() -> void:
	var low := _tone(250.0)
	var high := _tone(6000.0)
	var raw := low.data
	var low_clear := await _tone_energy(low, &"Gunshots")
	var low_filtered := await _tone_energy(low, &"AcousticLP2200")
	var high_clear := await _tone_energy(high, &"Gunshots")
	var high_filtered := await _tone_energy(high, &"AcousticLP2200")
	var low_ratio := low_filtered / maxf(low_clear, 0.000001)
	var high_ratio := high_filtered / maxf(high_clear, 0.000001)
	print("NATIVE_FILTER 250Hz=%.6f 6000Hz=%.6f" % [low_ratio, high_ratio])
	_expect(low_ratio > 0.85 and high_ratio < 0.5,
		"Native low-pass preserves lows more than highs")
	_expect(low.data == raw, "Native filtering preserves the original resource")
	var trim := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Gunshots"))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"Gunshots"), trim - 6.0)
	var quieter := await _tone_energy(low, &"AcousticLP2200")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"Gunshots"), trim)
	_expect(absf(quieter / maxf(low_filtered, 0.000001) - db_to_linear(-6.0)) < 0.03,
		"Native filtered paths obey the Gunshots category trim")


func _tone_energy(stream: AudioStreamWAV, bus: StringName) -> float:
	var voice := AudioStreamPlayer.new()
	voice.bus = bus
	voice.stream = stream
	voice.volume_db = -18.0
	root.add_child(voice)
	await create_timer(0.15).timeout
	_capture.clear_buffer()
	voice.play()
	await create_timer(0.65).timeout
	var samples := _capture.get_buffer(_capture.get_frames_available())
	var energy := 0.0
	for sample in samples:
		energy += sample.length_squared()
	voice.free()
	return sqrt(energy)


func _tone(frequency: float) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 48000
	var pcm := PackedByteArray()
	pcm.resize(4800 * 2)
	for index in 4800:
		pcm.encode_s16(index * 2, roundi(sin(TAU * frequency * index / 48000.0) * 12000.0))
	stream.data = pcm
	return stream




func _box(position: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = position
	body.set_meta(CombatSurface.META, &"concrete")
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	root.add_child(body)
	return body


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
