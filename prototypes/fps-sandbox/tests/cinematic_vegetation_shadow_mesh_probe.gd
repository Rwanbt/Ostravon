extends "res://tests/cinematic_vegetation_shadow_lod_probe.gd"
const Shadow=preload("res://tests/fixtures/vegetation_shadow_lod.gd")
const Metrics=preload("res://labs/shader_light_weather_lab/memory_metrics.gd")

func signature(proxy:RefCounted)->String:
	var digest:=HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for e in proxy.entries: digest.update(e.node.multimesh.buffer.to_byte_array())
	return digest.finish().hex_encode()

func intact(proxy:RefCounted)->bool:
	for e in proxy.entries:
		if e.node.multimesh.buffer!=e.proxy.multimesh.buffer: return false
		# An inactive proxy can be stale until update() synchronizes it (tier,
		# material, count). Only active proxies must match; others never cast.
		for p in e.proxies.values():
			if p!=e.proxy and p.visible: return false
		if e.low and (e.node.material_override!=e.proxy.material_override or e.node.multimesh.visible_instance_count!=e.proxy.multimesh.visible_instance_count or e.node.multimesh.mesh!=e.mesh or proxy.cache.get(e.mesh)!=e.proxy.multimesh.mesh): return false
		if e.proxy.visible!=e.low or e.node.cast_shadow!=(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if e.low else e.original): return false
	return true

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/vegetation-shadow-mesh-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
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
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	var camera:Camera3D=scene.player.first_person_camera
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var data:=Profile.defaults(0)
	data.cloud_shape=4
	data.cloud_animation=false
	data.cloud_time=17.0
	data.cloud_shadows=false
	data.sun_elevation=37.0
	data.vegetation=true
	data.vegetation_animation=false
	data.vegetation_wind_response=0.65
	data.wind_x=4.0
	data.rain_visible=false
	data.snow_visible=false
	data.rain_simulation=false
	data.cold_simulation=false
	data.receiver=0
	check(c.apply(data,true),"Initial matched profile")
	var p:=Vector3(-20,Terrain.surface_height_at(-20,15)+1.7,15)
	camera.global_position=p
	camera.look_at(p+Vector3(0.45,-0.09,-1.0),Vector3.UP)
	camera.make_current()
	c.vegetation_lod.update(p,10000)
	await frames(80)
	var before_memory:=Metrics.engine()
	var proxy:=Shadow.new()
	check(proxy.attach(scene.details) and proxy.state().eligible_batches==c.vegetation_shadow_lod.state().eligible_batches,"All eligible grass batches have proxies")
	await frames(30)
	var after_memory:=Metrics.engine()
	var original_signature:=signature(proxy)
	check(intact(proxy),"Exact instance buffers and source materials")
	var rows:Array[Dictionary]=[]
	for fixture in [{"weather":0,"elevation":37.0,"point":Vector2(-20,15)},{"weather":0,"elevation":12.0,"point":Vector2(-45,-42)},{"weather":1,"elevation":37.0,"point":Vector2(-20,15)}]:
		data=Profile.defaults(fixture.weather)
		data.cloud_shape=4
		data.cloud_animation=false
		data.cloud_time=17.0
		data.cloud_shadows=fixture.weather==1
		data.sun_elevation=fixture.elevation
		data.vegetation=true
		data.vegetation_animation=false
		data.vegetation_wind_response=0.65
		data.wind_x=4.0
		data.rain_visible=false
		data.snow_visible=false
		data.rain_simulation=false
		data.cold_simulation=false
		data.receiver=0
		check(c.apply(data,true),"Matched weather and sun")
		var point:Vector2=fixture.point
		p=Vector3(point.x,Terrain.surface_height_at(point.x,point.y)+1.7,point.y)
		camera.global_position=p
		camera.look_at(p+Vector3(0.45,-0.09,-1.0),Vector3.UP)
		scene.cinematic.tick(20.0,p)
		c.vegetation_lod.update(p,10000)
		await frames(80)
		if data.cloud_shadows: check(scene.cinematic.clouds.native_shadow.state().cached_projection,"Optical cache ready")
		var states:Array[Dictionary]=[]
		var images:Array[Image]=[]
		for enabled in [false,true,false]:
			proxy.set_enabled(enabled)
			if enabled: proxy.update(p,10000)
			var result:=await _measure(rid)
			check(result.gpu.samples==SAMPLES,"Complete GPU sample window")
			check((proxy.state().reduced_batches>0)==enabled and intact(proxy),"Caster and instance consistency")
			var img:=root.get_texture().get_image()
			images.append(img)
			check(img.save_png(output.path_join("v%d_%d.png"%[rows.size(),states.size()]))==OK,"Capture")
			result["lod"]=proxy.state()
			states.append(result)
		var restored:=difference(images[0],images[2])
		check(restored<0.005,"Restored visual reference")
		check(states[1].visible_primitives==states[0].visible_primitives,"Visible geometry unchanged")
		check(states[1].shadow_primitives<states[0].shadow_primitives,"Shadow primitives reduced")
		rows.append({"weather":fixture.weather,"elevation":fixture.elevation,"point":str(point),"resolution":str(images[0].get_size()),"changed_fraction":difference(images[0],images[1]),"restored_fraction":restored,"states":states,"bracket":Stats.bracket(states[0].gpu.p50_ms,states[1].gpu.p50_ms,states[2].gpu.p50_ms)})
		print("SHADOW MESH VIEW ",rows[-1])
	# Short movement: fixed simulation step, moving camera, actual rendered
	# frames. Synchronize after the visible LOD to avoid mismatched casters.
	proxy.set_enabled(true)
	proxy.update(p,10000)
	var movement:Array[float]=[]
	var switches:=0
	var max_switches:=0
	var path_frames:=240
	for i in path_frames:
		var point:=Vector2(-20,15).lerp(Vector2(-45,-42),float(i)/float(path_frames-1))
		p=Vector3(point.x,Terrain.surface_height_at(point.x,point.y)+1.7,point.y)
		camera.global_position=p
		camera.look_at(p+Vector3(0.45,-0.09,-1.0),Vector3.UP)
		c.vegetation_lod.tick(1.0/60.0,p)
		var start:=Time.get_ticks_usec()
		var changed:int=proxy.tick(1.0/60.0,p)
		movement.append(float(Time.get_ticks_usec()-start)/1000.0)
		switches+=changed
		max_switches=maxi(max_switches,changed)
		await RenderingServer.frame_post_draw
	check(max_switches<=Shadow.BUDGET and switches>0,"Bounded movement transitions")
	proxy.update(p,10000)
	check(intact(proxy) and signature(proxy)==original_signature,"Movement retains instance buffers and material identity")
	var final_state:=proxy.state()
	proxy.restore()
	check(proxy.state().eligible_batches==0 and proxy.state().instance_buffer_bytes==0,"Release proxy resources")
	await frames(45)
	var released_memory:=Metrics.engine()
	var device:=RenderingServer.get_video_adapter_name()
	proxy=null
	c=null
	current_scene=null
	scene.queue_free()
	await process_frame
	await process_frame
	check(not is_instance_valid(scene),"Lab released")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":device,"rows":rows,"memory":{"before":before_memory,"attached":after_memory,"released":released_memory},"movement":{"frames":path_frames,"switches":switches,"max_switches":max_switches,"cpu":Stats.summarize(movement,path_frames),"final_state":final_state},"instance_sha256":original_signature},"\t"))
	report.close()
	print("Vegetation shadow mesh GPU: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
