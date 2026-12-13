extends "res://tests/cinematic_coherence_playable_probe.gd"
## Keep native metering active throughout the qualified route, and measure
## its static rendering cost separately from locomotion.

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or RegEx.create_from_string("^res://[.]godot/cinematic-comfort-playable-[a-zA-Z0-9_-]+$").search(args[0]) == null or DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		fail("Fresh Forward+ capture path required")
		return
	out = args[0]
	if DirAccess.dir_exists_absolute(out) or DirAccess.make_dir_absolute(out) != OK:
		fail("Fresh output required")
		return
	root.size = Vector2i(1280, 720)
	Engine.max_fps = 60
	scene = WALK.instantiate()
	root.add_child(scene)
	if not scene.landscape_ready:
		fail("Landscape not ready")
		return
	player = scene.player
	for child in scene.get_children():
		if child is PauseMenu:
			child.free()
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
	var camera := player.first_person_camera
	if not player.is_on_floor() or root.get_camera_3d() != camera:
		fail("Actual FPS camera or floor missing")
		return
	scene.cinematic.clouds.animation_enabled = false
	scene.cinematic.clouds.set_time(0.0)
	var original := camera.attributes
	var results: Array[Dictionary] = []
	player.set_network_intent(Vector2.ZERO, 0.12, -0.10, false, false, false)
	await physics(60)
	var baseline := await _timing("outside_fixed")
	if baseline.is_empty():
		fail("Fixed timing unavailable")
		return
	results.append(baseline)
	if not scene.set_adaptive_exposure(true):
		fail("Comfort mode unavailable")
		return
	await create_timer(3.0).timeout
	var owned := camera.attributes
	var comfort := await _timing("outside_comfort")
	if comfort.is_empty() or not await capture("outside_comfort"):
		fail("Comfort timing or capture unavailable")
		return
	results.append(comfort)
	for target: Vector2 in [Vector2(-13,10), Vector2(0,5.5), Vector2(0,2.4), Vector2(0,0.65)]:
		if not await walk(target) or not scene.exposure_meter.active() or camera.attributes != owned:
			fail("Route or meter continuity failed")
			return
	player.set_network_intent(Vector2.ZERO, -0.75, 0.02, false, false, false)
	await create_timer(3.0).timeout
	if not await capture("inside_comfort") or not scene.set_adaptive_exposure(false) or camera.attributes != original or not await capture("inside_fixed"):
		fail("Indoor capture or restoration failed")
		return
	var report := FileAccess.open(out.path_join("report.json"), FileAccess.WRITE)
	if report == null:
		fail("Cannot write report")
		return
	report.store_string(JSON.stringify({"completed": true, "device": RenderingServer.get_video_adapter_name(), "physics_ticks": ticks, "routes": routes, "captures": captures, "camera_restored": true, "meter_identity_preserved_on_route": true, "timings": results}, "\t"))
	report.close()
	print("CINEMATIC COMFORT PLAYABLE PASS ", ticks, " ticks ", captures.size(), " captures")
	scene.queue_free()
	await process_frame
	quit(0)

func _timing(label: String) -> Dictionary:
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	Engine.max_fps = 0
	for frame in 60:
		await RenderingServer.frame_post_draw
	var values: Array[float] = []
	for frame in 240:
		await RenderingServer.frame_post_draw
		var ms := RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if is_finite(ms) and ms > 0.0: values.append(ms)
	Engine.max_fps = 60
	values.sort()
	if values.size() < 220: return {}
	return {"mode": label, "count": values.size(), "p50_ms": values[ceili(values.size()*0.5)-1], "p95_ms": values[ceili(values.size()*0.95)-1], "p99_ms": values[ceili(values.size()*0.99)-1]}
