extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/daylight-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	var p:=Vector3(-16,Terrain.height_at(-16,15)+1.65,15)
	camera.global_position=p
	camera.look_at(p+Vector3(0,-0.10,-1),Vector3.UP)
	camera.make_current()
	var rows:Array[Dictionary]=[]
	for weather in [0,1,2]:
		var data:=Profile.defaults(weather)
		data.cloud_animation=false
		data.cloud_shape=2
		data.cloud_shadows=true
		data.cloud_time=17.0
		data.indirect=0
		data.local_fog=false
		data.depth=false
		data.grade=false
		data.wetness=[0.0,0.65,0.1][weather]
		check(c.apply(data,true),"Apply weather")
		scene.cinematic.tick(20.0,p)
		await frames(45)
		var env:Environment=scene.cinematic._env
		var base:float=env.ambient_light_energy
		var sky:float=env.ambient_light_sky_contribution
		for variant in [0,1,2,3,4]:
			# Isolate ambient transport, keep solar energy, fog and exposure fixed.
			env.ambient_light_energy=base*[1.0,0.7,0.5,0.7,0.85][variant]
			env.ambient_light_sky_contribution=[sky,0.85,0.85,1.0,1.0][variant]
			await frames(24)
			await capture("w%d_v%d"%[weather,variant])
			rows.append({"weather":weather,"variant":variant,"ambient":env.ambient_light_energy,"sky_contribution":env.ambient_light_sky_contribution,"sun_energy":scene.sun.light_energy,"exposure":env.tonemap_exposure})
		env.ambient_light_energy=base
		env.ambient_light_sky_contribution=sky
		await frames(24)
		await capture("w%d_restore"%weather)
		check(difference(Image.load_from_file(output.path_join("w%d_v0.png"%weather)),Image.load_from_file(output.path_join("w%d_restore.png"%weather)))<0.005,"Restore baseline")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"rows":rows},"\t"))
		report.close()
	quit(0 if failures==0 else 1)
