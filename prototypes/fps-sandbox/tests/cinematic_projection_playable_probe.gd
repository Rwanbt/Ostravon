extends "res://tests/cinematic_cloud_shape_probe.gd"
## Compare direct integration, cached silhouette, progressive coverage,
## and atmospheric depth with the same real FPS camera and world.
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/cinematic-projection-playable-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		fail("Fresh Forward+ capture path required")
		return
	out=args[0]
	if DirAccess.dir_exists_absolute(out) or DirAccess.make_dir_absolute(out)!=OK:
		fail("Fresh output required")
		return
	root.min_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	root.grab_focus()
	Engine.max_fps=60
	scene=WALK.instantiate()
	root.add_child(scene)
	if not scene.landscape_ready:
		fail("Landscape unavailable")
		return
	player=scene.player
	for child in scene.get_children():
		if child is PauseMenu: child.free()
	paused=false
	scene.controls.set_capture(false)
	scene.controls.set_physics_process(false)
	scene.controls.set_process_unhandled_input(false)
	var input:=player.get_node("GunplayWeapon/Input")
	input.set_physics_process(false)
	input.set_process_unhandled_input(false)
	scene.hud.hide()
	scene._notice.hide()
	await physics(45)
	var clouds=scene.cinematic.clouds
	clouds.animation_enabled=false
	clouds.set_time(0.0)
	clouds.set_cached_projection(false)
	if not player.is_on_floor() or not scene.set_cinematic_state(0,0.0) or not clouds.set_shape_mode(2):
		fail("Volume not available")
		return
	player.set_network_intent(Vector2.ZERO,0.12,-0.10,false,false,false)
	await physics(60)
	var perf:Array[Dictionary]=[]
	var sky:Sky=scene.cinematic._env.sky
	var capture_size:Array=[]
	for mode in [0,1,2,3,4]:
		clouds.set_cached_projection(mode!=0 and mode!=4)
		clouds.set_soft_projection(mode==2 or mode==3)
		if not scene.cinematic.set_depth_profile(mode==3):
			fail("Depth profile failed")
			return
		await physics(30)
		if mode in [1,2,3] and not clouds.native_shadow.state().cached_projection:
			fail("Cache unavailable")
			return
		if not await capture("outside_%d"%mode) or scene.cinematic._env.sky!=sky:
			fail("Capture failed")
			return
		if capture_size.is_empty(): capture_size=captures[-1].resolution
		if captures[-1].resolution!=capture_size or capture_size[0]<1280 or capture_size[1]<720:
			fail("Capture resolution changed or too small")
			return
		var timing:=await _timing(mode)
		if timing.is_empty():
			fail("GPU timing failed")
			return
		perf.append(timing)
	clouds.set_cached_projection(true)
	clouds.set_soft_projection(true)
	scene.cinematic.set_depth_profile(true)
	await physics(30)
	var updates:int=clouds.projection.state().updates
	clouds.set_time(25.0)
	await physics(30)
	if clouds.projection.state().updates!=updates:
		fail("Wind incorrectly invalidates map")
		return
	for target:Vector2 in [Vector2(-13,10),Vector2(0,5.5),Vector2(0,2.4),Vector2(0,0.65)]:
		if not await walk(target) or not clouds.native_shadow.state().cached_projection:
			fail("Route or cache failed")
			return
	player.set_network_intent(Vector2.ZERO,-0.75,0.02,false,false,false)
	await physics(60)
	if not await capture("inside_depth") or not scene.cinematic.set_depth_profile(false) or not await capture("inside_reference"):
		fail("Interior capture failed")
		return
	var report:=FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		fail("Report failed")
		return
	report.store_string(JSON.stringify({"completed":true,"device":RenderingServer.get_video_adapter_name(),"captures":captures,"timings":perf,"routes":routes,"physics_ticks":ticks,"wind_reused_cache":true,"cache_updates":clouds.projection.state().updates},"\t"))
	report.close()
	print("PROJECTION PLAYABLE PASS ",captures.size()," captures")
	scene.queue_free()
	await process_frame
	quit(0)

func _timing(mode:int)->Dictionary:
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	for i in 12: await RenderingServer.frame_post_draw
	var samples:Array[float]=[]
	for i in 60:
		await RenderingServer.frame_post_draw
		var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if is_finite(ms) and ms>0.0: samples.append(ms)
	samples.sort()
	if samples.size()<55: return {}
	return {"mode":mode,"count":samples.size(),"p50_ms":samples[ceili(samples.size()*0.5)-1],"p95_ms":samples[ceili(samples.size()*0.95)-1],"p99_ms":samples[ceili(samples.size()*0.99)-1]}
