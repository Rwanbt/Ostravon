extends "res://tests/cinematic_cloud_shape_probe.gd"
## Hold the 3D sky fixed; isolate the native projected shadow on real receivers.

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/cinematic-volume-shadow-playable-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		fail("Fresh Forward+ capture path required")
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
	if not player.is_on_floor():
		fail("Player not grounded")
		return
	var clouds=scene.cinematic.clouds
	clouds.animation_enabled=false
	clouds.set_time(0.0)
	if not scene.set_cinematic_state(0,0.0) or not clouds.set_shape_mode(2) or not clouds.native_shadow.state().volume_enabled:
		fail("Volume shadow not active")
		return
	var perf:Array[Dictionary]=[]
	var phases:Array[Dictionary]=[]
	var sky:Sky=scene.cinematic._env.sky
	var texture:Texture3D=clouds._volume_texture
	var native=clouds.native_shadow
	for view in range(2):
		if view==1:
			for target:Vector2 in [Vector2(-13,10),Vector2(0,5.5),Vector2(0,2.4),Vector2(0,0.65)]:
				if not await walk(target):
					fail("Outpost route failed")
					return
			player.set_network_intent(Vector2.ZERO,-0.75,0.02,false,false,false)
			# Select a known cloudy ray at a wall, then keep the sky and phase
			# identical throughout the comparison. This is a targeted case.
			var best:float=-1.0
			var best_time:float=0.0
			for i in 121:
				clouds.set_time(float(i)*15.0)
				var value:float=clouds.projected_density(Vector3(3,1,-1))
				if value>best:
					best=value
					best_time=float(i)*15.0
			clouds.set_time(best_time)
		else:
			player.set_network_intent(Vector2.ZERO,0.12,-0.10,false,false,false)
		await physics(90)
		phases.append({"view":view,"time":clouds.state().time,"phase":str(clouds.state().phase)})
		for mode in [0,1,2,3]:
			clouds.set_shadows(mode!=0)
			if not native.set_volume(texture if mode==2 else null,clouds.BASE,clouds.THICKNESS):
				fail("Projection switch failed")
				return
			if not await capture("view_%d_%d"%[view,mode]) or captures[-1].resolution!=[1280,720] or scene.cinematic._env.sky!=sky:
				fail("Capture or sky identity failed")
				return
			if view==0 and mode>0:
				var timing:=await _timing(mode)
				if timing.is_empty():
					fail("GPU timing unavailable")
					return
				perf.append(timing)
	if not clouds.set_shape_mode(2) or not native.state().volume_enabled:
		fail("Volume restoration failed")
		return
	var report:=FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		fail("Report failed")
		return
	report.store_string(JSON.stringify({"completed":true,"device":RenderingServer.get_video_adapter_name(),"captures":captures,"timings":perf,"routes":routes,"physics_ticks":ticks,"sky_preserved":true,"phases":phases},"\t"))
	report.close()
	print("VOLUME SHADOW PLAYABLE PASS ",captures.size()," captures")
	scene.queue_free()
	await process_frame
	quit(0)
