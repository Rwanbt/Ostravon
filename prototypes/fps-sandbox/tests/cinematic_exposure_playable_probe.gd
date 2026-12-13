extends "res://tests/cinematic_coherence_playable_probe.gd"
## Reuse the qualified FPS route and capture harness; isolate camera metering.

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or RegEx.create_from_string("^res://[.]godot/cinematic-exposure-playable-[a-zA-Z0-9_-]+$").search(args[0]) == null or DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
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
	var environment: Environment = scene.cinematic._env
	for view in ["outside", "inside"]:
		if view == "inside":
			for target: Vector2 in [Vector2(-13,10), Vector2(0,5.5), Vector2(0,2.4), Vector2(0,0.65)]:
				if not await walk(target):
					fail("Outpost route failed")
					return
			player.set_network_intent(Vector2.ZERO, -0.75, 0.02, false, false, false)
		else:
			player.set_network_intent(Vector2.ZERO, 0.12, -0.10, false, false, false)
		await physics(90)
		if not await capture(view + "_fixed") or not scene.set_adaptive_exposure(true, scene.Exposure.Mode.WIDE):
			fail("Fixed capture or auto mode failed")
			return
		await create_timer(4.0).timeout
		if not scene.exposure_meter.active() or not await capture(view + "_auto"):
			fail("Automatic capture failed")
			return
		if not scene.set_adaptive_exposure(false) or camera.attributes != original or scene.cinematic._env != environment or not await capture(view + "_restored"):
			fail("Exposure restoration failed")
			return
		if not scene.cinematic.set_soft_grade(true) or not await capture(view + "_grade"):
			fail("Grade comparison failed")
			return
		if not scene.cinematic.set_soft_grade(false) or not await capture(view + "_grade_restored"):
			fail("Grade restoration failed")
			return
	if not scene.set_adaptive_exposure(true) or not scene.set_cinematic_state(-1) or camera.attributes != original:
		fail("Mode exit did not restore camera")
		return
	var report := FileAccess.open(out.path_join("report.json"), FileAccess.WRITE)
	if report == null:
		fail("Cannot write report")
		return
	report.store_string(JSON.stringify({"completed": true, "device": RenderingServer.get_video_adapter_name(), "physics_ticks": ticks, "routes": routes, "captures": captures, "camera_restored": true}, "\t"))
	report.close()
	print("CINEMATIC EXPOSURE PLAYABLE PASS ", ticks, " ticks ", captures.size(), " captures")
	scene.queue_free()
	await process_frame
	quit(0)
