extends SceneTree

var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.audio_listener_enable_3d = true
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 1.4, 0)
	camera.current = true
	var source := Node3D.new()
	root.add_child(source)
	source.position = Vector3(0, 0, -10)
	var feedback := GunplayFeedback.new()
	root.add_child(feedback)
	feedback.attach_observed_source(source)
	var bank := AudioStreamRandomizer.new()
	bank.add_stream(0, RecordedAudio.BANKS[&"pistol_shot"][0], 1.0)
	bank.random_pitch = 1.0
	bank.random_volume_offset_db = 0.0
	var obstacle := _box(Vector3(0, 1.4, -5), Vector3(2, 20, 1))
	var side := _box(Vector3(5.1, 1.4, -5), Vector3(0.2, 4, 14))
	LabEarlyReflections.set_materials_enabled(feedback, false)
	var renderer := LabEarlyReflections.acquire(feedback)
	await _frames(3)
	var before := LabAudioMix.snapshot()
	feedback._play_reflective_shot(bank, 1.0, 1.0, feedback._world_audio.global_position)
	await _frames(3)
	var types: Array[StringName] = []
	var amplitude := 0.0
	for path in renderer.last_paths:
		types.append(path.get("kind", &"reflection"))
		amplitude += float(path.amplitude)
	_expect(types.has(&"reflection") and types.has(&"detour") and types.size() == 2,
		"One event can produce both valid reflection and indirect path")
	_expect(amplitude <= LabEarlyReflections.MAX_AMPLITUDE_SUM + 0.00001,
		"Indirect and reflected amplitudes share one cap")
	var wet := renderer._slots.filter(func(slot): return slot.kind == &"detour")
	_expect(wet.size() == 1 and wet[0].original == bank.get_stream(0) and AudioServer.get_bus_send(AudioServer.get_bus_index(wet[0].voice.bus)) == &"Gunshots",
		"Indirect path uses the same recorded shot and category")
	LabEarlyReflections.set_detours_enabled(feedback, false)
	_expect(renderer._slots.filter(func(slot): return slot.kind == &"detour").is_empty()
		and renderer._slots.filter(func(slot): return slot.kind == &"reflection").size() == 1,
		"Disabling detours stops only their own voices")
	_expect(LabEarlyReflections.enabled(feedback) and feedback._world_audio.occlusion_enabled
		and LabAudioMix.snapshot() == before, "Detour bypass preserves reflection, direct occlusion and mix")
	feedback.reset()
	LabEarlyReflections.set_detours_enabled(feedback, true)
	LabEarlyReflections.set_enabled(feedback, false)
	feedback._play_reflective_shot(bank, 1.0, 1.0, feedback._world_audio.global_position)
	await _frames(3)
	_expect(renderer.last_paths.size() == 1 and renderer.last_paths[0].kind == &"detour",
		"Indirect paths work with reflection bypass enabled")
	_expect(feedback._world_audio.playing, "Direct shot still plays")
	feedback.reset()
	LabEarlyReflections.set_enabled(feedback, true)
	for index in LabEarlyReflections.MAX_PENDING_EVENTS:
		renderer.submit(feedback, feedback._world_audio.global_position, bank.get_stream(0), -11.0, 1.0)
	await _frames(3)
	_expect(renderer.max_rays_per_tick <= LabEarlyReflections.MAX_EVENTS_PER_TICK * 18
		+ LabEarlyReflections.MAX_DETOUR_RAYS_PER_TICK
		and renderer.max_detour_rays_per_tick <= LabEarlyReflections.MAX_DETOUR_RAYS_PER_TICK,
		"Both searches respect the shared per-tick budgets")
	_expect(renderer._slots.size() == LabEarlyReflections.MAX_VOICES
		and renderer._events.is_empty(), "Burst load does not grow pool or leave stale events")
	feedback.reset()
	_check_filter_routes(bank.get_stream(0))
	feedback.free()
	source.free()
	obstacle.free()
	side.free()
	camera.free()
	renderer.free()
	OS.delay_msec(150)
	await process_frame
	print("Indirect pipeline: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _check_filter_routes(original: AudioStreamWAV) -> void:
	var raw := original.data
	var start := Time.get_ticks_usec()
	var valid := true
	for hz in LabAcousticMaterial.CUTOFFS:
		var bus := LabAcousticMaterial.filter_bus(hz)
		var index := AudioServer.get_bus_index(bus)
		valid = valid and index > AudioServer.get_bus_index(&"Gunshots")
		if index < 0:
			continue
		var effect := AudioServer.get_bus_effect(index, 0) as AudioEffectLowPassFilter
		valid = valid and effect != null and is_equal_approx(effect.cutoff_hz, float(hz))
		valid = valid and AudioServer.get_bus_send(index) == &"Gunshots"
	_expect(valid, "All five native cutoff routes feed the existing Gunshots bus")
	_expect(original.data == raw and LabAcousticMaterial.filter_bus(1234).is_empty(),
		"Route lookup does not mutate PCM or silently allow an unsupported cutoff")
	print("FILTER_ROUTE five_lookups_usec=%d" % (Time.get_ticks_usec() - start))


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


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
