extends "res://tests/acoustic_late_field_test.gd"


func _run() -> void:
	_check_pcm_cache()
	_room(&"concrete")
	await _sync()
	_check_geometry_cache()
	await _check_invalidation()
	await _check_pipeline()
	await _check_direct_budget()
	_clear()
	print("Acoustic cache: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _check_pcm_cache() -> void:
	var cache := LabAcousticDelayCache.new()
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = 48000
	clip.data = PackedByteArray([1, 2, 3, 4])
	var original := clip.data
	var first := cache.get_delayed(clip, 0.01, 1.0)
	var second := cache.get_delayed(clip, 0.005, 2.0)
	_expect(first != null and first == second and cache.hits == 1
		and first.data == LabEarlyReflections.delayed_pcm(clip, 0.01, 1.0).data,
		"Equivalent integer sample delays reuse exactly the same PCM")
	_expect(clip.data == original, "Delay cache never modifies the source")
	clip.data = PackedByteArray([9, 8, 7, 6])
	var edited := cache.get_delayed(clip, 0.01, 1.0)
	_expect(edited != first and edited.data.slice(-4) == clip.data,
		"Changed PCM invalidates an existing variant")
	clip.mix_rate = 24000
	var rate_changed := cache.get_delayed(clip, 0.02, 1.0)
	_expect(rate_changed != edited and rate_changed.mix_rate == 24000, "Sample rate change invalidates reuse")
	clip.stereo = true
	var stereo := cache.get_delayed(clip, 0.01, 1.0)
	_expect(stereo != rate_changed and stereo.stereo, "Channel layout change invalidates reuse")
	clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_expect(cache.get_delayed(clip, 0.01, 1.0) == null, "Looped clips are not cached")
	clip.loop_mode = AudioStreamWAV.LOOP_DISABLED
	cache.clear()
	for index in LabAcousticDelayCache.MAX_ENTRIES + 4:
		cache.get_delayed(clip, float(index) / 1000.0, 1.0)
	_expect(cache.size() == LabAcousticDelayCache.MAX_ENTRIES
		and cache.bytes_retained <= LabAcousticDelayCache.MAX_ENTRIES * LabAcousticDelayCache.MAX_BYTES * 2,
		"PCM LRU bounds entries and retained payload")
	var hits := cache.hits
	cache.get_delayed(clip, 0.0, 1.0)
	_expect(cache.hits == hits, "Least recently used variant is evicted")
	cache.enabled = false
	cache.clear()
	_expect(cache.get_delayed(clip, 0.01, 1.0).data == cache.get_delayed(clip, 0.01, 1.0).data
		and cache.size() == 0 and cache.bytes_retained == 0, "Disabled cache retains no PCM")


func _check_geometry_cache() -> void:
	var cache := LabAcousticRayCache.new()
	var space := root.world_3d.direct_space_state
	var profile: Dictionary = LabSpatialAudio.PROFILES[&"Gunshots"]
	var reflection := LabReflectionGeometry.find_paths(space, SOURCE, LISTENER, 30, [], true)
	var late := LabLateFieldGeometry.estimate(space, SOURCE, LISTENER, profile)
	var detour := LabIndirectGeometry.find_path(space, SOURCE, LISTENER)
	var cached_reflection := LabReflectionGeometry.find_paths(space, SOURCE, LISTENER, 30, [], true, cache)
	var cached_late := LabLateFieldGeometry.estimate(space, SOURCE, LISTENER, profile, [], cache)
	var cached_detour := LabIndirectGeometry.find_path(space, SOURCE, LISTENER, [], LabIndirectGeometry.MAX_QUERIES, cache)
	_expect(reflection == cached_reflection and late == cached_late and detour == cached_detour,
		"Cached and uncached solvers produce identical paths, delays and material response")
	_expect(cache.hits >= 6 and cache.queries + cache.hits == reflection.queries + late.queries + detour.queries,
		"Early and late searches share at least the six discovery rays")
	var before := cache.queries
	LabReflectionGeometry.find_paths(space, SOURCE, LISTENER, 30, [], true, cache)
	_expect(cache.queries == before, "Identical reflection search in same snapshot casts no additional rays")
	var right := LISTENER + Vector3.RIGHT * 30
	var hit := cache.cast(space, LISTENER, right, [])
	var excluded: Array[RID] = [_walls[0].get_rid()]
	var ignored := cache.cast(space, LISTENER, right, excluded)
	_expect(not hit.is_empty() and ignored.is_empty(), "Exclusions cannot alias cached results")
	before = cache.queries
	cache.cast(space, LISTENER + Vector3.UP * 0.001, right, [])
	_expect(cache.queries == before + 1, "Small listener movement cannot alias cached results")
	for index in LabAcousticRayCache.MAX_ENTRIES + 5:
		cache.cast(space, LISTENER, right + Vector3.UP * float(index) * 0.001, [])
	_expect(cache.size() == LabAcousticRayCache.MAX_ENTRIES, "Ray cache has a hard capacity")
	cache.clear()
	_expect(cache.size() == 0, "Cache releases its snapshot and hit references")


func _check_invalidation() -> void:
	var cache := LabAcousticRayCache.new()
	var space := root.world_3d.direct_space_state
	var right := LISTENER + Vector3.RIGHT * 30
	var closed := cache.cast(space, LISTENER, right, [])
	_walls[0].position.x = 100.0
	await _sync()
	var opened := cache.cast(root.world_3d.direct_space_state, LISTENER, right, [])
	_expect(not closed.is_empty() and opened.is_empty(), "Opening or moving a wall invalidates its hit next tick")
	_walls[0].position.x = 5.1
	await _sync()
	var reclosed := cache.cast(root.world_3d.direct_space_state, LISTENER, right, [])
	_expect(not reclosed.is_empty(), "Closing a wall invalidates the previously cached miss")
	_walls[0].collision_layer = 0
	await _sync()
	_expect(cache.cast(root.world_3d.direct_space_state, LISTENER, right, []).is_empty(),
		"Collision layer changes invalidate rays without explicit registration")
	_walls[0].collision_layer = 1
	await _sync()
	_walls[0].set_meta(CombatSurface.META, &"fabric")
	var reflection := LabReflectionGeometry.find_paths(root.world_3d.direct_space_state,
		SOURCE, LISTENER, 30, [], true, cache)
	_walls[0].set_meta(CombatSurface.META, &"metal")
	var changed := LabReflectionGeometry.find_paths(root.world_3d.direct_space_state,
		SOURCE, LISTENER, 30, [], true, cache)
	_expect(reflection.paths != changed.paths, "Material metadata is read anew even when geometry is reused")
	cache.clear()


func _check_pipeline() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = LISTENER
	camera.current = true
	var emitter := Node3D.new()
	root.add_child(emitter)
	emitter.position = SOURCE
	LabEarlyReflections.set_late_enabled(emitter, true)
	var renderer := LabEarlyReflections.acquire(emitter)
	var clip: AudioStream = RecordedAudio.BANKS[&"pistol_shot"][0]
	var before := LabAudioMix.snapshot()
	renderer.submit(emitter, SOURCE + Vector3(80, 0, 0), clip, -20.0, 1.0)
	renderer.submit(emitter, SOURCE + Vector3(60, 0, 0), clip, -20.0, 1.0)
	renderer.submit(emitter, SOURCE, clip, -11.0, 1.0)
	renderer.submit(emitter, SOURCE, clip, -10.0, 1.0)
	var chosen := renderer._select_events(renderer._events, camera, LabSpatialAudio.PROFILES[&"Gunshots"])
	_expect(chosen.has(3) and chosen.has(4) and chosen.size() == 2,
		"Wet budget prioritizes louder nearby events rather than FIFO under load")
	renderer.cancel_source(emitter)
	for mode in [false, true]:
		LabEarlyReflections.set_cache_enabled(emitter, mode)
		renderer._tick_times.clear()
		renderer._profile_index = 0
		var start := renderer.diagnostics()
		for index in 120:
			for shot in LabEarlyReflections.MAX_PENDING_EVENTS:
				renderer.submit(emitter, SOURCE, clip, -11.0, 1.0)
			await _sync()
			renderer.cancel_source(emitter)
		var result := renderer.diagnostics()
		print("CACHE_PIPELINE enabled=%s requests=%d rays=%d hits=%d pcm_hits=%d p95_us=%d max_us=%d bytes=%d" %
			[mode, result.ray_requests - start.ray_requests, result.raycasts - start.raycasts,
			result.ray_hits - start.ray_hits, result.pcm_hits - start.pcm_hits,
			result.tick_p95_usec, result.tick_max_usec, result.pcm_bytes_retained])
		_expect(result.ray_requests - start.ray_requests >= result.raycasts - start.raycasts
			and result.max_requests_per_tick <= 118 and result.max_raycasts_per_tick <= 118,
			"Logical and actual ray caps remain bounded under burst load")
		if mode:
			_expect(result.ray_hits > start.ray_hits and result.pcm_hits > start.pcm_hits
				and result.raycasts - start.raycasts < result.ray_requests - start.ray_requests,
				"Actual renderer saves both raycasts and PCM allocations")
		else:
			_expect(result.pcm_entries == 0 and result.ray_hits == start.ray_hits,
				"Cache bypass uses no cached geometry or PCM")
	_expect(renderer._slots.size() == LabEarlyReflections.MAX_VOICES
		and renderer._events.is_empty() and renderer._ray_cache.size() == 0
		and LabAudioMix.snapshot() == before, "No expanded voice pool, stale ray snapshots or mixer change")
	renderer.free()
	emitter.free()
	camera.free()
	OS.delay_msec(150)
	await process_frame


func _check_direct_budget() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = LISTENER
	camera.current = true
	_wall(Vector3(0.5, 1.5, -1.0), Vector3(2, 2, 0.2), &"concrete")
	await _sync()
	var budget := LabAcousticDirectBudget.acquire(root)
	var voices: Array[LabOcclusionVoice] = []
	var clip: AudioStream = RecordedAudio.BANKS[&"pistol_shot"][0]
	for index in LabAcousticDirectBudget.MAX_RAYS_PER_TICK + 8:
		var voice := LabOcclusionVoice.new()
		LabSpatialAudio.configure(voice, &"Gunshots")
		root.add_child(voice)
		voice.position = SOURCE
		voice.stream = clip
		voices.append(voice)
		voice.start_cue_now()
	var masked := 0
	var deferred := 0
	for voice in voices:
		masked += int(voice.occlusion_surface == &"concrete")
		deferred += int(voice._sample_deferred)
	_expect(masked > 0 and deferred > 0 and budget.rays_total <= LabAcousticDirectBudget.MAX_RAYS_PER_TICK,
		"Direct ray budget caps a many-source burst and reports deferred samples")
	_expect(voices.all(func(voice: LabOcclusionVoice): return voice.playing),
		"Direct sounds still start when acoustic budget is exhausted")
	await _sync()
	var recovered := true
	for voice in voices:
		recovered = recovered and not voice._sample_deferred and voice.occlusion_surface == &"concrete"
	_expect(recovered, "Deferred direct samples are retried on following ticks")
	_expect(budget.max_rays_per_tick <= LabAcousticDirectBudget.MAX_RAYS_PER_TICK,
		"Shared direct cap holds across ticks")
	print("DIRECT_BUDGET voices=%d first_masked=%d first_deferred=%d max_rays=%d total_rays=%d" %
		[voices.size(), masked, deferred, budget.max_rays_per_tick, budget.rays_total])
	for voice in voices:
		voice.cancel_cue()
		voice.free()
	camera.free()
	OS.delay_msec(150)
	await process_frame
