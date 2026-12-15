extends "res://tests/cinematic_vegetation_lod_playable_probe.gd"

var candidate:="organic"
var uncapped:=false

func image_error(a:Image,b:Image)->float:
	var sum:=0.0
	var n:=0
	for y in range(0,a.get_height(),4):
		for x in range(0,a.get_width(),4):
			var d:=a.get_pixel(x,y)-b.get_pixel(x,y)
			sum+=(absf(d.r)+absf(d.g)+absf(d.b))/3.0
			n+=1
	return sum/float(n)

func set_mode(c:RefCounted,enabled:bool)->void:
	c.set_organic_detail_lod(enabled if candidate=="organic" else false)
	c.set_terrain_sparse_layers(enabled if candidate=="sparse" else false)

func all_modes(c:RefCounted,scene:Node3D,enabled:bool)->bool:
	if c._base_material.get_shader_parameter("terrain_sparse_layers")!=(enabled and candidate=="sparse") or c._terrain.material_override.get_shader_parameter("terrain_sparse_layers")!=(enabled and candidate=="sparse"): return false
	enabled=enabled and candidate=="organic"
	var materials:Array[ShaderMaterial]=[c._base_material,c._terrain.material_override]
	for mat in c.vegetation._materials.values()+c.climate._rock_materials.values():
		materials.append(mat)
		if scene.cloud_receivers._variants.has(mat): materials.append(scene.cloud_receivers._variants[mat])
	for mat in materials:
		if mat.get_shader_parameter("organic_detail_lod")!=enabled: return false
	return true

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size() not in [1,2,3] or RegEx.create_from_string("^res://[.]godot/organic-shader-lod-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		quit(1)
		return
	if args.size()>=2:
		candidate=args[1]
		if candidate not in ["organic","sparse"]:
			quit(1)
			return
	if args.size()==3:
		if args[2]!="uncapped":
			quit(1)
			return
		uncapped=true
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	root.min_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	Engine.max_fps=0 if uncapped else 60
	if uncapped: DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var scene:=LAB.instantiate()
	root.add_child(scene)
	current_scene=scene
	if not scene.landscape_ready or scene.lab_controller.settings.is_empty():
		quit(1)
		return
	var c=scene.lab_controller
	var lod:RefCounted=c.vegetation_lod
	set_mode(c,true)
	check(all_modes(c,scene,true),"Requested candidate explicitly enabled")
	var original_signature:=signature(lod)
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	var camera:Camera3D=scene.player.first_person_camera
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var data:=Profile.defaults(0)
	data.cloud_animation=false
	data.cloud_shadows=false
	data.rain_visible=false
	data.snow_visible=false
	data.vegetation=true
	data.vegetation_animation=false
	data.vegetation_wind_response=0.0
	data.vegetation_senescence=0.65
	data.vegetation_wet_response=1.0
	data.surface_wetness=0.7
	data.wetness=0.7
	data.weather_wetness=false
	data.rain_simulation=false
	data.cold_simulation=false
	data.cold_enabled=true
	data.frost_cover=0.25
	data.snow_cover=0.15
	var rows:Array[Dictionary]=[]
	var field:Image=scene.details.get_meta("litter_field")
	var best:=Vector2.ZERO
	var best_score:=-1.0
	for y in range(225,280):
		for x in range(210,240):
			var px:=field.get_pixel(x,y)
			var p:=Vector2(x-255.5,y-255.5)
			var score:=px.r-px.g*0.8-0.007*p.distance_to(Vector2(-25,15))
			if score>best_score:
				best_score=score
				best=p
	for receiver in [0,2]:
		data.receiver=receiver
		check(c.apply(data,true),"Fixed material and weather")
		check(all_modes(c,scene,true),"Optimization propagated to active receiver")
		for view in [0,1,2]:
			var point:Vector2=[Vector2(-20,15),Vector2(-45,-42),best][view]
			var p:Vector3=Vector3(point.x,Terrain.surface_height_at(point.x,point.y)+1.7,point.y)
			if view==2:
				camera.global_position=p+Vector3(0,-0.45,0.65)
				camera.look_at(p-Vector3.UP*1.7,Vector3.UP)
			else:
				camera.global_position=p
				camera.look_at(p+Vector3(0.45,-0.09,-1.0),Vector3.UP)
			camera.make_current()
			scene.cinematic.tick(20.0,camera.global_position)
			# Identical geometry and instance buffers in all A/B/A cases.
			lod.set_enabled(false)
			lod.set_enabled(true)
			lod.update(camera.global_position,10000)
			var active:int=lod.state().active_triangles
			var cases:Array[Dictionary]=[]
			var label:="r%d_v%d"%[receiver,view]
			for enabled in [false,true,false]:
				set_mode(c,enabled)
				check(all_modes(c,scene,enabled),"All eligible material copies synchronized")
				await frames(90 if uncapped else 24)
				await capture(label+"_%d"%cases.size())
				var t:=await timing(rid,75)
				check(t.samples==75 and lod.state().active_triangles==active,"Matched geometry and complete GPU timing")
				cases.append({"enabled":enabled,"timing":t})
			var base:=Image.load_from_file(output.path_join(label+"_0.png"))
			var optimized:=Image.load_from_file(output.path_join(label+"_1.png"))
			var restored:=Image.load_from_file(output.path_join(label+"_2.png"))
			var delta:=difference(base,optimized)
			var error:=image_error(base,optimized)
			var restore:=difference(base,restored)
			check(delta<0.005 and error<0.0001 if candidate=="sparse" else delta<0.03 and error<0.003,"Bounded visual difference")
			check(delta<0.005 if view==2 else true,"Close ground preserves detail")
			check(restore<0.005,"Visual reference restored")
			check(signature(lod)==original_signature,"Instance buffers unchanged")
			rows.append({"receiver":receiver,"view":view,"changed_fraction":delta,"mean_rgb_error":error,"restored_fraction":restore,"triangles":active,"cases":cases})
			print("ORGANIC VIEW ",rows[-1])
			set_mode(c,true)
	var movement:Array[Dictionary]=[]
	data.receiver=0
	check(c.apply(data,true),"Native traversal profile")
	var start:=Vector2(-45,-42)
	var finish:=Vector2(45,34)
	for enabled in [false,true,false]:
		set_mode(c,enabled)
		lod.set_enabled(false)
		lod.set_enabled(true)
		camera.global_position=Vector3(start.x,Terrain.surface_height_at(start.x,start.y)+1.7,start.y)
		lod.update(camera.global_position,10000)
		await frames(90 if uncapped else 30)
		var samples:Array[float]=[]
		var prims:Array[int]=[]
		for i in 240:
			var q:=start.lerp(finish,float(i)/239.0)
			camera.global_position=Vector3(q.x,Terrain.surface_height_at(q.x,q.y)+1.7,q.y)
			camera.look_at(camera.global_position+Vector3(0.45,-0.09,-1),Vector3.UP)
			lod.tick(1.0/60.0,camera.global_position)
			await RenderingServer.frame_post_draw
			var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			if is_finite(ms) and ms>0.0: samples.append(ms)
			prims.append(RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
		samples.sort()
		prims.sort()
		check(samples.size()==240 and signature(lod)==original_signature,"Matched movement and buffers")
		if samples.is_empty():
			quit(1)
			return
		movement.append({"enabled":enabled,"samples":samples.size(),"p50_ms":samples[119],"p95_ms":samples[227],"max_ms":samples[-1],"visible_primitives_p50":prims[119]})
		print("ORGANIC MOVEMENT ",movement[-1])
	check(movement[0].visible_primitives_p50==movement[1].visible_primitives_p50 and movement[1].visible_primitives_p50==movement[2].visible_primitives_p50,"Identical median visible primitives in matched trajectory")
	set_mode(c,true)
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"candidate":candidate,"engine_cap_removed":uncapped,"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"rows":rows,"movement":movement,"buffer_sha256":original_signature},"\t"))
	report.close()
	print("ORGANIC SHADER LOD: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
