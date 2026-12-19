extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/landscape-botanical-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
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
	var nearest:=Vector3.ZERO
	var nearest_distance:=INF
	for node in c.vegetation._nodes:
		if String(node.name).begins_with("Grass_Far_") or not String(node.name).ends_with("_2"): continue
		for i in node.multimesh.instance_count:
			var p:Vector3=node.multimesh.get_instance_transform(i).origin
			var d:=Vector2(p.x+32,p.z+26).length()
			if d<nearest_distance:
				nearest_distance=d
				nearest=p
	check(nearest_distance<100,"Real broadleaf fixture")
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	var camera:Camera3D=scene.player.first_person_camera
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var rows:Array[Dictionary]=[]
	for receiver in [0,2]:
		var data:=Profile.defaults(0)
		data.receiver=receiver
		data.cloud_animation=false
		data.cloud_shape=4
		data.cloud_time=17.0
		data.cloud_shadows=false
		data.local_fog=false
		data.depth=false
		data.vegetation=true
		data.vegetation_animation=false
		data.vegetation_wind_response=0.0
		data.vegetation_wet_response=1.0
		camera.global_position=nearest+Vector3(0,0.22,0.32)
		camera.look_at(nearest+Vector3(0,0.10,0),Vector3.UP)
		camera.fov=52.0
		camera.make_current()
		data.surface_wetness=0.8
		check(c.apply(data,true),"Fixed material review profile")
		scene.cinematic.tick(0.0,camera.global_position)
		await frames(24)
		var mats:Array[ShaderMaterial]=c.vegetation._published
		var same:=not mats.is_empty()
		for mat in mats: same=same and mat.get_shader_parameter("vegetation_botanical")==1.0 and mat.get_shader_parameter("botanical_data")!=null
		check(same,"All material resources share atlas")
		var timings:Array[Dictionary]=[]
		for enabled in [false,true,false]:
			for mat in mats: mat.set_shader_parameter("vegetation_botanical",1.0 if enabled else 0.0)
			await frames(24)
			await capture("r%d_%d"%[receiver,timings.size()])
			var values:Array[float]=[]
			for i in 45:
				await RenderingServer.frame_post_draw
				var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
				if is_finite(ms) and ms>0.0: values.append(ms)
			check(values.size()>=40,"GPU timings")
			if values.is_empty():
				quit(1)
				return
			values.sort()
			timings.append({"botanical":enabled,"samples":values.size(),"p50_ms":values[ceili(values.size()*0.5)-1],"p95_ms":values[ceili(values.size()*0.95)-1]})
		var original:=Image.load_from_file(output.path_join("r%d_0.png"%receiver))
		var delta:=difference(original,Image.load_from_file(output.path_join("r%d_1.png"%receiver)))
		var restored:=difference(original,Image.load_from_file(output.path_join("r%d_2.png"%receiver)))
		check(delta>0.005,"Visible botanical material on real foliage")
		check(restored<0.005,"Exact visual restoration")
		rows.append({"receiver":receiver,"changed_fraction":delta,"restored_fraction":restored,"timings":timings})
		print("LANDSCAPE BOTANICAL ",rows[-1])
		for mat in mats: mat.set_shader_parameter("vegetation_botanical",1.0)

	var data:=Profile.defaults(0)
	data.vegetation=true
	data.vegetation_animation=false
	data.vegetation_wind_response=0.0
	data.vegetation_senescence=0.8
	data.cloud_shape=4
	data.cloud_animation=false
	data.cloud_time=17.0
	data.cloud_shadows=false
	var p:=Vector2(-16,15)
	camera.global_position=Vector3(p.x,Terrain.surface_height_at(p.x,p.y)+1.65,p.y)
	camera.look_at(camera.global_position+Vector3(0,-0.13,-1),Vector3.UP)
	camera.fov=75.0
	check(c.apply(data,true),"Integrated dry meadow")
	await frames(24)
	await capture("meadow_aged")
	data.vegetation_senescence=0.0
	check(c.apply(data,true),"Integrated green meadow")
	await frames(24)
	await capture("meadow_green")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"instances":scene.details.get_meta("grass_count"),"triangles":scene.details.get_meta("grass_triangles"),"rows":rows},"\t"))
	report.close()
	print("LANDSCAPE BOTANICAL: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
