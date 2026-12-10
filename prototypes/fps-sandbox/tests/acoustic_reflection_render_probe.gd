extends SceneTree

var _checks := 0
var _failed := 0
var _feedback: GunplayFeedback
var _source: Node3D
var _renderer: LabEarlyReflections
var _wall: StaticBody3D
var _capture: AudioEffectCapture
var _bank: AudioStreamRandomizer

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
	LabEarlyReflections.set_detours_enabled(_feedback, false)
	LabEarlyReflections.set_materials_enabled(_feedback, false)
	_bank = AudioStreamRandomizer.new()
	_bank.add_stream(0, RecordedAudio.BANKS[&"pistol_shot"][0], 1.0)
	_bank.random_pitch = 1.0
	_bank.random_volume_offset_db = 0.0
	_wall = _box(Vector3(5.1, 1.4, -5), Vector3(0.2, 4, 14), &"concrete")
	var blocker := _box(Vector3(0, 1.4, -5), Vector3(2, 4, 0.3), &"concrete")
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 2.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Effects"), _capture)
	await _frames(3)
	var dry := await _measure(false)
	var reflected := await _measure(true)
	_renderer = LabEarlyReflections.existing(_feedback)
	_expect(_renderer != null and _renderer.last_paths.size() == 1, "One finite side-wall path survives the direct blocker")
	_expect(_renderer._slots.filter(func(slot): return slot.original != null).size() == 1,
		"One preallocated reflected voice is used")
	var wet := _renderer._slots[0].voice
	_expect(_renderer._slots[0].original == _feedback._world_audio.stream
		and _renderer._slots[0].original == _bank.get_stream(0)
		and is_equal_approx(wet.pitch_scale, _feedback._world_audio.pitch_scale),
		"Direct and reflected voices share the exact recorded sample and pitch")
	_expect(wet.bus == &"Gunshots" and wet.attenuation_model == AudioStreamPlayer3D.ATTENUATION_DISABLED,
		"Reflections use the category trim and do not attenuate distance twice")
	_expect(wet.global_position.is_equal_approx(Vector3(5, 1.4, -5)), "Reflection arrives from the actual side-wall point")
	_expect(_renderer.last_paths[0].extra_delay_s > 0.012 and _renderer.last_paths[0].extra_delay_s < 0.013,
		"Reflected path computes the expected relative travel time")
	print("REFLECT dry_peak=%.6f wet_peak=%.6f dry_L=%.6f dry_R=%.6f wet_L=%.6f wet_R=%.6f" %
		[dry.peak, reflected.peak, dry.left, dry.right, reflected.left, reflected.right])
	_expect(reflected.peak > dry.peak * 1.3, "Reflected contribution remains present behind direct obstruction")
	_expect(reflected.right > reflected.left * 1.2, "Right-hand reflecting wall produces rightward arrival")
	_wall.position.x = -5.1
	await _frames(3)
	var left := await _measure(true)
	_expect(left.left > left.right * 1.2, "Moving the wall to the left reverses stereo arrival")
	_wall.position.x = 100.0
	await _frames(3)
	var empty := await _measure(true)
	_expect(_renderer.last_paths.is_empty(), "No reflection is scheduled after removing the wall")
	_expect(absf(empty.peak - dry.peak) < 0.003, "Removing the wall restores the direct-only signal")
	await _check_local_delay()
	_wall.position = Vector3(5.1, 1.4, -5)
	await _frames(3)
	LabEarlyReflections.set_enabled(_feedback, true)
	var before := _renderer.dropped_events
	for index in 40:
		_renderer.submit(_feedback, _feedback._world_audio.global_position, _bank.get_stream(0), -11.0, 1.0)
	_expect(_renderer._events.size() == LabEarlyReflections.MAX_PENDING_EVENTS
		and _renderer.dropped_events > before, "Pending event queue is bounded")
	await _frames(12)
	_expect(_renderer.max_rays_per_tick <= 36 and _renderer._slots.size() <= LabEarlyReflections.MAX_VOICES,
		"Global per-scene reflection query and voice caps hold under burst load")
	LabEarlyReflections.set_enabled(_feedback, false)
	_expect(_renderer._events.is_empty() and not _renderer.is_physics_processing(),
		"Independent reflection bypass cancels pending indirect work")
	_feedback.reset()
	await _frames(3)
	_feedback.free()
	_source.free()
	_wall.free()
	blocker.free()
	camera.free()
	_renderer.free()
	await create_timer(0.2).timeout
	print("Reflection render: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))

func _measure(enabled: bool) -> Dictionary:
	_feedback.reset()
	LabEarlyReflections.set_enabled(_feedback, enabled)
	await create_timer(0.15).timeout
	_capture.clear_buffer()
	_feedback._play_reflective_shot(_bank, 1.0, 1.0, _feedback._world_audio.global_position)
	await create_timer(0.75).timeout
	var frames := _capture.get_frames_available()
	var samples := _capture.get_buffer(frames) if frames > 0 else PackedVector2Array()
	var peak := 0.0
	var energy := Vector2.ZERO
	for sample in samples:
		peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
		energy += sample * sample
	_expect(frames > 0 and peak <= db_to_linear(-1.0) + 0.015, "Capture remains within the existing Effects limiter")
	return {"peak": peak, "left": sqrt(energy.x), "right": sqrt(energy.y)}

func _check_local_delay() -> void:
	# A short synthetic pulse and a distant wall separate the two arrivals.
	# Capture the actual mixed output rather than the scheduled deadline.
	_wall.position = Vector3(25.1, 1.4, -5)
	var local := GunplayFeedback.new()
	root.add_child(local)
	var pulse := AudioStreamWAV.new()
	pulse.format = AudioStreamWAV.FORMAT_16_BITS
	pulse.mix_rate = 48000
	var pcm := PackedByteArray()
	pcm.resize(480 * 2)
	for frame in 480:
		var envelope := sin(PI * frame / 479.0)
		pcm.encode_s16(frame * 2, int(sin(TAU * 1000.0 * frame / 48000.0) * envelope * 20000.0))
	pulse.data = pcm
	var bank := AudioStreamRandomizer.new()
	bank.add_stream(0, pulse, 1.0)
	bank.random_pitch = 1.0
	bank.random_volume_offset_db = 0.0
	LabEarlyReflections.set_enabled(local, true)
	await create_timer(0.15).timeout
	_capture.clear_buffer()
	local._play_reflective_shot(bank, 1.0, 1.0, Vector3(0, 1.4, -0.35))
	await create_timer(0.55).timeout
	var samples := _capture.get_buffer(_capture.get_frames_available())
	var rate := AudioServer.get_mix_rate()
	var first_index := -1
	var second_index := -1
	var first_peak := 0.0
	var first_peak_index := -1
	var second_peak := 0.0
	for index in samples.size():
		var amplitude := maxf(absf(samples[index].x), absf(samples[index].y))
		if first_index < 0 and amplitude > 0.002:
			first_index = index
		if first_index >= 0:
			if index < first_index + int(rate * 0.05):
				if amplitude > first_peak:
					first_peak = amplitude
					first_peak_index = index
			elif amplitude > second_peak:
				second_peak = amplitude
				second_index = index
	var expected := (sqrt(50.0 * 50.0 + 0.35 * 0.35) - 0.35) / 343.0
	var measured := (second_index - first_peak_index) / float(rate)
	print("TIMING expected=%.3f ms measured=%.3f ms direct_peak=%.6f reflected_peak=%.6f" %
		[expected * 1000.0, measured * 1000.0, first_peak, second_peak])
	_expect(first_index >= 0 and second_index > first_index and first_peak > 0.02 and second_peak > 0.002,
		"Local non-positioned shot has a distinct audible environmental reflection")
	_expect(absf(measured - expected) < 0.015,
		"Captured reflection delay follows the geometric path within frame and mixer tolerance")
	var local_voice := local._direct_shot_voices[0] as AudioStreamPlayer3D
	_expect(local_voice.stream == pulse and local_voice.bus == &"Gunshots"
		and local_voice.panning_strength == 0.0,
		"Local dry shot remains centered with its original sample and category bus")
	await _check_short_delay(local)

	LabEarlyReflections.set_enabled(local, false)
	var second_sample := AudioStreamWAV.new()
	second_sample.data = pcm
	second_sample.format = AudioStreamWAV.FORMAT_16_BITS
	second_sample.mix_rate = 48000
	bank.add_stream(1, second_sample, 1.0)
	var previous: AudioStream = null
	var varied := true
	for index in 20:
		var selection := local._pick_shot(bank, 1.0)
		varied = varied and selection.clip != previous
		previous = selection.clip
	_expect(varied, "Shared selection avoids consecutive repetition in the same recorded bank")
	for index in 20:
		local._play_reflective_shot(bank, 1.0, 1.0, Vector3(0, 1.4, -0.35))
	_expect(local._direct_shot_voices.size() == GunplayFeedback.SHOT_POLYPHONY,
		"Automatic local fire retains overlapping voices within the original polyphony limit")
	local.reset()
	_expect(local._direct_shot_voices.all(func(voice: Node): return not voice.playing),
		"Reset stops every pooled direct voice")
	local.free()
	await create_timer(0.15).timeout


func _check_short_delay(local: GunplayFeedback) -> void:
	# Two-millisecond pulse: separate dry and wet even for a nearby wall.
	_wall.position = Vector3(2.3, 1.4, -5)
	local.reset()
	await create_timer(0.15).timeout
	var pulse := AudioStreamWAV.new()
	pulse.format = AudioStreamWAV.FORMAT_16_BITS
	pulse.mix_rate = 48000
	var pcm := PackedByteArray()
	pcm.resize(96 * 2)
	for frame in 96:
		pcm.encode_s16(frame * 2, int(sin(TAU * 1000.0 * frame / 48000.0)
			* sin(PI * frame / 95.0) * 20000.0))
	pulse.data = pcm
	var bank := AudioStreamRandomizer.new()
	bank.add_stream(0, pulse, 1.0)
	bank.random_pitch = 1.0
	bank.random_volume_offset_db = 0.0
	_capture.clear_buffer()
	local._play_reflective_shot(bank, 1.0, 1.0, Vector3(0, 1.4, -0.35))
	await create_timer(0.55).timeout
	var samples := _capture.get_buffer(_capture.get_frames_available())
	var rate := AudioServer.get_mix_rate()
	var first_index := -1
	var dry_index := -1
	var wet_index := -1
	var dry_peak := 0.0
	var wet_peak := 0.0
	for index in samples.size():
		var amplitude := maxf(absf(samples[index].x), absf(samples[index].y))
		if first_index < 0 and amplitude > 0.002:
			first_index = index
		if first_index >= 0:
			if index < first_index + int(rate * 0.005):
				if amplitude > dry_peak:
					dry_peak = amplitude
					dry_index = index
			elif amplitude > wet_peak:
				wet_peak = amplitude
				wet_index = index
	var expected := (sqrt(4.4 * 4.4 + 0.35 * 0.35) - 0.35) / 343.0
	var measured := (wet_index - dry_index) / float(rate)
	print("EARLY expected=%.3f ms measured=%.3f ms dry=%.6f wet=%.6f" %
		[expected * 1000.0, measured * 1000.0, dry_peak, wet_peak])
	_expect(dry_index >= 0 and wet_index > dry_index and wet_peak > 0.01,
		"Nearby wall produces a separate early reflection in the mixed signal")
	_expect(absf(measured - expected) < 0.003,
		"Short early reflection retains its delay below the mix block duration")
	local.reset()


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame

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
