extends "res://tests/cinematic_projection_playable_probe.gd"
## Fixed camera comparisons in the actual outpost, without changing exposure.
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/cinematic-local-bounce-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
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
		fail("Volume PBR scene unavailable")
		return
	var env:Environment=scene.cinematic._env
	var camera:=player.first_person_camera
	var original_attributes:=camera.attributes
	var timings:Array[Dictionary]=[]
	var patches:Array[Dictionary]=[]
	for view in [0,1]:
		if view==1:
			for target:Vector2 in [Vector2(-13,10),Vector2(0,5.5),Vector2(0,2.4),Vector2(0,0.65)]:
				if not await walk(target):
					fail("Route failed")
					return
			player.set_network_intent(Vector2.ZERO,-0.75,0.02,false,false,false)
		else: player.set_network_intent(Vector2.ZERO,0.12,-0.10,false,false,false)
		await physics(60)
		var comparison_index:=0
		for mode in [0,6,7,8,9,0]:
			var indirect_mode:int=6 if mode==9 else (0 if mode==8 else mode)
			if not scene.cinematic.set_key_fill_profile(mode>=8) or not scene.set_indirect_mode(indirect_mode):
				fail("Indirect mode failed")
				return
			await physics(60)
			if scene.cinematic._env!=env or camera.attributes!=original_attributes or scene.local_bounce.active()!=(indirect_mode>=6):
				fail("Resource identity or bounce state changed")
				return
			if not await capture("view_%d_%d"%[view,comparison_index]):
				fail("Capture failed")
				return
			patches.append({"view":view,"mode":mode,"state":scene.local_bounce.state()})
			comparison_index+=1
			if view==1:
				var timing:=await _timing(mode)
				if timing.is_empty():
					fail("GPU timing unavailable")
					return
				timings.append(timing)
	if not scene.set_indirect_mode(6) or not scene.set_cinematic_state(1,2.0):
		fail("Weather response unavailable")
		return
	await physics(150)
	patches.append({"view":1,"mode":6,"weather":1,"state":scene.local_bounce.state()})
	if not await capture("overcast_bounce") or not scene.set_indirect_mode(0) or not await capture("overcast_reference"):
		fail("Weather captures failed")
		return
	var report:=FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		fail("Report failed")
		return
	report.store_string(JSON.stringify({"completed":true,"device":RenderingServer.get_video_adapter_name(),"captures":captures,"timings":timings,"patches":patches,"routes":routes,"physics_ticks":ticks},"\t"))
	report.close()
	print("LOCAL BOUNCE PLAYABLE PASS ",captures.size()," captures")
	scene.queue_free()
	await process_frame
	quit(0)
