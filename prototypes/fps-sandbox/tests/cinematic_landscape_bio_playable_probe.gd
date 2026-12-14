extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/landscape-bio-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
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
	var rock_pos:=Vector3.ZERO
	var rock_size:=0.0
	var best:=INF
	var shrub:=Vector3.ZERO
	var shrub_best:=INF
	var count:=0
	for node in scene.details.get_children():
		if String(node.name).begins_with("RockCluster"):
			count+=node.multimesh.instance_count
			for i in node.multimesh.instance_count:
				var t:Transform3D=node.multimesh.get_instance_transform(i)
				var size:=t.basis.get_scale().length()
				var score:=Vector2(t.origin.x+25,t.origin.z+22).length()/maxf(size,0.1)
				if size>1.3 and score<best:
					best=score
					rock_pos=t.origin
					rock_size=size
		elif String(node.name).ends_with("_3") and not String(node.name).begins_with("Grass_Far_"):
			for i in node.multimesh.instance_count:
				var p:Vector3=node.multimesh.get_instance_transform(i).origin
				var dist:=Vector2(p.x+32,p.z+26).length()
				if dist<shrub_best:
					shrub_best=dist
					shrub=p
	check(best<INF and shrub_best<100 and c.climate.state().rock_nodes==4 and count==649,"Actual rock and shrub batches present")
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
		data.surface_wetness=0.0
		check(c.apply(data,true),"Fixed material review profile")
		var mats:Array[ShaderMaterial]=[]
		for mat in c.climate._rock_materials.values():
			mats.append(mat)
			if scene.cloud_receivers._variants.has(mat): mats.append(scene.cloud_receivers._variants[mat])
		mats.append_array(c.vegetation._published)
		var same:=not mats.is_empty()
		for mat in mats: same=same and mat.get_shader_parameter("bio_colonization")==1.0
		check(same,"All eligible materials enable colonization")
		for view in ["rock","shrub"]:
			var position:=rock_pos if view=="rock" else shrub
			var offset:=Vector3(0,rock_size*0.52,rock_size*0.82) if view=="rock" else Vector3(0,0.12,0.30)
			camera.global_position=position+offset
			camera.look_at(position+Vector3(0,0.10,0),Vector3.UP)
			camera.fov=42.0
			camera.make_current()
			scene.cinematic.tick(20.0,camera.global_position)
			await frames(24)
			var label:="r%d_%s"%[receiver,view]
			var timings:Array[Dictionary]=[]
			for enabled in [false,true,false]:
				for mat in mats: mat.set_shader_parameter("bio_colonization",1.0 if enabled else 0.0)
				await frames(18)
				await capture(label+"_%d"%timings.size())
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
				timings.append({"colonization":enabled,"samples":values.size(),"p50_ms":values[ceili(values.size()*0.5)-1],"p95_ms":values[ceili(values.size()*0.95)-1]})
			var original:=Image.load_from_file(output.path_join(label+"_0.png"))
			var delta:=difference(original,Image.load_from_file(output.path_join(label+"_1.png")))
			var restored:=difference(original,Image.load_from_file(output.path_join(label+"_2.png")))
			check(delta>0.001,"Visible colonization on "+view)
			check(restored<0.005,"Exact visual restoration")
			rows.append({"receiver":receiver,"view":view,"changed_fraction":delta,"restored_fraction":restored,"timings":timings})
			print("LANDSCAPE BIO ",rows[-1])
			for mat in mats: mat.set_shader_parameter("bio_colonization",1.0)
		data.surface_wetness=1.0
		check(c.apply(data,true),"Wet colonies")
		await frames(24)
		await capture("r%d_wet"%receiver)
		data.vegetation=false
		check(c.apply(data,true),"Disable colonization through profile")
		var disabled:=true
		for mat in mats: disabled=disabled and mat.get_shader_parameter("bio_colonization")==0.0
		check(disabled,"All eligible materials disabled")

	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"instances":scene.details.get_meta("grass_count"),"triangles":scene.details.get_meta("grass_triangles"),"rows":rows},"\t"))
	report.close()
	print("LANDSCAPE BIO: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
