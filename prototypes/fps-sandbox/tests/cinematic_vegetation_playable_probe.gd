extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/vegetation-playable-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	data.vegetation_animation=false
	data.vegetation_wet_response=1.0
	data.vegetation_wind_response=1.0
	data.wind_x=12.0
	data.wind_z=0.0
	check(c.apply(data,true),"Freeze weather")
	scene.lab_panel.hide()
	# Select a real existing tuft near the outdoor spawn, not a synthetic prop.
	var nearest:=Vector3.ZERO
	var distance:=INF
	for node in c.vegetation._nodes:
		for i in node.multimesh.instance_count:
			var p:Vector3=node.multimesh.get_instance_transform(i).origin
			var d:=Vector2(p.x+16.0,p.z-15.0).length()
			if d<distance and d>2.0:
				distance=d
				nearest=p
	var camera:=Camera3D.new()
	scene.add_child(camera)
	var pos:=nearest+Vector3(0,0.47,1.4)
	camera.global_position=pos
	camera.look_at(nearest+Vector3(0,0.15,0),Vector3.UP)
	camera.fov=55.0
	camera.make_current()
	scene.cinematic.tick(20.0,camera.global_position)
	await frames(12)
	# Compare the inactive lab shader against the actual original StandardMaterial.
	for node in c.vegetation._nodes: node.material_override=c.vegetation._nodes[node][0]
	await capture("original")
	for node in c.vegetation._nodes: node.material_override=c.vegetation._nodes[node][1]
	await capture("inactive")
	var original_delta:=difference(Image.load_from_file(output.path_join("original.png")),Image.load_from_file(output.path_join("inactive.png")))
	check(original_delta<0.005,"Inactive native parity")
	var results:Array[Dictionary]=[]
	for receiver in [0,2]:
		data.receiver=receiver
		data.cloud_shape=2
		for mode in [0,1,2,3,4,5]:
			data.vegetation=mode in [1,2,3,4]
			data.surface_wetness=1.0
			data.vegetation_wet_response=1.0 if mode in [1,4] else 0.0
			data.vegetation_wind_response=1.0 if mode in [2,3,4] else 0.0
			data.vegetation_phase=2.1 if mode==3 else 0.0
			check(c.apply(data,true),"Vegetation mode")
			await frames(12)
			await capture("receiver_%d_%d"%[receiver,mode])
		var baseline:=Image.load_from_file(output.path_join("receiver_%d_0.png"%receiver))
		var moisture:=difference(baseline,Image.load_from_file(output.path_join("receiver_%d_1.png"%receiver)))
		var wind:=difference(baseline,Image.load_from_file(output.path_join("receiver_%d_2.png"%receiver)))
		var phase:=difference(Image.load_from_file(output.path_join("receiver_%d_2.png"%receiver)),Image.load_from_file(output.path_join("receiver_%d_3.png"%receiver)))
		var restored:=difference(baseline,Image.load_from_file(output.path_join("receiver_%d_5.png"%receiver)))
		check(moisture>0.001 and wind>0.001 and phase>0.001,"Visible moisture, bend and motion")
		check(restored<0.005,"Original appearance restored")
		results.append({"receiver":receiver,"moisture_fraction":moisture,"wind_fraction":wind,"phase_fraction":phase,"restored_fraction":restored,"resolution":str(baseline.get_size())})
	data.vegetation=true
	data.vegetation_animation=true
	data.vegetation_wind_response=1.0
	data.vegetation_phase=1.0
	check(c.apply(data,true),"Animation enabled")
	await frames(15)
	var snapshot:Dictionary=c.snapshot()
	check(snapshot.vegetation_phase>1.0,"Persist actual phase")
	check(c.vegetation.state().materials==2,"Native and continuous resources synchronized")
	var timings:Array[Dictionary]=[]
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	for enabled in [false,true,true,false]:
		data.vegetation=enabled
		data.vegetation_animation=true
		data.vegetation_wet_response=1.0
		data.vegetation_wind_response=1.0
		check(c.apply(data,true),"Timing mode")
		await frames(24)
		var samples:Array[float]=[]
		for i in 60:
			await RenderingServer.frame_post_draw
			var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			if is_finite(ms) and ms>0.0: samples.append(ms)
		check(samples.size()==60,"Timing samples")
		if samples.size()==60:
			samples.sort()
			timings.append({"enabled":enabled,"samples":samples.size(),"p50_ms":samples[29],"p95_ms":samples[56],"max_ms":samples[-1]})
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"original_parity_fraction":original_delta,"vegetation":c.vegetation.state(),"results":results,"timings":timings},"\t"))
		report.close()
	print("VEGETATION PLAYABLE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
