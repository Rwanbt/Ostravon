extends SceneTree
## Real-time Dummy capture comparing legacy 2D and synchronized centered 3D dry shots.

var _checks := 0
var _failed := 0
var capture: AudioEffectCapture
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	root.audio_listener_enable_3d = true
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	var local := GunplayFeedback.new()
	root.add_child(local)
	var a := AudioStreamPlayer.new()
	root.add_child(a)
	a.bus = &"Gunshots"
	a.volume_db = -11.0
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	LabEarlyReflections.set_enabled(local,false)
	LabEarlyReflections.set_detours_enabled(local,false)
	capture = AudioEffectCapture.new()
	capture.buffer_length = 2.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Effects"), capture)
	for bank_name: StringName in [&"pistol_shot",&"smg_shot"]:
		for clip: AudioStream in RecordedAudio.BANKS[bank_name]:
			a.stream = clip
			await create_timer(0.13).timeout
			capture.clear_buffer()
			a.play()
			await create_timer(0.8).timeout
			var old := measure()
			a.stop()
			await create_timer(0.13).timeout
			capture.clear_buffer()
			var bank := AudioStreamRandomizer.new()
			bank.random_pitch = 1.0
			bank.random_volume_offset_db = 0.0
			bank.add_stream(0,clip,1.0)
			local._play_reflective_shot(bank,1.0,1.0,Vector3(0,0,-0.35))
			await create_timer(0.8).timeout
			var new := measure()
			local.reset()
			var ratios := Vector3(new.x / maxf(old.x, 0.000001), new.y / maxf(old.y, 0.000001),
				new.z / maxf(old.z, 0.000001))
			print(clip.resource_path, " peak_ratio=", ratios.x,
				" energy_ratio=", ratios.y, " attack_ratio=", ratios.z)
			_checks += 1
			var passed := old.x > 0.1 and (ratios - Vector3.ONE).abs().length() < 0.02
			_failed += int(not passed)
			print("%s: Recorded dry shot remains equivalent" % ("PASS" if passed else "FAIL"))
	local.free()
	a.free()
	camera.free()
	await create_timer(0.15).timeout
	print("Dry shot equivalence: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))

func measure() -> Vector3:
	var samples := capture.get_buffer(capture.get_frames_available())
	var peak := 0.0
	var energy := 0.0
	var attack := 0.0
	var onset := -1
	for i in samples.size():
		var amplitude := maxf(absf(samples[i].x),absf(samples[i].y))
		peak = maxf(peak,amplitude)
		energy += samples[i].length_squared()
		if onset < 0 and amplitude > 0.001:
			onset = i
		if onset >= 0 and i < onset + int(AudioServer.get_mix_rate()*0.01):
			attack = maxf(attack,amplitude)
	return Vector3(peak,sqrt(energy),attack)
