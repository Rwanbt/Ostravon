extends "res://tests/cinematic_puddle_playable_probe.gd"
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/cold-playable-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	data.rain_visible=false
	data.vegetation_animation=false
	check(c.apply(data,true),"Freeze weather")
	scene.lab_panel.hide()
	var results:Array[Dictionary]=[]
	for receiver in [0,2]:
		data.receiver=receiver
		data.cloud_shape=2
		for view in [0,1]:
			scene.jump_to_view(view)
			for i in 45: await physics_frame
			scene.cinematic.tick(20.0,scene.player.first_person_camera.global_position)
			await frames(12)
			for mode in [0,1,2,3,4,5]:
				data.cold_enabled=mode!=5
				data.snow_cover=0.82 if mode in [1,4,5] else 0.0
				data.frost_cover=0.85 if mode==2 else 0.0
				data.condensation=1.0 if mode==3 else 0.0
				data.rain_shelter=mode!=4
				check(c.apply(data,true),"Cold surface mode")
				await frames(12)
				await capture("r%d_v%d_m%d"%[receiver,view,mode])
			var prefix:="r%d_v%d_m"%[receiver,view]
			var reference:=Image.load_from_file(output.path_join(prefix+"0.png"))
			var snow:=Image.load_from_file(output.path_join(prefix+"1.png"))
			var snow_delta:=difference(reference,snow)
			var frost_delta:=difference(reference,Image.load_from_file(output.path_join(prefix+"2.png")))
			var condensate_delta:=difference(reference,Image.load_from_file(output.path_join(prefix+"3.png")))
			var shelter_delta:=difference(snow,Image.load_from_file(output.path_join(prefix+"4.png")))
			var restored:=difference(reference,Image.load_from_file(output.path_join(prefix+"5.png")))
			check(minf(snow_delta,minf(frost_delta,condensate_delta))>0.001,"Three distinct visible effects")
			check(restored<0.005,"Disabled cold restores reference")
			if view==1: check(shelter_delta>0.005,"Roof shelter affects snow")
			results.append({"receiver":receiver,"view":view,"snow_fraction":snow_delta,"frost_fraction":frost_delta,"condensation_fraction":condensate_delta,"shelter_fraction":shelter_delta,"restored_fraction":restored,"resolution":str(reference.get_size())})
	data.cold_enabled=true
	data.cold_simulation=true
	data.air_temperature=-5.0
	data.surface_temperature=-8.0
	data.relative_humidity=0.95
	data.snowfall=1.0
	data.snow_cover=0.0
	check(c.apply(data,true),"Start accumulation")
	c.tick(40.0)
	var snap:Dictionary=c.snapshot()
	check(snap.snow_cover>0.6 and snap.frost_cover>0.1,"Save actual accumulation")
	var count:=0
	for material in c.cold._published:
		if material.get_shader_parameter("cold_cover")==c.cold.cover: count+=1
	check(count==c.cold._published.size() and count>0,"Synchronize all eligible materials")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"results":results,"synchronized_materials":count,"snow_cover":snap.snow_cover,"frost_cover":snap.frost_cover},"\t"))
		report.close()
	print("COLD PLAYABLE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
