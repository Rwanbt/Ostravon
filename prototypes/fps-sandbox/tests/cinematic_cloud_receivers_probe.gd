extends "res://tests/cinematic_projection_playable_probe.gd"
## Verify material identities and native geometry shadow settings in the real lab.
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/cinematic-cloud-receivers-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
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
	if not player.is_on_floor() or not scene.set_cinematic_state(0,0.0) or not clouds.set_shape_mode(2) or not scene.set_native_cloud_shadows(false):
		fail("Terrain receiver unavailable")
		return
	var originals:Dictionary={}
	for parent in [scene.stage,scene.details]:
		for node in parent.find_children("*","GeometryInstance3D",true,false):
			if node is MeshInstance3D or node is MultiMeshInstance3D:
				originals[node]=[node.material_override,node.cast_shadow,node.layers]
	var counts:Dictionary={}
	var timings:Array[Dictionary]=[]
	var interior_phase:Dictionary={}
	for view in [0,1]:
		if view==1:
			for target:Vector2 in [Vector2(-13,10),Vector2(0,5.5),Vector2(0,2.4),Vector2(0,0.65)]:
				if not await walk(target):
					fail("Route failed")
					return
			player.set_network_intent(Vector2.ZERO,-0.75,0.02,false,false,false)
			# Find a covered ray near the interior wall from the actual baked map.
			# Readback is test-only; the running game never reads this texture.
			var map:Texture2D=clouds.projection.texture()
			if map==null:
				fail("Projection unavailable")
				return
			var image:=map.get_image()
			var solar:Vector3=clouds.projection.published_sun()
			var target:=Vector3(3.0,1.5,-1.0)
			var entry:Vector2=Vector2(target.x,target.z)+Vector2(solar.x,solar.z)*(clouds.BASE-target.y)/maxf(solar.y,0.05)
			var best:=-1.0
			var best_time:=0.0
			for i in 121:
				var seconds:=float(i)*15.0
				var uv:Vector2=(entry-clouds.WIND*seconds)/clouds.PERIOD
				var pixel:=Vector2i(posmod(floori(uv.x*image.get_width()),image.get_width()),posmod(floori(uv.y*image.get_height()),image.get_height()))
				var opacity:=image.get_pixelv(pixel).r
				if opacity>best:
					best=opacity
					best_time=seconds
			clouds.set_time(best_time)
			interior_phase={"seconds":best_time,"sampled_opacity":best}
		else: player.set_network_intent(Vector2.ZERO,0.12,-0.10,false,false,false)
		await physics(60)
		for mode in [0,1,2,3,4]:
			if not scene.set_extended_cloud_receivers(mode in [2,3]):
				fail("Receiver switch failed")
				return
			clouds.set_shadows(mode not in [1,2])
			await physics(30)
			if mode==3:
				counts=scene.cloud_receivers.state()
				if counts.architecture<1 or counts.grass<1 or counts.solids<1 or counts.orm_uv<1 or counts.orm_tri<1 or clouds.native_shadow.state().active:
					fail("Receiver coverage or double shadow")
					return
			for node in originals:
				if node.cast_shadow!=originals[node][1] or node.layers!=originals[node][2] or (mode in [0,1,4] and node.material_override!=originals[node][0]):
					fail("Geometry or resource identity changed")
					return
			if not await capture("view_%d_%d"%[view,mode]):
				fail("Capture failed")
				return
			if view==0 and mode in [0,3,4]:
				var timing:=await _timing(mode)
				if timing.is_empty():
					fail("GPU timing unavailable")
					return
				timings.append(timing)
	var report:=FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		fail("Report failed")
		return
	report.store_string(JSON.stringify({"completed":true,"device":RenderingServer.get_video_adapter_name(),"captures":captures,"receivers":counts,"original_nodes":originals.size(),"routes":routes,"geometry_shadow_settings_preserved":true,"timings":timings,"interior_phase":interior_phase},"\t"))
	report.close()
	print("CLOUD RECEIVERS PASS ",counts)
	scene.queue_free()
	await process_frame
	quit(0)
