extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
const LOD=preload("res://systems/lighting/cinematic_vegetation_lod.gd")
func signature(lod:RefCounted)->String:
	var digest:=HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for entry in lod._entries:
		var mm:MultiMesh=entry.node.multimesh
		digest.update(mm.buffer.to_byte_array())
	return digest.finish().hex_encode()
func timing(rid:RID,count:int)->Dictionary:
	var values:Array[float]=[]
	var prims:Array[int]=[]
	for i in count:
		await RenderingServer.frame_post_draw
		var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if is_finite(ms) and ms>0.0: values.append(ms)
		prims.append(RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
	values.sort()
	prims.sort()
	return {"samples":values.size(),"p50_ms":values[ceili(values.size()*0.5)-1] if not values.is_empty() else 0.0,"p95_ms":values[ceili(values.size()*0.95)-1] if not values.is_empty() else 0.0,"visible_primitives_p50":prims[ceili(prims.size()*0.5)-1]}
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/vegetation-lod-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		quit(1)
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	root.min_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	Engine.max_fps=60
	var scene:=LAB.instantiate()
	root.add_child(scene)
	current_scene=scene
	if not scene.landscape_ready or scene.lab_controller.settings.is_empty():
		quit(1)
		return
	var c=scene.lab_controller
	var lod:RefCounted=c.vegetation_lod
	check(lod.state().eligible_batches>100 and lod.state().reference_triangles==scene.details.get_meta("grass_triangles"),"Actual geometry budget and eligible batches")
	lod.set_enabled(false)
	var original_signature:=signature(lod)
	check(original_signature.length()==64,"GPU instance buffer signature")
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
	data.rain_simulation=false
	data.cold_simulation=false
	data.receiver=0
	check(c.apply(data,true),"Fixed material and weather")
	var rows:Array[Dictionary]=[]
	for point in [Vector2(-20,15),Vector2(-45,-42)]:
		var p:Vector3=Vector3(point.x,Terrain.surface_height_at(point.x,point.y)+1.7,point.y)
		camera.global_position=p
		camera.look_at(p+Vector3(0.45,-0.09,-1.0),Vector3.UP)
		camera.make_current()
		scene.cinematic.tick(20.0,p)
		var cases:Array[Dictionary]=[]
		for enabled in [false,true,false]:
			lod.set_enabled(enabled)
			if enabled: lod.update(p,10000)
			await frames(40)
			await capture("v%d_%d"%[rows.size(),cases.size()])
			var t:=await timing(rid,90)
			check(t.samples==90,"GPU timings complete")
			var state:Dictionary=lod.state()
			check(state.active_triangles<=state.reference_triangles and (state.reduced_batches>0 if enabled else state.reduced_batches==0),"LOD triangle budget and state")
			check(signature(lod)==original_signature,"Real instance buffers unchanged")
			cases.append({"enabled":enabled,"lod":state,"timing":t})
		var base:=Image.load_from_file(output.path_join("v%d_0.png"%rows.size()))
		var delta:=difference(base,Image.load_from_file(output.path_join("v%d_1.png"%rows.size())))
		var restore:=difference(base,Image.load_from_file(output.path_join("v%d_2.png"%rows.size())))
		check(restore<0.005,"Visual reference restored")
		rows.append({"position":[point.x,point.y],"changed_fraction":delta,"restored_fraction":restore,"cases":cases})
		print("LOD VIEW ",rows[-1])
	# Matched traversal A/B/A, initialized at the same camera pose.
	# Simulated 60Hz input and actual rendered frame timing are distinct.
	var start:=Vector2(-45,-42)
	var finish:=Vector2(45,34)
	var path_frames:=240
	var movement:Array[Dictionary]=[]
	for enabled in [false,true,false]:
		lod.set_enabled(enabled)
		camera.global_position=Vector3(start.x,Terrain.surface_height_at(start.x,start.y)+1.7,start.y)
		camera.look_at(camera.global_position+Vector3(0.45,-0.09,-1),Vector3.UP)
		if enabled: lod.update(camera.global_position,10000)
		await frames(40)
		var step_max:=0
		var samples:Array[float]=[]
		var cpu_samples:Array[float]=[]
		var active_min:int=lod.state().reference_triangles
		var active_max:=0
		var prims:Array[int]=[]
		for i in path_frames:
			var q:=start.lerp(finish,float(i)/float(path_frames-1))
			camera.global_position=Vector3(q.x,Terrain.surface_height_at(q.x,q.y)+1.7,q.y)
			camera.look_at(camera.global_position+Vector3(0.45,-0.09,-1),Vector3.UP)
			var t0:=Time.get_ticks_usec()
			step_max=maxi(step_max,lod.tick(1.0/60.0,camera.global_position))
			cpu_samples.append(float(Time.get_ticks_usec()-t0)/1000.0)
			var state:Dictionary=lod.state()
			active_min=mini(active_min,state.active_triangles)
			active_max=maxi(active_max,state.active_triangles)
			await RenderingServer.frame_post_draw
			var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			if is_finite(ms) and ms>0.0: samples.append(ms)
			prims.append(RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
		samples.sort()
		cpu_samples.sort()
		prims.sort()
		check(step_max<=LOD.SWITCH_BUDGET and samples.size()==path_frames,"Movement and bounded switch workload")
		check(signature(lod)==original_signature,"Movement preserves GPU instance buffers")
		if samples.is_empty():
			quit(1)
			return
		movement.append({"enabled":enabled,"samples":samples.size(),"max_switches_per_update":step_max,"active_min":active_min,"active_max":active_max,"p50_ms":samples[ceili(samples.size()*0.5)-1],"p95_ms":samples[ceili(samples.size()*0.95)-1],"max_ms":samples[-1],"visible_primitives_p50":prims[ceili(prims.size()*0.5)-1],"lod_cpu_p95_ms":cpu_samples[ceili(cpu_samples.size()*0.95)-1],"lod_cpu_max_ms":cpu_samples[-1]})
		print("LOD MOVEMENT ",movement[-1])
	check(movement[1].visible_primitives_p50<movement[0].visible_primitives_p50 and movement[1].visible_primitives_p50<movement[2].visible_primitives_p50,"Traversal reduces visible primitives")

	lod.set_enabled(false)
	check(lod.state().active_triangles==lod.state().reference_triangles and signature(lod)==original_signature,"Final reference restored")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"rows":rows,"movement":movement,"buffer_sha256":original_signature},"\t"))
	report.close()
	print("VEGETATION LOD PLAYABLE: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
