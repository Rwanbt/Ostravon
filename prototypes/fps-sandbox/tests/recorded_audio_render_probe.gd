extends SceneTree
## Optional smoke probe: run with --audio-driver Dummy (no speaker output).
## Measures audio samples on the Effects bus, not perceptual sound quality.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.title = "Ostravon — contrôle audio silencieux"
	root.set_flag(Window.FLAG_NO_FOCUS, true)
	var bus := AudioServer.get_bus_index(&"Effects")
	if bus < 0:
		push_error("Effects bus missing")
		quit(1)
		return
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 2.0
	AudioServer.add_bus_effect(bus, capture)
	var voice := AudioStreamPlayer.new()
	voice.bus = &"Effects"
	root.add_child(voice)
	var failed := 0
	for bank: StringName in [&"concrete", &"boots", &"grass", &"water", &"ice", &"mud", &"pistol_shot", &"smg_shot", &"pistol_reload", &"metal_impact", &"body_impact", &"target_impact"]:
		capture.clear_buffer()
		voice.stream = RecordedAudio.randomizer(bank)
		voice.volume_db = RecordedAudio.footstep_gain_db(bank)
		voice.play()
		await create_timer(0.7).timeout
		voice.stop()
		var available := capture.get_frames_available()
		var buffer := capture.get_buffer(available) if available > 0 else PackedVector2Array()
		var peak := 0.0
		for sample in buffer:
			peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
		print("AUDIO %s frames=%d peak=%.5f" % [bank, available, peak])
		failed += int(available == 0 or peak < 0.001)
	print("Audio render checks: %d passed, %d failed." % [12 - failed, failed])
	quit(int(failed > 0))
