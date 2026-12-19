extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
const Details=preload("res://labs/material_lab/cinematic_landscape_details.gd")
const Vegetation=preload("res://systems/lighting/cinematic_vegetation.gd")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/landscape-dressing-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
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
	var legacy:=Details.build_legacy()
	if legacy==null:
		quit(1)
		return
	legacy.name="LegacyDetails"
	scene.add_child(legacy)
	var adapter:=Vegetation.new()
	check(adapter.attach(legacy),"Legacy material parity")
	adapter.configure(false,false,0.0,Vector2.ZERO,0.0,0.0,true)
	adapter.publish(null,0.0)
	legacy.hide()
	var current:Node3D=scene.details
	var samples_count:=0
	var error:=0.0
	var clear:=true
	for node in scene.lab_controller.vegetation._nodes:
		for i in range(0,node.multimesh.instance_count,29):
			var p:Vector3=node.multimesh.get_instance_transform(i).origin
			error=maxf(error,absf(p.y+0.025-Terrain.surface_height_at(p.x,p.z)))
			clear=clear and (absf(p.x)>10.0 or absf(p.z)>13.0)
			samples_count+=1
	check(samples_count>1000 and error<0.0002 and clear,"Actual GPU instance placement and clear pad")
	check(current.get_meta("grass_count")>legacy.get_meta("grass_count")*2,"Substantially denser habitat")
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	var camera:Camera3D=scene.player.first_person_camera
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var rows:Array[Dictionary]=[]
	for fixture in [{"weather":0,"view":0},{"weather":2,"view":1},{"weather":1,"view":2}]:
		var label:="w%d_v%d"%[fixture.weather,fixture.view]
		var data:=Profile.defaults(fixture.weather)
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
		var positions:=[Vector2(-16,15),Vector2(35,-32),Vector2(-32,-26)]
		var directions:=[Vector3(0,-0.09,-1),Vector3(1,-0.07,-0.6),Vector3(-1,-0.30,-0.6)]
		var p:Vector2=positions[fixture.view]
		var pos:=Vector3(p.x,Terrain.surface_height_at(p.x,p.y)+(0.65 if fixture.view==2 else 1.65),p.y)
		camera.global_position=pos
		camera.look_at(pos+directions[fixture.view],Vector3.UP)
		camera.make_current()
		check(scene.lab_controller.apply(data,true),"Fixed weather "+label)
		scene.cinematic.tick(20.0,pos)
		await frames(35)
		var samples:Array[Dictionary]=[]
		for modern in [false,true,false]:
			current.visible=modern
			legacy.visible=not modern
			await frames(20)
			await capture(label+"_%d"%samples.size())
			var values:Array[float]=[]
			for i in 60:
				await RenderingServer.frame_post_draw
				var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
				if is_finite(ms) and ms>0.0: values.append(ms)
			check(values.size()>=55,"GPU timing samples")
			values.sort()
			if values.is_empty():
				quit(1)
				return
			samples.append({"modern":modern,"count":values.size(),"p50_ms":values[ceili(values.size()*0.5)-1],"p95_ms":values[ceili(values.size()*0.95)-1]})
		var first:=Image.load_from_file(output.path_join(label+"_0.png"))
		var improved:=Image.load_from_file(output.path_join(label+"_1.png"))
		var restored:=Image.load_from_file(output.path_join(label+"_2.png"))
		var delta:=difference(first,improved)
		var restore_delta:=difference(first,restored)
		check(delta>0.005,"Visible dressing change")
		check(restore_delta<0.005,"Legacy dressing restored")
		rows.append({"case":label,"changed_fraction":delta,"restored_fraction":restore_delta,"timings":samples})
		print("LANDSCAPE DRESSING ",rows[-1])
	legacy.hide()
	current.show()
	var wet:=Profile.defaults(1)
	wet.cloud_shape=4
	wet.cloud_time=17.0
	wet.cloud_animation=false
	wet.receiver=2
	wet.vegetation=true
	wet.vegetation_animation=false
	wet.surface_wetness=1.0
	wet.vegetation_wet_response=1.0
	wet.vegetation_wind_response=1.0
	wet.wind_x=12.0
	wet.wind_z=0.0
	check(scene.lab_controller.apply(wet,true),"Weather and PBR integrated")
	scene.cinematic.tick(20.0,camera.global_position)
	await frames(35)
	scene.cinematic.tick(0.0,camera.global_position)
	scene.cloud_receivers.update(scene.cinematic.clouds)
	await frames(12)
	check(scene.lab_controller.vegetation.state().instances==current.get_meta("grass_count") and scene.lab_controller.vegetation.state().materials==2 and scene.cloud_receivers.state().grass==scene.lab_controller.vegetation.state().chunks,"All new batches use weather and PBR")
	await capture("integrated_wet")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"legacy_grass":legacy.get_meta("grass_count"),"legacy_rocks":legacy.get_meta("rock_count"),"grass":current.get_meta("grass_count"),"rocks":current.get_meta("rock_count"),"species":current.get_meta("species_counts"),"batches":current.get_child_count(),"geometry_triangles":current.get_meta("grass_triangles"),"placement_samples":samples_count,"placement_max_error_m":error,"rows":rows},"\t"))
	report.close()
	adapter.restore()
	print("LANDSCAPE DRESSING: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
