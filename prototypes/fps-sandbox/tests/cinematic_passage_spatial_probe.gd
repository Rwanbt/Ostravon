extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/passage-spatial-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	var camera:Camera3D=scene.player.first_person_camera
	var rows:Array[Dictionary]=[]
	for fixture in [{"weather":0,"view":0},{"weather":1,"view":0},{"weather":2,"view":0},{"weather":0,"view":1},{"weather":1,"view":1},{"weather":0,"view":2}]:
		var label:="w%d_p%d"%[fixture.weather,fixture.view]
		var data:=Profile.defaults(fixture.weather)
		data.daylight_balance=true
		data.cloud_animation=false
		data.cloud_shape=2
		data.cloud_shadows=true
		data.cloud_time=17.0
		data.local_fog=false
		var pos:=Vector3(0,1.65,5.5) if fixture.view==0 else (Vector3(1.0,1.65,0.65) if fixture.view==1 else Vector3(-16,Terrain.height_at(-16,15)+1.65,15))
		camera.global_position=pos
		camera.look_at(pos+Vector3(-0.2 if fixture.view==1 else 0.0,-0.10,-1),Vector3.UP)
		camera.make_current()
		data.indirect=0
		check(c.apply(data,true),"Baseline "+label)
		scene.cinematic.tick(20.0,pos)
		await frames(45)
		var env:Environment=scene.cinematic._env
		var reference:=[scene.sun.light_energy,env.ambient_light_energy,env.ambient_light_sky_contribution,env.tonemap_exposure,env.fog_density,env.adjustment_enabled]
		var samples:Array[Dictionary]=[]
		for mode in [0,6,8,0]:
			data.indirect=mode
			check(c.apply(data,true),"Apply mode %d"%mode)
			scene.cinematic.tick(20.0,pos)
			if scene.local_bounce.active(): scene.local_bounce.tick(5.0,scene.sun,env,scene.cinematic.clouds)
			check([scene.sun.light_energy,env.ambient_light_energy,env.ambient_light_sky_contribution,env.tonemap_exposure,env.fog_density,env.adjustment_enabled]==reference,"Matched exposure and daylight")
			check(scene.passage_fixtures.active()==(mode==8),"Fixture lifecycle")
			await frames(35)
			await capture(label+"_%d"%samples.size())
			samples.append({"mode":mode,"patches":scene.local_bounce.state().patches})
		var off:=Image.load_from_file(output.path_join(label+"_0.png"))
		var enhanced:=Image.load_from_file(output.path_join(label+"_2.png"))
		var old:=Image.load_from_file(output.path_join(label+"_1.png"))
		var restored:=difference(off,Image.load_from_file(output.path_join(label+"_3.png")))
		var delta:=difference(off,enhanced)
		check(restored<0.005,"Reference restored")
		if fixture.view!=2: check(delta>0.005,"Spatial illumination visible")
		rows.append({"case":label,"changed_fraction":delta,"legacy_delta_fraction":difference(old,enhanced),"restored_fraction":restored,"resolution":str(off.get_size()),"samples":samples})
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"rows":rows},"\t"))
		report.close()
	print("PASSAGE SPATIAL ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
