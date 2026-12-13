extends "res://tests/shader_light_weather_lab_probe.gd"
const LAB=preload("res://labs/shader_light_weather_lab/shader_light_weather_lab.tscn")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/climate-playable-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	check(c.apply(data,true),"Freeze weather")
	scene.lab_panel.hide()
	check(c.climate.state().architecture_nodes>0,"Local architecture copies")
	var results:Array[Dictionary]=[]
	for view in [0,1,2]:
		scene.jump_to_view(view)
		for i in 45: await physics_frame
		# Settle the existing spatial exposure before the A/B/A comparison;
		# otherwise moving into the sas changes exposure during capture.
		scene.cinematic.tick(20.0,scene.player.first_person_camera.global_position)
		await frames(12)
		for mode in [0,1,2,3]:
			data.wetness=1.0 if mode in [1,2] else 0.0
			data.surface_wetness=data.wetness
			data.rain_shelter=mode!=1
			check(c.apply(data,true),"Apply climate")
			await frames(12)
			await capture("view_%d_%d"%[view,mode])
		var reference:=Image.load_from_file(output.path_join("view_%d_0.png"%view))
		var restored:=Image.load_from_file(output.path_join("view_%d_3.png"%view))
		var changed:=0
		for y in range(0,reference.get_height(),4):
			for x in range(0,reference.get_width(),4):
				var a:=reference.get_pixel(x,y)
				var b:=restored.get_pixel(x,y)
				changed+=int(maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))>2.1/255.0)
		var fraction:=float(changed)/float(ceili(reference.get_width()/4.0)*ceili(reference.get_height()/4.0))
		results.append({"view":view,"restore_fraction_sampled":fraction})
		check(fraction<0.005,"Dry appearance restored")
	# Confirm the same weather parameters survive the receiver switch.
	data.receiver=2
	data.cloud_shape=2
	data.wetness=0.8
	data.surface_wetness=0.8
	check(c.apply(data,true),"Continuous receiver wetness")
	await frames(15)
	var matches:=0
	for material in c.climate._published:
		if is_equal_approx(float(material.get_shader_parameter("climate_wetness")),0.8): matches+=1
	check(matches==c.climate._published.size() and matches>c.climate.state().architecture_materials,"All eligible materials synchronized")
	await capture("pbr_wet")
	data.rain_simulation=true
	data.rain_rate=1.0
	data.wetness=0.0
	data.surface_wetness=0.0
	data.wet_time=5.0
	check(c.apply(data,true),"Start accumulation")
	c.tick(5.0)
	var wet:Dictionary=c.climate.state()
	check(wet.surfaces>0.6 and wet.soil>0.4,"Wet accumulation")
	var snapshot:Dictionary=c.snapshot()
	check(is_equal_approx(snapshot.wetness,wet.soil) and is_equal_approx(snapshot.surface_wetness,wet.surfaces),"Save actual moisture")
	data.rain_rate=0.0
	check(c.apply(data),"Stop rain without resetting")
	check(c.climate.surfaces>=wet.surfaces,"Retain moisture")
	c.tick(90.0)
	var dry:Dictionary=c.climate.state()
	check(dry.surfaces<wet.surfaces and dry.soil<wet.soil,"Drying")
	check(c.apply(snapshot,true) and is_equal_approx(c.climate.surfaces,wet.surfaces),"Reload actual moisture")
	var count:Dictionary=c.climate.state()
	check(c.apply(Profile.defaults(),true),"Reset climate")
	check(c.climate.soil==0.0 and c.climate.surfaces==0.0,"Dry state restored")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"coverage":count,"wet":wet,"dry":dry,"synchronized_materials":matches,"restoration":results},"\t"))
		report.close()
	print("CLIMATE PLAYABLE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
