extends "res://tests/cinematic_puddle_playable_probe.gd"
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/snow-playable-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
		quit(1)
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	root.min_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	root.grab_focus()
	Engine.max_fps=60
	var scene:=LAB.instantiate()
	root.add_child(scene)
	current_scene=scene
	if not scene.landscape_ready or scene.lab_controller.settings.is_empty():
		quit(1)
		return
	var c=scene.lab_controller
	var data:Dictionary=c.settings.duplicate(true)
	data.cloud_animation=false
	data.cloud_shadows=false
	data.wind_x=0.0
	data.wind_z=0.0
	data.snowfall=1.0
	data.snow_quality=16384
	data.snow_opacity=1.0
	data.cold_enabled=true
	data.snow_cover=0.55
	check(c.apply(data,true),"Winter reference")
	scene.lab_panel.hide()
	var results:Array[Dictionary]=[]
	for view in [0,1,2]:
		scene.jump_to_view(view)
		for i in 45: await physics_frame
		scene.cinematic.tick(20.0,scene.player.first_person_camera.global_position)
		await frames(12)
		scene.set_process(false)
		for mode in [0,1,2,3]:
			data.snow_visible=mode in [1,2]
			data.rain_shelter=mode!=2
			# Shelter controls surface cover too: isolate flakes by using no deposit.
			data.snow_cover=0.0
			check(c.apply(data,true),"Snow mode")
			await capture("v%d_m%d"%[view,mode])
		var prefix:="v%d_m"%view
		var reference:=Image.load_from_file(output.path_join(prefix+"0.png"))
		var sheltered:=difference(reference,Image.load_from_file(output.path_join(prefix+"1.png")))
		var exposed:=difference(reference,Image.load_from_file(output.path_join(prefix+"2.png")))
		var restored:=difference(reference,Image.load_from_file(output.path_join(prefix+"3.png")))
		check(exposed>0.00005,"Flakes visible without roof")
		check(restored<0.005,"Restore reference")
		if view==2: check(sheltered<exposed,"Roof suppresses indoor flakes")
		results.append({"view":view,"sheltered_fraction":sheltered,"exposed_fraction":exposed,"restored_fraction":restored,"resolution":str(reference.get_size())})
		scene.set_process(true)
	scene.jump_to_view(0)
	for i in 45: await physics_frame
	data.snow_visible=true
	data.snow_quality=8192
	data.snow_cover=0.55
	data.wind_x=1.5
	data.rain_visible=true
	data.rain_rate=0.5
	check(c.apply(data,true),"Mixed precipitation")
	check(c.snow.state().count==8192 and c.rain.state().count==4096,"Independent batches")
	await frames(12)
	await capture("mixed")
	data.rain_visible=false
	data.cold_simulation=true
	data.air_temperature=-5.0
	data.surface_temperature=-8.0
	data.snow_cover=0.0
	check(c.apply(data,true),"Accumulation shares snowfall")
	c.tick(40.0)
	check(c.cold.cover.x>0.6 and c.snow.state().active,"Visible snow and accumulation")
	await capture("winter")
	data.snowfall=0.0
	check(c.apply(data),"Stop snowfall")
	check(not c.snow.state().active and c.cold.cover.x>0.6,"Deposit remains after snowfall")
	var timings:Array[Dictionary]=[]
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	data.cold_simulation=false
	data.snow_cover=c.cold.cover.x
	data.snowfall=1.0
	data.snow_quality=8192
	for enabled in [false,true,true,false]:
		data.snow_visible=enabled
		check(c.apply(data,true),"Timing mode")
		await frames(24)
		var samples:Array[float]=[]
		for i in 60:
			await RenderingServer.frame_post_draw
			var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			if is_finite(ms) and ms>0.0: samples.append(ms)
		check(samples.size()==60,"Timing samples")
		if samples.size()==60:
			samples.sort()
			timings.append({"enabled":enabled,"samples":samples.size(),"p50_ms":samples[29],"p95_ms":samples[56],"max_ms":samples[-1]})
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"results":results,"retained_cover":c.cold.cover.x,"timings":timings},"\t"))
		report.close()
	print("SNOW PLAYABLE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
