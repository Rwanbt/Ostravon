extends "res://tests/acoustic_late_field_test.gd"
## Reproducible, heterogeneous synthetic workload: distinct source RIDs,
## moving listener, varying bank clips and pitch, with identical A/B input.

const TICKS := 120
const SOURCES := 16


func _run() -> void:
	_room(&"concrete", Vector3(12, 4, 12))
	await _sync()
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	var sources: Array[CharacterBody3D] = []
	for index in SOURCES:
		var source := CharacterBody3D.new()
		source.collision_layer = 2
		root.add_child(source)
		var angle := TAU * index / SOURCES
		source.position = Vector3(cos(angle) * (4.0 + index * 0.25), 1.5, sin(angle) * (4.0 + index * 0.25))
		sources.append(source)
	LabEarlyReflections.set_late_enabled(camera, true)
	var results: Array[Dictionary] = []
	for mode in [false, true]:
		LabEarlyReflections.set_cache_enabled(camera, mode)
		var renderer := LabEarlyReflections.acquire(camera)
		for tick in TICKS:
			camera.position = LISTENER + Vector3(sin(tick * 0.05), 0, cos(tick * 0.05))
			for index in SOURCES:
				var source := sources[index]
				var bank: Array = RecordedAudio.BANKS[&"pistol_shot"] if index % 2 == 0 else RecordedAudio.BANKS[&"smg_shot"]
				var clip: AudioStream = bank[(tick + index) % bank.size()]
				var pitch := 0.94 + float((tick + index) % 13) * 0.01
				renderer.submit(source, source.position, clip, -11.0 - float(index % 4), pitch)
			await _sync()
			for source in sources:
				renderer.cancel_source(source)
		var result := renderer.diagnostics()
		results.append(result)
		print("DISTRIBUTED_CACHE enabled=%s requests=%d rays=%d hits=%d pcm_hits=%d p95_us=%d max_us=%d bytes=%d paths=%d" %
			[mode, result.ray_requests, result.raycasts, result.ray_hits, result.pcm_hits,
			result.tick_p95_usec, result.tick_max_usec, result.pcm_bytes_retained, result.rendered_paths])
		renderer.free()
		await process_frame
	var cold := results[0]
	var cached := results[1]
	_expect(cold.ray_requests == cached.ray_requests and cold.rendered_paths == cached.rendered_paths,
		"Distributed A/B preserves logical work and rendered path count")
	_expect(cached.raycasts < cold.raycasts and cached.max_raycasts_per_tick <= 118
		and cached.pcm_entries <= LabAcousticDelayCache.MAX_ENTRIES,
		"Distributed workload saves native queries while preserving hard limits")
	for source in sources:
		source.free()
	camera.free()
	_clear()
	OS.delay_msec(150)
	await process_frame
	print("Distributed acoustic cache: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))
