extends "res://tests/shader_light_weather_lab_probe.gd"
const LAB=preload("res://labs/shader_light_weather_lab/shader_light_weather_lab.tscn")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/puddle-playable-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	var controller=scene.lab_controller
	var data:Dictionary=controller.settings.duplicate(true)
	data.cloud_animation=false
	data.cloud_shadows=false
	data.rain_visible=false
	data.wetness=1.0
	data.puddle_retention=1.0
	check(controller.apply(data,true),"Wet reference")
	scene.lab_panel.hide()
	scene.jump_to_view(0)
	for i in 45: await physics_frame
	var camera:Camera3D=scene.player.first_person_camera
	camera.look_at(camera.global_position+Vector3(0,-0.75,-1.0),Vector3.UP)
	scene.cinematic.tick(20.0,camera.global_position)
	await frames(12)
	for mode in [0,1,2,3,4,5,6]:
		data.puddles=mode in [1,2,3,5,6]
		data.puddle_retention=0.0 if mode==3 else (0.65 if mode in [5,6] else 1.0)
		data.wetness=0.65 if mode==6 else 1.0
		data.indirect=1 if mode==2 else 0
		check(controller.apply(data,true),"Puddle mode")
		await frames(30)
		await capture("mode_%d"%mode)
	var baseline:=Image.load_from_file(output.path_join("mode_0.png"))
	var wet:=Image.load_from_file(output.path_join("mode_1.png"))
	var no_retention:=Image.load_from_file(output.path_join("mode_3.png"))
	var restored:=Image.load_from_file(output.path_join("mode_4.png"))
	var change:=difference(baseline,wet)
	var zero:=difference(baseline,no_retention)
	var restored_delta:=difference(baseline,restored)
	check(change>0.005,"Puddle response visible")
	check(zero<0.005,"Zero retention restores wet reference")
	check(restored_delta<0.005,"Disable restores wet reference")
	var moderate:=difference(baseline,Image.load_from_file(output.path_join("mode_5.png")))
	check(moderate>0.005 and moderate<change,"Default retention creates fewer puddles")
	var reflection_delta:=difference(wet,Image.load_from_file(output.path_join("mode_2.png")))
	data.wetness=1.0
	data.receiver=2
	data.cloud_shape=2
	data.puddles=true
	data.puddle_retention=1.0
	check(controller.apply(data,true),"PBR receiver")
	await frames(20)
	var terrain:ShaderMaterial=scene.terrain.get_node("Landscape").material_override
	check(terrain.get_shader_parameter("puddles_enabled") and is_equal_approx(float(terrain.get_shader_parameter("puddle_retention")),1.0),"Continuous terrain puddle uniforms")
	await capture("pbr")
	data.wetness=0.0
	check(controller.apply(data,true),"Dry state")
	await frames(10)
	await capture("dry_enabled")
	data.puddles=false
	check(controller.apply(data,true),"Dry disabled")
	await frames(10)
	await capture("dry_disabled")
	var dry_delta:=difference(Image.load_from_file(output.path_join("dry_enabled.png")),Image.load_from_file(output.path_join("dry_disabled.png")))
	check(dry_delta<0.005,"Dry state invariant")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"size":str(baseline.get_size()),"changed_fraction":change,"zero_retention_fraction":zero,"restored_fraction":restored_delta,"dry_fraction":dry_delta,"default_retention_fraction":moderate,"ssr_difference_fraction":reflection_delta},"\t"))
		report.close()
	print("PUDDLE PLAYABLE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)

func difference(a:Image,b:Image)->float:
	var count:=0
	var total:=0
	for y in range(0,a.get_height(),4):
		for x in range(0,a.get_width(),4):
			var d:=a.get_pixel(x,y)-b.get_pixel(x,y)
			count+=int(maxf(absf(d.r),maxf(absf(d.g),absf(d.b)))>2.1/255.0)
			total+=1
	return float(count)/float(total)
