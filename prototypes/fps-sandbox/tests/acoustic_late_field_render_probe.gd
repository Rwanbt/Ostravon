extends "res://tests/acoustic_late_field_test.gd"
## Real-time Dummy capture of the actual geometry-selected wet-only route.

var _capture: AudioEffectCapture
var _renderer: LabEarlyReflections
var _emitter: Node3D


func _run() -> void:
	root.audio_listener_enable_3d = true
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = LISTENER
	camera.current = true
	_emitter = Node3D.new()
	root.add_child(_emitter)
	_emitter.position = SOURCE
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	LabEarlyReflections.set_enabled(_emitter, false)
	LabEarlyReflections.set_detours_enabled(_emitter, false)
	LabEarlyReflections.set_late_enabled(_emitter, true)
	_renderer = LabEarlyReflections.acquire(_emitter)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 3.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Effects"), _capture)
	var clip := _pulse()
	var raw := clip.data
	var empty := await _measure(clip)
	_room(&"concrete")
	await _sync()
	var closed := await _measure(clip)
	_expect(empty.energy < 0.000001 and closed.energy > 0.001, "A genuine late return requires connected geometry")
	_expect(closed.tail > 0.00001 and closed.duration_ms > 80.0,
		"Native wet output continues well after the 20 ms source pulse")
	_expect(closed.peak < db_to_linear(-1.0), "Late return stays below the Effects ceiling")
	for wall in _walls:
		wall.set_meta(CombatSurface.META, &"fabric")
	var fabric := await _measure(clip)
	_expect(fabric.energy < closed.energy * 0.25, "Absorbent room reduces the rendered late energy")
	for wall in _walls:
		wall.set_meta(CombatSurface.META, &"wood")
	var wood := await _measure(clip)
	_expect(wood.energy > fabric.energy and wood.energy < closed.energy
		and wood.duration_ms < closed.duration_ms, "Wood returns an audible but shorter tail than concrete")
	for wall in _walls:
		wall.set_meta(CombatSurface.META, &"concrete")
	for index in 3:
		_walls.pop_back().free()
	await _sync()
	var open := await _measure(clip)
	_expect(open.energy < closed.energy * 0.6, "Open geometry leaks late energy in the actual mixer")
	_clear()
	_room(&"concrete")
	await _sync()
	var trim := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Gunshots"))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"Gunshots"), trim - 6.0)
	var quieter := await _measure(clip)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"Gunshots"), trim)
	_expect(absf(quieter.energy / maxf(closed.energy, 0.000001) - db_to_linear(-6.0)) < 0.04,
		"Late return obeys the Gunshots trim")
	LabEarlyReflections.set_late_enabled(_emitter, false)
	var bypass := await _measure(clip)
	_expect(not bypass.submitted and bypass.energy < closed.energy * 0.001 and clip.data == raw,
		"Bypass submits no new late input; residual DSP tail is negligible and source PCM unchanged")
	print("LATE_CAPTURE closed=%s open=%s wood=%s fabric=%s bypass=%s" % [closed, open, wood, fabric, bypass])
	_renderer.free()
	_emitter.free()
	camera.free()
	_clear()
	await create_timer(0.2).timeout
	print("Late field render: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _measure(clip: AudioStreamWAV) -> Dictionary:
	# Let the preceding native tail decay rather than cutting the DSP state.
	await create_timer(1.0).timeout
	_capture.clear_buffer()
	var submitted := _renderer.submit(_emitter, SOURCE, clip, -12.0, 1.0)
	await create_timer(1.0).timeout
	var samples := _capture.get_buffer(_capture.get_frames_available())
	var energy := 0.0
	var tail := 0.0
	var peak := 0.0
	var first := -1
	var last := -1
	var rate := AudioServer.get_mix_rate()
	for sample in samples:
		peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
	var threshold := maxf(peak * 0.01, 0.000001)
	for index in samples.size():
		var sample := samples[index]
		var value := maxf(absf(sample.x), absf(sample.y))
		energy += sample.length_squared()
		if value > threshold:
			if first < 0:
				first = index
			last = index
		if first >= 0 and index - first > rate * 0.08:
			tail += sample.length_squared()
	return {"energy": sqrt(energy), "tail": sqrt(tail), "peak": peak, "submitted": submitted,
		"duration_ms": float(last - first) * 1000.0 / rate}


func _pulse() -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 48000
	var rng := RandomNumberGenerator.new()
	rng.seed = 19031
	var pcm := PackedByteArray()
	pcm.resize(960 * 2)
	for index in 960:
		pcm.encode_s16(index * 2, rng.randi_range(-10000, 10000))
	stream.data = pcm
	return stream
