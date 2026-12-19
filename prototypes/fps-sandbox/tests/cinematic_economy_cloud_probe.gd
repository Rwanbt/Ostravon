extends "res://tests/cinematic_vegetation_shadow_lod_probe.gd"
const Budget=preload("res://labs/shader_light_weather_lab/render_budget.gd")

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not args[0].begins_with("res://.godot/economy-cloud-") or DisplayServer.get_name()=="headless":
		quit(1)
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	root.size=Vector2i(1280,720)
	root.grab_focus()
	var scene:=LAB.instantiate()
	root.add_child(scene)
	current_scene=scene
	if not scene.landscape_ready:
		quit(1)
		return
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	scene.lab_panel.hide()
	var data:=Budget.preset(Profile.defaults(0),0,"forward_plus")
	data.sun_elevation=12.0
	data.cloud_animation=false
	if not scene.lab_controller.apply(data,true):
		quit(1)
		return
	var clouds=scene.cinematic.clouds
	var camera:Camera3D=scene.player.first_person_camera
	camera.make_current()
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var rows:Array=[]
	var reference:Array[Image]=[]
	var changes:Array[float]=[]
	var restoration:Array[float]=[]
	for quarter in [false,true,false]:
		clouds.set_quarter_resolution(quarter)
		await frames(60)
		var timings:Array[float]=[]
		var focused:=0
		for i in 120:
			var point:=Vector2(-20,15).lerp(Vector2(-9,12),float(i)/119.0)
			camera.global_position=Vector3(point.x,Terrain.surface_height_at(point.x,point.y)+1.7,point.y)
			camera.look_at(camera.global_position+Vector3(0.45,0.12,-1),Vector3.UP)
			clouds.tick(0.25,camera.global_position)
			await RenderingServer.frame_post_draw
			focused+=int(root.has_focus())
			var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			if ms>0.0: timings.append(ms)
			if i in [30,60,90,119]:
				var image:=root.get_texture().get_image()
				var n:=i/30-1 if i<119 else 3
				if rows.is_empty(): reference.append(image)
				elif quarter: changes.append(difference(reference[n],image))
				else: restoration.append(difference(reference[n],image))
		rows.append({"quarter":quarter,"focused_frames":focused,"gpu":Stats.summarize(timings,120)})
	var file:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	file.store_string(JSON.stringify({"rows":rows,"changed":changes,"restored":restoration,"device":RenderingServer.get_video_adapter_name()},"\t"))
	file.close()
	print("Economy clouds: ",rows," changed ",changes," restored ",restoration)
	scene.queue_free()
	await process_frame
	quit(0)
