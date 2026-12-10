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
	# Keep the sample deterministic while exercising the real presentation path.
	var feedback := GunplayFeedback.new()
	root.add_child(feedback)
	var shot_bank := AudioStreamRandomizer.new()
	shot_bank.add_stream(0, RecordedAudio.BANKS[&"pistol_shot"][0], 1.0)
	feedback._shot_banks[GunplayWeapon.Slot.PISTOL] = shot_bank
	# Verify category routing and compare default walking/shot levels.
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	var peaks := {}
	for category: StringName in LabAudioMix.DEFAULTS:
		var bank: StringName = LabAudioMixPanel.PREVIEWS[category]
		capture.clear_buffer()
		voice.bus = category
		voice.stream = RecordedAudio.BANKS[bank][0]
		voice.volume_db = LabAudioMix.event_gain_db(category, bank, 0.6 if category == &"Footsteps" else 1.0)
		var active_voice := voice
		match category:
			&"Gunshots":
				feedback.shot({"weapon_slot": GunplayWeapon.Slot.PISTOL}, 0.0, 1.0, 1)
				active_voice = feedback._audio
			&"Handling":
				feedback.handling_cue(1.0)
				active_voice = feedback._handling_audio
			&"Melee":
				feedback.melee(true, 1.0)
				active_voice = feedback._melee_audio
		# Headless configures the same voice without starting it automatically.
		if not active_voice.playing:
			active_voice.play()
		await create_timer(0.7).timeout
		active_voice.stop()
		var samples := capture.get_buffer(capture.get_frames_available())
		var peak := 0.0
		for sample in samples:
			peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
		peaks[category] = peak
		print("MIX %s peak=%.5f" % [category, peak])
		failed += int(peak < 0.001)
	var shots_louder := float(peaks[&"Gunshots"]) > float(peaks[&"Footsteps"]) * 3.0
	print("DEFAULT MIX shot/step peak ratio=%.2f" % (float(peaks[&"Gunshots"]) / maxf(float(peaks[&"Footsteps"]), 0.0001)))
	failed += int(not shots_louder)
	# Single-shot headroom: changing the trim must really change the signal
	# instead of immediately saturating the safety limiter.
	LabAudioMix.set_gain(&"Gunshots", 12.0)
	capture.clear_buffer()
	feedback.shot({"weapon_slot": GunplayWeapon.Slot.PISTOL}, 0.0, 1.0, 2)
	if not feedback._audio.playing:
		feedback._audio.play()
	await create_timer(0.7).timeout
	feedback._audio.stop()
	var boosted := _peak(capture.get_buffer(capture.get_frames_available()))
	var ceiling := db_to_linear(-1.0)
	var nominal: float = peaks[&"Gunshots"]
	print("HEADROOM nominal=%.5f boosted=%.5f ratio=%.2f ceiling=%.5f" % [nominal, boosted, boosted / nominal, ceiling])
	failed += int(boosted < nominal * 1.65 or boosted > ceiling + 0.015)
	# Overlapping maximum-trim automatic shots and other effects: exercise
	# the real output limiter rather than testing only a resource setting.
	var voices: Array[AudioStreamPlayer] = [feedback._audio]
	for bank: StringName in [&"smg_shot", &"smg_shot", &"pistol_shot", &"concrete", &"body_impact"]:
		var other := AudioStreamPlayer.new()
		other.bus = &"Footsteps" if bank == &"concrete" else (&"BodyHits" if bank == &"body_impact" else &"Gunshots")
		other.stream = RecordedAudio.BANKS[bank][0]
		other.volume_db = LabAudioMix.event_gain_db(other.bus, bank)
		root.add_child(other)
		voices.append(other)
	capture.clear_buffer()
	for repeat in 5:
		for other in voices:
			other.play()
		await create_timer(0.09).timeout
	await create_timer(0.45).timeout
	var concurrent := _peak(capture.get_buffer(capture.get_frames_available()))
	print("CONCURRENT peak=%.5f ceiling=%.5f voices=%d" % [concurrent, ceiling, voices.size()])
	failed += int(concurrent < 0.1 or concurrent > ceiling + 0.015)
	for other in voices:
		other.stop()
		if other != feedback._audio:
			other.queue_free()
	voices.clear()
	feedback.queue_free()
	voice.stop()
	voice.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	LabAudioMix.apply(LabAudioMix.DEFAULTS)
	print("Audio render checks: %d passed, %d failed." % [23 - failed, failed])
	quit(int(failed > 0))


func _peak(samples: PackedVector2Array) -> float:
	var peak := 0.0
	for sample in samples:
		peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
	return peak
