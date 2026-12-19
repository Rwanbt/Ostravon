extends "res://tests/cinematic_puddle_playable_probe.gd"
## Real lab A/B/A: isolate terrain geometry/shading from weather and dressing.
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/landscape-relief-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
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
	var instance:MeshInstance3D=scene.terrain.get_node("Landscape")
	var refined:=instance.mesh as ArrayMesh
	var legacy:=Terrain.build_mesh(false)
	if legacy==null:
		quit(1)
		return
	var collision:Shape3D=scene.terrain.get_node("NearCollision/CollisionShape3D").shape
	var refined_triangles:int=refined.surface_get_array_index_len(0)/3
	var legacy_triangles:int=legacy.surface_get_array_index_len(0)/3
	check(refined_triangles>legacy_triangles and refined_triangles<=Terrain.MAX_TRIANGLES,"Bounded denser mesh")
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	scene.details.hide()
	var camera:Camera3D=scene.player.first_person_camera
	var rows:Array[Dictionary]=[]
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	for fixture in [{"weather":0,"view":0},{"weather":1,"view":1},{"weather":2,"view":2}]:
		var label:="w%d_v%d"%[fixture.weather,fixture.view]
		var data:=Profile.defaults(fixture.weather)
		data.cloud_animation=false
		data.cloud_time=17.0
		data.cloud_shape=4
		data.cloud_steps=24
		data.cloud_shadows=false
		data.local_fog=false
		data.depth=false
		data.daylight_balance=true
		data.rain_visible=false
		data.snow_visible=false
		var positions:=[Vector2(-16,15),Vector2(-35,-29),Vector2(35,-32)]
		var directions:=[Vector3(0,0.10,-1),Vector3(-1,0.08,-0.5),Vector3(1,0.07,-0.6)]
		var p:Vector2=positions[fixture.view]
		var pos:=Vector3(p.x,Terrain.surface_height_at(p.x,p.y)+1.65,p.y)
		camera.global_position=pos
		camera.look_at(pos+directions[fixture.view],Vector3.UP)
		camera.make_current()
		check(scene.lab_controller.apply(data,true),"Fixed weather "+label)
		scene.cinematic.tick(20.0,pos)
		await frames(45)
		var samples:Array[Dictionary]=[]
		var material:Material=instance.material_override
		for mesh:Mesh in [legacy,refined,legacy]:
			instance.mesh=mesh
			await frames(24)
			check(instance.material_override==material and scene.terrain.get_node("NearCollision/CollisionShape3D").shape==collision,"Material and physical shape retained")
			await capture(label+"_%d"%samples.size())
			var values:Array[float]=[]
			for i in 90:
				await RenderingServer.frame_post_draw
				var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
				if is_finite(ms) and ms>0.0: values.append(ms)
			check(values.size()>=80,"GPU timing samples")
			values.sort()
			if values.is_empty():
				quit(1)
				return
			samples.append({"refined":mesh==refined,"count":values.size(),"p50_ms":values[ceili(values.size()*0.5)-1],"p95_ms":values[ceili(values.size()*0.95)-1]})
		var first:=Image.load_from_file(output.path_join(label+"_0.png"))
		var improved:=Image.load_from_file(output.path_join(label+"_1.png"))
		var restored:=Image.load_from_file(output.path_join(label+"_2.png"))
		var delta:=difference(first,improved)
		var restore_delta:=difference(first,restored)
		check(first.get_size()==Vector2i(1280,720),"Capture resolution")
		check(delta>0.005,"Visible relief change")
		check(restore_delta<0.005,"Original visual restored")
		rows.append({"case":label,"changed_fraction":delta,"restored_fraction":restore_delta,"timings":samples})
		print("LANDSCAPE RELIEF ",rows[-1])
	# Capture complete integrated scene with the refined mesh and newly seated details.
	instance.mesh=refined
	scene.details.show()
	await frames(24)
	await capture("integrated")
	check(scene.details.visible and instance.mesh==refined,"Integrated relief and dressing")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"legacy_triangles":legacy_triangles,"refined_triangles":refined_triangles,"resolution":[1280,720],"rows":rows},"\t"))
	report.close()
	print("LANDSCAPE RELIEF: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
