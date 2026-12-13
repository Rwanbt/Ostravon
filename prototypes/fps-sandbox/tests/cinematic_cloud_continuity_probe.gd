extends "res://tests/cinematic_projection_playable_probe.gd"
## Qualify continuous terrain transmission separately from native binary coverage.
## Also verify cache publication during a changing sun/coverage profile.
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/cinematic-cloud-continuity-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		fail("Fresh Forward+ output required")
		return
	out=args[0]
	if DirAccess.dir_exists_absolute(out) or DirAccess.make_dir_absolute(out)!=OK:
		fail("Fresh output required")
		return
	root.min_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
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
	if not player.is_on_floor() or not scene.set_cinematic_state(0,0.0) or not clouds.set_shape_mode(2):
		fail("Volume unavailable")
		return
	player.set_network_intent(Vector2.ZERO,0.12,-0.10,false,false,false)
	await physics(60)
	var terrain:MeshInstance3D=scene.terrain.get_node("Landscape")
	var original:=terrain.material_override
	var perf:Array[Dictionary]=[]
	for mode in [0,1,2,3,4]:
		var native:bool=mode==0 or mode==1 or mode==4
		if not scene.set_native_cloud_shadows(native):
			fail("Receiver switch failed")
			return
		clouds.set_shadows(mode!=2)
		clouds.set_soft_projection(mode==1)
		await physics(30)
		if (terrain.material_override==original)!=native or clouds.native_shadow.state().active!=native or not clouds.projection.state().ready:
			fail("Receiver identity or cache failed")
			return
		if not await capture("receiver_%d"%mode):
			fail("Capture failed")
			return
		var t:=await _timing(mode)
		if t.is_empty():
			fail("Timing failed")
			return
		perf.append(t)
	# Native mode remains active for the moving weather transition.
	clouds.animation_enabled=true
	var initial_updates:int=clouds.projection.state().updates
	if not scene.set_cinematic_state(1,3.0):
		fail("Weather transition unavailable")
		return
	var frames:Array[Dictionary]=[]
	var begin:=Time.get_ticks_msec()
	for i in 200:
		await RenderingServer.frame_post_draw
		var st:Dictionary=clouds.projection.state()
		frames.append({"ms":Time.get_ticks_msec()-begin,"coverage":clouds.state().coverage,"ready":st.ready,"pending":st.pending,"native_cached":clouds.native_shadow.state().cached_projection,"updates":st.updates,"completed":st.completed,"gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())})
		if not st.ready or not clouds.native_shadow.state().cached_projection:
			fail("Published projection lost during weather transition")
			return
		if i%50==0 and not await capture("weather_%d"%i):
			fail("Weather capture failed")
			return
	await physics(30)
	var final_state:Dictionary=clouds.projection.state()
	if not final_state.ready or final_state.updates<=initial_updates or not clouds.native_shadow.state().cached_projection or not is_equal_approx(float(clouds.state().coverage),0.73):
		fail("Weather cache did not converge")
		return
	if not await capture("weather_final"):
		fail("Final weather capture failed")
		return
	var report:=FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		fail("Report failed")
		return
	report.store_string(JSON.stringify({"completed":true,"device":RenderingServer.get_video_adapter_name(),"captures":captures,"timings":perf,"weather_frames":frames,"initial_updates":initial_updates,"final_cache":final_state},"\t"))
	report.close()
	print("CLOUD CONTINUITY PASS ",captures.size()," captures ",final_state)
	scene.queue_free()
	await process_frame
	quit(0)
