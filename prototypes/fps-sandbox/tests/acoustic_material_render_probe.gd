extends SceneTree

var _checks := 0
var _failed := 0
var _feedback: GunplayFeedback
var _source: Node3D
var _wall: StaticBody3D
var _bank: AudioStreamRandomizer
var _capture: AudioEffectCapture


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
	_wall = _box(Vector3(5.1, 1.4, -5), Vector3(0.2, 4, 14), &"metal")
	var blocker := _box(Vector3(0, 1.4, -5), Vector3(2, 4, 0.3), &"concrete")
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	LabEarlyReflections.set_detours_enabled(_feedback, false)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 2.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Effects"), _capture)
	var dry := await _measure(&"metal", false)
	var metal := await _measure(&"metal")
	var stone := await _measure(&"stone")
	var fabric := await _measure(&"fabric")
	var renderer := LabEarlyReflections.existing(_feedback)
	_expect(metal.energy > fabric.energy * 1.5 and metal.peak > fabric.peak,
		"Metal and fabric have measurably different reflected signal with identical geometry")
	_expect(stone.paths == 2 and stone.scattered == 1, "Rough stone renders two directional arrivals")
	_expect(metal.scattered == 1 and stone.scattered_amplitude > metal.scattered_amplitude,
		"Stone redistributes more of the retained signal toward the sampled non-specular path")
	_expect(metal.right > metal.left and stone.right > stone.left,
		"Material reflections still arrive from the reflecting side")
	_expect(fabric.energy > dry.energy, "Absorbent fabric retains a small indirect contribution")
	var raw: PackedByteArray = _bank.get_stream(0).data
	_expect(raw == RecordedAudio.BANKS[&"pistol_shot"][0].data,
		"Material rendering retains the original recording")
	LabEarlyReflections.set_materials_enabled(_feedback, false)
	var legacy := await _measure(&"stone")
	_expect(legacy.paths == 1 and legacy.scattered == 0,
		"Material A/B restores the original specular-only solver")
	LabEarlyReflections.set_materials_enabled(_feedback, true)
	var restored := await _measure(&"stone")
	_expect(restored.paths == stone.paths and absf(restored.energy - stone.energy) < 0.015,
		"Material A/B is reversible")
	LabEarlyReflections.set_cache_enabled(_feedback, false)
	var uncached := await _measure(&"stone")
	LabEarlyReflections.set_cache_enabled(_feedback, true)
	await _measure(&"stone")
	var hits := renderer._delay_cache.hits
	var cached := await _measure(&"stone")
	_expect(renderer._delay_cache.hits > hits and cached.paths == uncached.paths
		and absf(cached.peak - uncached.peak) < 0.001
		and absf(cached.left - uncached.left) < 0.015
		and absf(cached.right - uncached.right) < 0.015,
		"Warm PCM reuse preserves captured peak, directional energy and path count")
	print("CACHE_CAPTURE uncached_peak=%.6f cached_peak=%.6f uncached_energy=%.6f cached_energy=%.6f" %
		[uncached.peak, cached.peak, uncached.energy, cached.energy])
	print("MATERIAL_CAPTURE dry=%.6f metal=%.6f stone=%.6f fabric=%.6f" %
		[dry.peak, metal.peak, stone.peak, fabric.peak])
	print("MATERIAL_ENERGY dry=%.6f metal=%.6f stone=%.6f fabric=%.6f" %
		[dry.energy, metal.energy, stone.energy, fabric.energy])
	await _check_spectral_response(renderer)
	_feedback.reset()
	_feedback.free()
	_source.free()
	_wall.free()
	blocker.free()
	camera.free()
	renderer.free()
	await create_timer(0.2).timeout
	print("Material render: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _measure(surface: StringName, enabled: bool = true) -> Dictionary:
	_feedback.reset()
	_wall.set_meta(CombatSurface.META, surface)
	LabEarlyReflections.set_enabled(_feedback, enabled)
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
		"Material capture stays within Effects limiter")
	var renderer := LabEarlyReflections.existing(_feedback)
	var paths: Array = renderer.last_paths if renderer != null else []
	var scattered := 0
	var scattered_amplitude := 0.0
	for path: Dictionary in paths:
		if path.get("mode") == &"scattered":
			scattered += 1
			scattered_amplitude += float(path.amplitude)
	return {"peak": peak, "energy": sqrt(energy.x + energy.y),
		"left": sqrt(energy.x), "right": sqrt(energy.y), "paths": paths.size(),
		"scattered": scattered, "scattered_amplitude": scattered_amplitude}


## Exercise actual geometrically selected wet voices, not just the filter in
## isolation. The two tones have identical input amplitude and duration.
func _check_spectral_response(renderer: LabEarlyReflections) -> void:
	var low := _tone(250.0)
	var high := _tone(6000.0)
	var metal_low := await _wet_energy(renderer, &"metal", low)
	var metal_high := await _wet_energy(renderer, &"metal", high)
	var fabric_low := await _wet_energy(renderer, &"fabric", low)
	var fabric_high := await _wet_energy(renderer, &"fabric", high)
	var metal_ratio := metal_high / maxf(metal_low, 0.000001)
	var fabric_ratio := fabric_high / maxf(fabric_low, 0.000001)
	_expect(metal_low > 0.01 and fabric_low > 0.01 and metal_ratio > 0.5,
		"Both materials retain low frequencies and metal retains substantial highs")
	_expect(fabric_ratio < metal_ratio * 0.5,
		"Fabric preferentially absorbs highs on real reflected paths, independently of broadband gain")
	print("MATERIAL_SPECTRUM high_low_metal=%.6f high_low_fabric=%.6f" % [metal_ratio, fabric_ratio])


func _wet_energy(renderer: LabEarlyReflections, surface: StringName, clip: AudioStreamWAV) -> float:
	_feedback.reset()
	_wall.set_meta(CombatSurface.META, surface)
	await create_timer(0.15).timeout
	_capture.clear_buffer()
	# No direct voice: isolate the indirect contribution in the real mixer.
	_expect(renderer.submit(_feedback, _feedback._world_audio.global_position, clip, -18.0, 1.0),
		"Spectral probe submits a wet-only event")
	await create_timer(0.65).timeout
	var samples := _capture.get_buffer(_capture.get_frames_available())
	var energy := 0.0
	for sample in samples:
		energy += sample.length_squared()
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


func _box(position: Vector3, size: Vector3, surface: StringName) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = position
	body.set_meta(CombatSurface.META, surface)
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
