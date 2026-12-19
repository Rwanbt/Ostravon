extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
const Stats=preload("res://tests/shader_weather_benchmark_stats.gd")
const SAMPLES:=60

func _measure(rid:RID)->Dictionary:
	await frames(40)
	var gpu:Array[float]=[]
	var shadow:Array[float]=[]
	var visible:Array[float]=[]
	var focused:=0
	for i in SAMPLES:
		await RenderingServer.frame_post_draw
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		shadow.append(float(root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)))
		visible.append(float(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)))
		focused+=int(root.has_focus())
	shadow.sort()
	visible.sort()
	return {"gpu":Stats.summarize(gpu,SAMPLES),"shadow_primitives":shadow[29],"visible_primitives":visible[29],"focused_frames":focused}

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/vegetation-shadow-lod-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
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
		push_error("Review runtime unavailable")
		quit(1)
		return
	var c=scene.lab_controller
	var lod:RefCounted=c.vegetation_shadow_lod
	check(lod.state().eligible_batches>100 and not lod.state().enabled,"Real grass batches registered; opt-in disabled")
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	var camera:Camera3D=scene.player.first_person_camera
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var rows:Array[Dictionary]=[]
	for weather in [0,1]:
		var data:=Profile.defaults(weather)
		data.cloud_shape=4
		data.cloud_animation=false
		data.cloud_time=17.0
		data.cloud_shadows=weather==1
		data.sun_elevation=37.0
		data.vegetation=true
		data.vegetation_animation=false
		data.vegetation_wind_response=0.0
		data.rain_visible=false
		data.snow_visible=false
		data.rain_simulation=false
		data.cold_simulation=false
		data.receiver=0
		check(c.apply(data,true),"Matched weather %d"%weather)
		for point in [Vector2(-20,15),Vector2(-45,-42)]:
			var p:=Vector3(point.x,Terrain.surface_height_at(point.x,point.y)+1.7,point.y)
			camera.global_position=p
			camera.look_at(p+Vector3(0.45,-0.09,-1.0),Vector3.UP)
			camera.make_current()
			scene.cinematic.tick(20.0,p)
			c.vegetation_lod.update(p,10000)
			await frames(80)
			if data.cloud_shadows:
				check(scene.cinematic.clouds.native_shadow.state().cached_projection,"Native optical cache published")
			var states:Array[Dictionary]=[]
			var images:Array[Image]=[]
			for enabled in [false,true,false]:
				lod.set_enabled(enabled)
				if enabled: lod.update(p,scene.sun.global_basis.z)
				var result:=await _measure(rid)
				check(result.gpu.samples==SAMPLES,"Complete GPU sample window")
				check((lod.state().reduced_batches>0)==enabled,"Expected shadow caster state")
				var img:=root.get_texture().get_image()
				images.append(img)
				check(img.save_png(output.path_join("w%d_v%d_%d.png"%[weather,rows.size(),states.size()]))==OK,"Capture")
				result["lod"]=lod.state()
				states.append(result)
			var restored:=difference(images[0],images[2])
			check(restored<0.005,"Restored visual reference")
			check(states[1].visible_primitives==states[0].visible_primitives,"Visible primitive budget unchanged")
			check(states[1].shadow_primitives<states[0].shadow_primitives,"Shadow primitive budget reduced")
			var row:Dictionary={"weather":weather,"point":str(point),"resolution":str(images[0].get_size()),"changed_fraction":difference(images[0],images[1]),"restored_fraction":restored,"states":states,"bracket":Stats.bracket(states[0].gpu.p50_ms,states[1].gpu.p50_ms,states[2].gpu.p50_ms)}
			rows.append(row)
			print("SHADOW LOD ",row)
	# Check restoration when moving to the formerly distant batch and at low sun.
	lod.set_enabled(true)
	lod.update(camera.global_position,Vector3.UP)
	lod.update(camera.global_position,Vector3(1,0.2,0).normalized())
	check(lod.state().reduced_batches==0,"Low sun preserves all casters")
	lod.set_enabled(false)
	var device:=RenderingServer.get_video_adapter_name()
	# Explicitly release the live lab before quitting, including the frame
	# callback and the projection and vegetation adapters.
	lod=null
	c=null
	current_scene=null
	scene.queue_free()
	await process_frame
	await process_frame
	check(not is_instance_valid(scene),"Lab released before exit")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":device,"rows":rows},"\t"))
	report.close()
	print("Vegetation shadow LOD GPU: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
