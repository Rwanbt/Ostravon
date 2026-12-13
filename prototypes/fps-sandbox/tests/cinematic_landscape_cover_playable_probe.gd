extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/landscape-cover-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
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
	var far:Array[MultiMeshInstance3D]=[]
	var count:=0
	var ground_error:=0.0
	var positions:=0
	var nearest:=Vector3.ZERO
	var nearest_distance:=INF
	for node in c.vegetation._nodes:
		if String(node.name).begins_with("Grass_Far_"):
			far.append(node)
			count+=node.multimesh.instance_count
			for i in range(0,node.multimesh.instance_count,5):
				var p:Vector3=node.multimesh.get_instance_transform(i).origin
				ground_error=maxf(ground_error,absf(p.y+0.025-Terrain.surface_height_at(p.x,p.z)))
				positions+=1
		elif String(node.name).ends_with("_2"):
			for i in node.multimesh.instance_count:
				var p:Vector3=node.multimesh.get_instance_transform(i).origin
				var d:=Vector2(p.x+32,p.z+26).length()
				if d<nearest_distance:
					nearest_distance=d
					nearest=p
	check(count==scene.details.get_meta("far_count") and count>1000 and positions>1000 and ground_error<0.0002,"Actual distant instances on surface")
	check(nearest_distance<100,"Actual broadleaf fixture")
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	var camera:Camera3D=scene.player.first_person_camera
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var rows:Array[Dictionary]=[]
	var data:=Profile.defaults(0)
	data.cloud_animation=false
	data.cloud_shape=4
	data.cloud_time=17.0
	data.cloud_steps=16
	data.cloud_shadows=false
	data.local_fog=false
	data.depth=false
	data.vegetation=false
	data.rain_visible=false
	data.snow_visible=false
	for fixture in [{"weather":0,"view":0},{"weather":2,"view":1}]:
		var label:="cover_%d"%fixture.view
		data.preset=fixture.weather
		var p:=Vector2(35,-32) if fixture.view==0 else Vector2(-32,-26)
		var pos:=Vector3(p.x,Terrain.surface_height_at(p.x,p.y)+(1.65 if fixture.view==0 else 35.0),p.y)
		camera.global_position=pos
		camera.look_at(pos+(Vector3(1,-0.01,-0.6) if fixture.view==0 else Vector3(-1,-0.16,-0.5)),Vector3.UP)
		camera.make_current()
		check(c.apply(data,true),"Fixed scene "+label)
		scene.cinematic.tick(20.0,pos)
		await frames(35)
		var timings:Array[Dictionary]=[]
		for visible in [false,true,false]:
			for node in far: node.visible=visible
			await frames(18)
			await capture(label+"_%d"%timings.size())
			var values:Array[float]=[]
			for i in 60:
				await RenderingServer.frame_post_draw
				var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
				if is_finite(ms) and ms>0.0: values.append(ms)
			check(values.size()>=55,"GPU samples")
			if values.is_empty():
				quit(1)
				return
			values.sort()
			timings.append({"cover":visible,"count":values.size(),"p50_ms":values[ceili(values.size()*0.5)-1],"p95_ms":values[ceili(values.size()*0.95)-1]})
		var baseline:=Image.load_from_file(output.path_join(label+"_0.png"))
		var delta:=difference(baseline,Image.load_from_file(output.path_join(label+"_1.png")))
		var restore:=difference(baseline,Image.load_from_file(output.path_join(label+"_2.png")))
		check(delta>0.0005 and restore<0.005,"Visible distant cover and restoration")
		rows.append({"case":label,"changed_fraction":delta,"restored_fraction":restore,"timings":timings})
		print("COVER ",rows[-1])
	for node in far: node.show()
	# Real near leaf with both receiver modes. Isolate leaf material from wind/moisture.
	var leaf_rows:Array[Dictionary]=[]
	camera.global_position=nearest+Vector3(0,0.22,0.32)
	camera.look_at(nearest+Vector3(0,0.10,0),Vector3.UP)
	camera.fov=52.0
	for receiver in [0,2]:
		data.receiver=receiver
		data.cloud_shadows=false
		data.vegetation=true
		data.vegetation_animation=false
		data.vegetation_wind_response=0.0
		data.vegetation_wet_response=0.0
		check(c.apply(data,true),"Leaf profile")
		await frames(18)
		var mats:Array[ShaderMaterial]=c.vegetation._published
		check(mats.size()==(1 if receiver==0 else 2),"Shared leaf material resources")
		for material in mats: check(material.get_shader_parameter("vegetation_leaf_detail")==1.0,"Leaf detail enabled by controller")
		for step in 3:
			for material in mats: material.set_shader_parameter("vegetation_leaf_detail",1.0 if step==1 else 0.0)
			await frames(12)
			await capture("leaf_%d_%d"%[receiver,step])
		var baseline:=Image.load_from_file(output.path_join("leaf_%d_0.png"%receiver))
		var delta:=difference(baseline,Image.load_from_file(output.path_join("leaf_%d_1.png"%receiver)))
		var restore:=difference(baseline,Image.load_from_file(output.path_join("leaf_%d_2.png"%receiver)))
		check(delta>0.001 and restore<0.005,"Visible leaf material and restoration")
		leaf_rows.append({"receiver":receiver,"changed_fraction":delta,"restored_fraction":restore})
		print("LEAF ",leaf_rows[-1])
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"far_count":count,"far_batches":far.size(),"placement_samples":positions,"placement_max_error_m":ground_error,"cover":rows,"leaf":leaf_rows},"\t"))
	report.close()
	print("LANDSCAPE COVER: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
