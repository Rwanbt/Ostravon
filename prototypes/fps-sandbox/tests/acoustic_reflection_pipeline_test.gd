extends SceneTree

var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_pcm()
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 1.4, 0)
	camera.current = true
	var local := GunplayFeedback.new()
	root.add_child(local)
	var bank := AudioStreamRandomizer.new()
	bank.add_stream(0, RecordedAudio.BANKS[&"pistol_shot"][0], 1.0)
	bank.random_pitch = 1.0
	bank.random_volume_offset_db = 0.0
	LabEarlyReflections.set_detours_enabled(local, false)
	LabEarlyReflections.set_materials_enabled(local, false)
	var renderer := LabEarlyReflections.acquire(local)
	var profile: Dictionary = LabSpatialAudio.PROFILES[&"Gunshots"]
	var paths: Array[Dictionary] = [
		{"length_m": 2.0, "surface": &"metal"},
		{"length_m": 2.0, "surface": &"concrete"},
		{"length_m": 2.0, "surface": &"fabric"},
		{"length_m": 300.0, "surface": &"metal"},
	]
	var ranked := renderer._rank_paths(paths, profile)
	var amplitude := 0.0
	for path in ranked:
		amplitude += float(path.amplitude)
	_expect(ranked.size() == 2 and ranked[0].surface == &"metal"
		and ranked[1].surface == &"concrete" and amplitude <= 0.50001,
		"Strongest bounded paths respect the combined amplitude cap")
	_expect(paths[0].has("amplitude") == false, "Ranking does not mutate geometric paths")

	local._play_reflective_shot(bank, 1.0, 1.0, Vector3(0, 1.4, -1))
	var dry := local._direct_shot_voices[0] as AudioStreamPlayer3D
	_expect(LabEarlyReflections.reserved(dry), "Direct voice is reserved before physics sampling")
	LabEarlyReflections.set_enabled(local, false)
	await _frames(3)
	_expect(dry.playing and not LabEarlyReflections.reserved(dry)
		and renderer.rendered_paths == 0, "Bypassing pending reflection work still starts the direct sound")
	local.reset()
	LabEarlyReflections.set_enabled(local, true)
	local._play_reflective_shot(bank, 1.0, 1.0, Vector3(0, 1.4, -1))
	local.reset()
	await _frames(3)
	_expect(not dry.playing and renderer._events.is_empty(),
		"Reset cancels a reserved shot before it can produce stale sound")

	# Fill only the optional geometry queue; a real shot must fall back
	# to the direct renderer rather than waiting behind it.
	for index in LabEarlyReflections.MAX_PENDING_EVENTS:
		renderer.submit(local, Vector3(0, 1.4, -1), bank.get_stream(0), -11.0, 1.0)
	local._play_reflective_shot(bank, 1.0, 1.0, Vector3(0, 1.4, -1))
	_expect(dry.playing and not LabEarlyReflections.reserved(dry),
		"Full reflection queue never suppresses a direct shot")
	await _frames(3)
	_expect(renderer.max_rays_per_tick <= LabEarlyReflections.MAX_EVENTS_PER_TICK * 18
		and renderer._events.is_empty(), "Budget overflow is discarded rather than replayed as late echoes")
	local.reset()
	local.free()
	camera.free()
	renderer.free()
	OS.delay_msec(150)
	await process_frame
	print("Reflection pipeline: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _check_pcm() -> void:
	var all_pcm := true
	for bank: StringName in [&"pistol_shot", &"smg_shot"]:
		for stream: AudioStream in RecordedAudio.BANKS[bank]:
			all_pcm = all_pcm and stream is AudioStreamWAV and stream.format == AudioStreamWAV.FORMAT_16_BITS and not stream.stereo
	_expect(all_pcm, "Every recorded gunshot uses lossless PCM for delayed paths")
	var pulse := AudioStreamWAV.new()
	pulse.format = AudioStreamWAV.FORMAT_16_BITS
	pulse.mix_rate = 48000
	pulse.stereo = true
	pulse.data = PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8])
	var delayed := LabEarlyReflections.delayed_pcm(pulse, 0.012, 1.25)
	var prefix := roundi(0.012 * 48000.0 * 1.25) * 4
	_expect(delayed != null and delayed.data.size() == prefix + pulse.data.size()
		and delayed.stereo and delayed.mix_rate == pulse.mix_rate,
		"PCM pre-delay accounts for sample rate, pitch and stereo frame width")
	var silence := true
	for index in prefix:
		silence = silence and delayed.data[index] == 0
	_expect(silence and delayed.data.slice(prefix) == pulse.data,
		"Delayed copy adds only silence and preserves exact original samples")
	_expect(is_equal_approx((delayed.get_length() - pulse.get_length()) / 1.25, 0.012),
		"Pitch-corrected pre-delay has the desired duration")
	_expect(LabEarlyReflections.delayed_pcm(pulse, 1.0, 1.0) == null
		and LabEarlyReflections.delayed_pcm(pulse, 0.01, 0.0) == null,
		"Out-of-budget or invalid delay is rejected")
	pulse.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_expect(LabEarlyReflections.delayed_pcm(pulse, 0.01, 1.0) == null, "Looped streams do not produce invalid delayed copies")


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
