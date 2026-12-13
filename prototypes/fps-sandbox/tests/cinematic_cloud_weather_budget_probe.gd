extends "res://tests/cinematic_projection_playable_probe.gd"
## Repeat the same weather transition with one-pass and striped projections.
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/cinematic-weather-budget-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		fail("Fresh GPU output required")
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
	if not player.is_on_floor() or not scene.set_cinematic_state(0,0.0) or not clouds.set_shape_mode(2) or not scene.set_native_cloud_shadows(false) or not scene.set_extended_cloud_receivers(true):
		fail("PBR continuous scene unavailable")
		return
	player.set_network_intent(Vector2.ZERO,0.12,-0.10,false,false,false)
	await physics(60)
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var results:Array[Dictionary]=[]
	for strips in [1,4,4,1]:
		if not scene.set_cinematic_state(0,0.0):
			fail("Weather reset failed")
			return
		await physics(60)
		if not clouds.projection.set_strips(strips) or not clouds.projection.state().ready:
			fail("Projection not settled")
			return
		var first:Dictionary=clouds.projection.state()
		if not scene.set_cinematic_state(1,3.0):
			fail("Weather transition failed")
			return
		var begin:=Time.get_ticks_msec()
		var frames:Array[Dictionary]=[]
		var max_lag:=0.0
		var converged:=false
		while Time.get_ticks_msec()-begin<5000:
			await RenderingServer.frame_post_draw
			var st:Dictionary=clouds.projection.state()
			var coverage:float=clouds.state().coverage
			if not st.ready:
				fail("Cache lost")
				return
			var lag:=absf(coverage-float(st.published_coverage))
			max_lag=maxf(max_lag,lag)
			frames.append({"ms":Time.get_ticks_msec()-begin,"gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(rid),"coverage":coverage,"published":st.published_coverage,"pending":st.pending})
			if not st.pending and is_equal_approx(coverage,0.73) and lag<0.00001:
				converged=true
				break
		if not converged:
			fail("Weather did not converge")
			return
		var last:Dictionary=clouds.projection.state()
		var label:="weather_%d_%d"%[results.size(),strips]
		if not await capture(label):
			fail("Capture failed")
			return
		results.append({"strips":strips,"frames":frames,"jobs":last.jobs-first.jobs,"requests":last.updates-first.updates,"max_coverage_lag":max_lag,"convergence_ms":frames[-1].ms})
		print("WEATHER ",strips," strips: ",frames.size()," samples, ",last.jobs-first.jobs," jobs, lag=",max_lag)
	var report:=FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		fail("Report failed")
		return
	report.store_string(JSON.stringify({"device":RenderingServer.get_video_adapter_name(),"results":results,"captures":captures,"completed":true},"\t"))
	report.close()
	scene.queue_free()
	await process_frame
	quit(0)
