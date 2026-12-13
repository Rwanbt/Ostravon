extends "res://tests/cinematic_puddle_playable_probe.gd"
const Batch=preload("res://systems/lighting/cinematic_instance_batch.gd")
const Budget=preload("res://labs/shader_light_weather_lab/render_budget.gd")
const Metrics=preload("res://labs/shader_light_weather_lab/memory_metrics.gd")
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")

func _legacy_allocate(mm:MultiMesh,capacity:int,count:int)->void:
	mm.visible_instance_count=0
	mm.instance_count=capacity
	for i in capacity: mm.set_instance_transform(i,Transform3D.IDENTITY)
	mm.visible_instance_count=count

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/weather-memory-parity-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	var data:=Profile.defaults()
	data.cloud_animation=false
	data.cloud_shadows=false
	data.rain_visible=true
	data.rain_rate=1.0
	data.snow_visible=true
	data.snowfall=1.0
	data.splash_visible=true
	data.splash_animation=false
	data.splash_strength=1.0
	data.wetness=1.0
	data.surface_wetness=1.0
	data.puddles=true
	data.wind_x=0.0
	data.wind_z=0.0
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	var camera:Camera3D=scene.player.first_person_camera
	var pos:=Vector3(-16,Terrain.height_at(-16,15)+0.62,15)
	camera.global_position=pos
	camera.look_at(pos+Vector3(0,-0.5,-1),Vector3.UP)
	camera.make_current()
	root.grab_focus()
	await frames(12)
	var results:Array[Dictionary]=[]
	for tier in [0,1,2]:
		var preset:=Budget.preset(data,tier,RenderingServer.get_current_rendering_method())
		preset.clouds=false
		preset.local_fog=false
		preset.indirect=0
		preset.depth=false
		check(c.apply(preset,true),"Apply parity budget")
		c.rain.tick(0.0,pos)
		c.snow.tick(0.0,pos)
		c.splash.tick(0.0,pos)
		scene.cinematic.tick(20.0,pos)
		await frames(18)
		var batches:=[c.rain._node.multimesh,c.snow._node.multimesh,c.splash._node.multimesh]
		var counts:Array[int]=[]
		var capacities:Array[int]=[]
		for mm:MultiMesh in batches:
			capacities.append(mm.instance_count)
			counts.append(mm.visible_instance_count)
			check(mm.get_instance_transform(0).is_equal_approx(Transform3D.IDENTITY) and mm.get_instance_transform(mm.instance_count-1).is_equal_approx(Transform3D.IDENTITY),"Identity transforms")
		await capture("bounded_%d"%tier)
		var bounded:=Metrics.engine()
		for i in 3: _legacy_allocate(batches[i],[16384,16384,3072][i],counts[i])
		await frames(18)
		await capture("legacy_%d"%tier)
		var legacy:=Metrics.engine()
		var a:=Image.load_from_file(output.path_join("bounded_%d.png"%tier))
		var b:=Image.load_from_file(output.path_join("legacy_%d.png"%tier))
		var delta:=difference(a,b)
		check(delta<0.00001,"Identical render after allocation change")
		for i in 3:
			Batch.resize(batches[i],capacities[i])
			batches[i].visible_instance_count=counts[i]
		await frames(12)
		await capture("restored_%d"%tier)
		var restored:=difference(a,Image.load_from_file(output.path_join("restored_%d.png"%tier)))
		check(restored<0.00001,"Restore bounded rendering")
		results.append({"tier":tier,"visible_counts":counts,"capacities":capacities,"legacy_delta_fraction":delta,"restored_delta_fraction":restored,"bounded_buffer_bytes":bounded.buffer_bytes,"legacy_buffer_bytes":legacy.buffer_bytes})
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"renderer":RenderingServer.get_current_rendering_method(),"device":RenderingServer.get_video_adapter_name(),"results":results},"\t"))
		report.close()
	print("MEMORY PARITY ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
