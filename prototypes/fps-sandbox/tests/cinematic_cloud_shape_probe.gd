extends "res://tests/cinematic_coherence_playable_probe.gd"
## Compare the original and refined cloud volume without changing world lighting.

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or RegEx.create_from_string("^res://[.]godot/cinematic-cloud-shape-[a-zA-Z0-9_-]+$").search(args[0]) == null or DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		fail("Fresh Forward+ capture path required")
		return
	out = args[0]
	if DirAccess.dir_exists_absolute(out) or DirAccess.make_dir_absolute(out) != OK:
		fail("Fresh output required")
		return
	root.min_size = Vector2i(1280,720)
	root.size = Vector2i(1280,720)
	Engine.max_fps = 60
	scene = WALK.instantiate()
	root.add_child(scene)
	if not scene.landscape_ready:
		fail("Landscape not ready")
		return
	player = scene.player
	for child in scene.get_children():
		if child is PauseMenu: child.free()
	paused = false
	scene.controls.set_capture(false)
	scene.controls.set_physics_process(false)
	scene.controls.set_process_unhandled_input(false)
	var input := player.get_node("GunplayWeapon/Input")
	input.set_physics_process(false)
	input.set_process_unhandled_input(false)
	scene.hud.hide()
	scene._notice.hide()
	await physics(45)
	if not player.is_on_floor():
		fail("Player not grounded")
		return
	var clouds = scene.cinematic.clouds
	clouds.animation_enabled = false
	clouds.set_time(0.0)
	player.set_network_intent(Vector2.ZERO, 0.12, -0.10, false, false, false)
	await physics(60)
	var perf: Array[Dictionary] = []
	for weather in [0,1,2]:
		if not scene.set_cinematic_state(weather,0.0):
			fail("Weather unavailable")
			return
		await physics(60)
		var phase: Vector2 = clouds.state().phase
		var hash: String = clouds.state().field_sha256
		for mode in [0,1,2,3]:
			if not clouds.set_shape_mode(mode if mode<3 else 0):
				fail("Cloud shape unavailable")
				return
			if not await capture("weather_%d_%d" % [weather,mode]):
				fail("Capture failed")
				return
			if captures[-1].resolution != [1280,720]:
				fail("Window manager changed capture resolution")
				return
			if clouds.state().phase != phase or clouds.state().field_sha256 != hash:
				fail("Shared cloud footprint changed")
				return
			if weather == 0:
				var timing := await _timing(mode)
				if timing.is_empty():
					fail("GPU timing unavailable")
					return
				perf.append(timing)
	var report := FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	if report == null:
		fail("Cannot write report")
		return
	report.store_string(JSON.stringify({"completed":true,"device":RenderingServer.get_video_adapter_name(),"captures":captures,"timings":perf,"shared_footprint_preserved":true},"\t"))
	report.close()
	print("CLOUD SHAPE PASS ",captures.size()," captures")
	scene.queue_free()
	await process_frame
	quit(0)

func _timing(mode: int) -> Dictionary:
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	Engine.max_fps = 0
	for frame in 60: await RenderingServer.frame_post_draw
	var values: Array[float] = []
	for frame in 120:
		await RenderingServer.frame_post_draw
		var ms := RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if is_finite(ms) and ms > 0.0: values.append(ms)
	Engine.max_fps = 60
	values.sort()
	if values.size() < 110: return {}
	return {"mode":mode,"count":values.size(),"p50_ms":values[ceili(values.size()*0.5)-1],"p95_ms":values[ceili(values.size()*0.95)-1],"p99_ms":values[ceili(values.size()*0.99)-1]}
