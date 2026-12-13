extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
const Daylight=preload("res://systems/lighting/cinematic_daylight_balance.gd")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/daylight-playable-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	for fixture in [{"weather":0,"view":0,"receiver":0},{"weather":1,"view":0,"receiver":0},{"weather":2,"view":0,"receiver":0},{"weather":0,"view":1,"receiver":0},{"weather":0,"view":0,"receiver":2}]:
		var label:="w%d_p%d_r%d"%[fixture.weather,fixture.view,fixture.receiver]
		var data:=Profile.defaults(fixture.weather)
		data.cloud_animation=false
		data.cloud_shape=2
		data.cloud_shadows=true
		data.cloud_time=17.0
		data.receiver=fixture.receiver
		data.indirect=0
		data.local_fog=false
		data.depth=false
		data.grade=false
		data.wetness=[0.0,0.65,0.1][fixture.weather]
		var p:=Vector3(-16,Terrain.height_at(-16,15)+1.65,15) if fixture.view==0 else Vector3(0,1.65,5.5)
		camera.global_position=p
		camera.look_at(p+Vector3(0,-0.10,-1),Vector3.UP)
		camera.make_current()
		check(c.apply(data,true),"Baseline "+label)
		scene.cinematic.tick(20.0,p)
		await frames(45)
		var env:Environment=scene.cinematic._env
		var original:=[scene.sun.light_energy,env.ambient_light_energy,env.ambient_light_sky_contribution,env.tonemap_exposure,env.fog_density,env.adjustment_enabled]
		await capture(label+"_off")
		data.daylight_balance=true
		check(c.apply(data,true),"Enable "+label)
		scene.cinematic.tick(20.0,p)
		await frames(45)
		var target:=Daylight.evaluate(scene.cinematic.state().profile)
		check(is_equal_approx(scene.sun.light_energy,target.sun_energy) and is_equal_approx(env.ambient_light_sky_contribution,target.sky_contribution),"Native irradiance properties")
		check(is_equal_approx(env.tonemap_exposure,original[3]) and env.fog_density==original[4] and env.adjustment_enabled==original[5],"Matched exposure/fog/grade")
		check(scene.sun.shadow_enabled and scene.extended_cloud_receivers==(fixture.receiver==2),"Preserve receiver and sun shadows")
		await capture(label+"_on")
		data.daylight_balance=false
		check(c.apply(data,true),"Disable "+label)
		scene.cinematic.tick(20.0,p)
		await frames(45)
		await capture(label+"_restored")
		var off:=Image.load_from_file(output.path_join(label+"_off.png"))
		var on:=Image.load_from_file(output.path_join(label+"_on.png"))
		var restored:=difference(off,Image.load_from_file(output.path_join(label+"_restored.png")))
		var delta:=difference(off,on)
		check(delta>0.001 and restored<0.005,"Visible and reversible light change")
		rows.append({"case":label,"changed_fraction":delta,"restored_fraction":restored,"original":original,"target":target,"resolution":str(off.get_size())})
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"rows":rows},"\t"))
		report.close()
	print("DAYLIGHT PLAYABLE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
