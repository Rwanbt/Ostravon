extends "res://tests/shader_light_weather_lab_probe.gd"
const LAB=preload("res://labs/shader_light_weather_lab/shader_light_weather_lab.tscn")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/rain-playable-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
		quit(1)
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	root.size=Vector2i(1280,720)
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
	data.wind_x=1.5
	data.wind_z=0.0
	data.rain_rate=1.0
	data.rain_quality=8192
	data.rain_opacity=0.55
	data.rain_visible=false
	check(c.apply(data,true),"Freeze weather")
	scene.lab_panel.hide()
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var timings:Array[Dictionary]=[]
	for view in [0,1,2]:
		scene.jump_to_view(view)
		for i in 45: await physics_frame
		scene.cinematic.tick(20.0,scene.player.first_person_camera.global_position)
		await frames(12)
		scene.set_process(false)
		for mode in [0,1,2,3]:
			data.rain_visible=mode in [1,2]
			data.rain_shelter=mode!=2
			check(c.apply(data),"Apply rain")
			await capture("view_%d_%d"%[view,mode])
		var state:Dictionary=c.rain.state()
		check(not state.active and state.count==0,"Rain disabled")
		scene.set_process(true)
	# Repeated root viewport measurements with active simulation.
	scene.jump_to_view(0)
	for i in 45: await physics_frame
	for quality in [0,2048,8192,16384,0]:
		data.rain_visible=quality>0
		data.rain_quality=maxi(quality,2048)
		data.rain_shelter=true
		check(c.apply(data),"Quality mode")
		await frames(20)
		var samples:Array[float]=[]
		for i in 60:
			await RenderingServer.frame_post_draw
			var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			if ms>0.0 and is_finite(ms): samples.append(ms)
		samples.sort()
		check(samples.size()==60,"GPU timings available")
		if not samples.is_empty(): timings.append({"quality":quality,"samples":samples.size(),"p50_ms":samples[ceili(samples.size()*0.5)-1],"p95_ms":samples[ceili(samples.size()*0.95)-1],"max_ms":samples[-1]})
	# Verify profile field bindings and density controls.
	scene.lab_panel.show()
	var panel=scene.lab_panel
	panel.refresh_from_controller()
	panel._widgets.rain_visible.button_pressed=true
	panel._widgets.rain_rate.value=0.5
	panel._flush()
	check(c.rain.state().active and c.rain.state().count==1024,"UI rain density")
	panel._tabs.current_tab=1
	await capture("weather_ui")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"timings":timings,"profile_fields":Profile.defaults().size()},"\t"))
		report.close()
	print("RAIN PLAYABLE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
