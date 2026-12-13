extends "res://tests/cinematic_puddle_playable_probe.gd"

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/runoff-playable-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	data.surface_wetness=1.0
	data.runoff_animation=false
	data.runoff_strength=1.0
	data.rain_shelter=false
	check(c.apply(data,true),"Wet reference")
	scene.lab_panel.hide()
	# Fixed camera at the entrance, then sheltered inside near concrete.
	var results:Array[Dictionary]=[]
	for receiver in [0,2]:
		data.receiver=receiver
		data.cloud_shape=2
		scene.jump_to_view(1)
		scene.player.set_network_intent(Vector2.ZERO,0.0,0.0,false,false,false)
		for i in 45: await physics_frame
		scene.cinematic.tick(20.0,scene.player.first_person_camera.global_position)
		await frames(12)
		for mode in [0,1,2,3,4,5,6,7]:
			data.runoff=mode in [1,2,3,5,6]
			data.runoff_phase=0.65 if mode==2 else 0.0
			data.runoff_strength=0.0 if mode==3 else 1.0
			data.surface_wetness=0.0 if mode==5 else 1.0
			data.rain_shelter=mode in [6,7]
			check(c.apply(data,true),"Runoff mode")
			await frames(18)
			await capture("receiver_%d_%d"%[receiver,mode])
		var reference:=Image.load_from_file(output.path_join("receiver_%d_0.png"%receiver))
		var active:=Image.load_from_file(output.path_join("receiver_%d_1.png"%receiver))
		var change:=difference(reference,active)
		var phase:=difference(active,Image.load_from_file(output.path_join("receiver_%d_2.png"%receiver)))
		var zero:=difference(reference,Image.load_from_file(output.path_join("receiver_%d_3.png"%receiver)))
		var restored:=difference(reference,Image.load_from_file(output.path_join("receiver_%d_4.png"%receiver)))
		check(change>0.001 and phase>0.0005,"Visible moving wet streaks")
		check(maxf(zero,restored)<0.005,"Wet baseline restored")
		var shelter:=difference(Image.load_from_file(output.path_join("receiver_%d_6.png"%receiver)),Image.load_from_file(output.path_join("receiver_%d_7.png"%receiver)))
		check(shelter<change,"Shelter reduces runoff coverage")
		results.append({"receiver":receiver,"changed_fraction":change,"phase_fraction":phase,"sheltered_fraction":shelter,"zero_strength_fraction":zero,"restored_fraction":restored,"resolution":str(reference.get_size())})
	# Compare identical dry and sheltered material state independently.
	data.runoff=true
	data.surface_wetness=0.0
	data.rain_shelter=false
	check(c.apply(data,true),"Dry with runoff")
	await frames(12)
	await capture("dry_on")
	data.runoff=false
	check(c.apply(data,true),"Dry without runoff")
	await frames(12)
	await capture("dry_off")
	var dry_delta:=difference(Image.load_from_file(output.path_join("dry_on.png")),Image.load_from_file(output.path_join("dry_off.png")))
	check(dry_delta<0.005,"Dry invariant")
	data.runoff=true
	data.surface_wetness=1.0
	data.runoff_animation=true
	data.runoff_phase=1.0
	check(c.apply(data,true),"Moving runoff")
	await frames(15)
	var snapshot:Dictionary=c.snapshot()
	check(snapshot.runoff_phase>1.0,"Actual phase saved")
	var matches:=0
	for material in c.climate._published:
		if is_equal_approx(float(material.get_shader_parameter("climate_runoff_phase")),snapshot.runoff_phase): matches+=1
	check(matches==c.climate._published.size() and matches>0,"All active variants share phase")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"results":results,"dry_fraction":dry_delta,"synchronized_materials":matches},"\t"))
		report.close()
	print("RUNOFF PLAYABLE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
