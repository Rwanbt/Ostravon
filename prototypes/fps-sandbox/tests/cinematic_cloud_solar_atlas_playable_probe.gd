extends "res://tests/cinematic_projection_playable_probe.gd"
## C8.6: production solar transmission atlas in the real landscape. Parity of
## the refactored sky with the pre-C8.6 shader, A/B/A per weather, a moving
## weather transition, memory counters and a walking route, atlas off and on.
const PRE_C86_SKY:="res://tests/fixtures/cinematic_cloud_sky_c85j.gdshader"
const THRESHOLD:=2.0/255.0
var clouds
var images:Dictionary={}

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/cloud-solar-atlas-playable-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		fail("Fresh Forward+ output required")
		return
	out=args[0]
	if DirAccess.dir_exists_absolute(out) or DirAccess.make_dir_absolute(out)!=OK:
		fail("Fresh output required")
		return
	root.min_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	root.grab_focus()
	Engine.max_fps=60
	scene=WALK.instantiate()
	root.add_child(scene)
	if not scene.landscape_ready:
		fail("Landscape unavailable")
		return
	player=scene.player
	for child in scene.get_children():
		if child is PauseMenu: child.free()
	scene.controls.set_capture(false)
	scene.controls.set_physics_process(false)
	scene.controls.set_process_unhandled_input(false)
	var input:=player.get_node("GunplayWeapon/Input")
	input.set_physics_process(false)
	input.set_process_unhandled_input(false)
	scene.hud.hide()
	scene._notice.hide()
	await physics(45)
	clouds=scene.cinematic.clouds
	clouds.animation_enabled=false
	clouds.set_time(17.0)
	if not player.is_on_floor() or not scene.set_cinematic_state(0,0.0) or not clouds.set_shape_mode(4):
		fail("Atmospheric volume unavailable")
		return
	# Look up toward the cloud deck so the sky occupies most of the frame.
	player.set_network_intent(Vector2.ZERO,0.12,0.35,false,false,false)
	await physics(60)
	var report:={"device":RenderingServer.get_video_adapter_name(),"focused":root.has_focus()}
	report.parity=await _parity()
	if report.parity.is_empty(): return
	report.static=[]
	for weather in [0,1,2]:
		var row:=await _static(weather)
		if row.is_empty(): return
		report.static.append(row)
	report.memory=await _memory()
	if report.memory.is_empty(): return
	report.transition=[]
	for enabled in [false,true,false,true]:
		var row:=await _transition(enabled)
		if row.is_empty(): return
		report.transition.append(row)
	report.motion=[]
	for enabled in [false,true,false]:
		var row:=await _motion(enabled)
		if row.is_empty(): return
		report.motion.append(row)
	report.captures=captures
	report.routes=routes
	var file:=FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	if file==null:
		fail("Report failed")
		return
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print("SOLAR ATLAS PLAYABLE PASS ",captures.size()," captures")
	scene.queue_free()
	await process_frame
	quit(0)

func _shot(label:String)->Image:
	if not await capture(label): return null
	var im:=root.get_texture().get_image()
	images[label]=im
	return im

func difference(a:Image,b:Image)->float:
	if a==null or b==null or a.get_size()!=b.get_size(): return 1.0
	var changed:=0
	var total:=0
	for y in range(0,a.get_height(),4):
		for x in range(0,a.get_width(),4):
			var p:=a.get_pixel(x,y)
			var q:=b.get_pixel(x,y)
			total+=1
			if maxf(absf(p.r-q.r),maxf(absf(p.g-q.g),absf(p.b-q.b)))>THRESHOLD: changed+=1
	return float(changed)/float(total)

func _wait_current(limit:int=240)->bool:
	for i in limit:
		await RenderingServer.frame_post_draw
		if clouds.solar_atlas.state().current: return true
	return false

func _parity()->Dictionary:
	var material:ShaderMaterial=clouds._material
	var current:Shader=material.shader
	var legacy:=Shader.new()
	legacy.code=FileAccess.get_file_as_string(PRE_C86_SKY)
	if legacy.code.is_empty():
		fail("Pre-C8.6 sky fixture missing")
		return {}
	var a:=await _shot("parity_current")
	material.shader=legacy
	var b:=await _shot("parity_pre_c86")
	material.shader=current
	var c:=await _shot("parity_restored")
	if a==null or b==null or c==null:
		fail("Parity capture failed")
		return {}
	var row:={"current_vs_pre_c86":difference(a,b),"restored":difference(a,c),"identical_bytes":a.get_data()==b.get_data()}
	if row.current_vs_pre_c86>0.0 or row.restored>0.0:
		fail("Atlas-off sky differs from the pre-C8.6 shader: "+str(row))
		return {}
	return row

func _static(weather:int)->Dictionary:
	if not scene.set_cinematic_state(weather,0.0) or not clouds.set_shape_mode(4):
		fail("Weather unavailable")
		return {}
	await physics(30)
	var states:Array[Dictionary]=[]
	var shots:Array[Image]=[]
	for enabled in [false,true,false]:
		if not clouds.set_solar_atlas(enabled) or (enabled and not await _wait_current()):
			fail("Atlas switch failed")
			return {}
		if clouds._material.get_shader_parameter("cloud_solar_atlas_enabled")!=enabled:
			fail("Sky atlas uniform mismatch")
			return {}
		var im:=await _shot("static_w%d_%d"%[weather,states.size()])
		var t:=await _timing(states.size())
		if im==null or t.is_empty():
			fail("Static measurement failed")
			return {}
		shots.append(im)
		states.append(t)
	var row:={"weather":weather,"coverage":clouds.state().coverage,"states":states,"changed":difference(shots[0],shots[1]),"restored":difference(shots[0],shots[2]),
		"marginal_ms":(states[0].p50_ms+states[2].p50_ms)*0.5-states[1].p50_ms,"reference_drift_ms":absf(states[0].p50_ms-states[2].p50_ms)}
	if row.restored>0.0:
		fail("Reference not restored after atlas")
		return {}
	return row

func _memory()->Dictionary:
	clouds.set_solar_atlas(false)
	for i in 8: await RenderingServer.frame_post_draw
	var before:=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	if not clouds.set_solar_atlas(true) or not await _wait_current():
		fail("Atlas unavailable for memory")
		return {}
	for i in 8: await RenderingServer.frame_post_draw
	var during:=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	clouds.set_solar_atlas(false)
	for i in 8: await RenderingServer.frame_post_draw
	var after:=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	return {"texture_mem_before":before,"texture_mem_enabled":during,"texture_mem_after":after,"delta_enabled":during-before,"delta_released":during-after,"estimated_bytes":clouds.solar_atlas.state().estimated_bytes}

# One-frame bakes report no per-viewport GPU time in frame_post_draw, so each
# pass is re-rendered continuously for a short window once the atlas is
# current. The range pass rewrites the back buffer with identical inputs.
func _bake_cost()->Dictionary:
	var atlas=clouds.solar_atlas
	if not atlas.state().current or atlas.state().pending: return {}
	var result:={}
	for pair in [["depth",atlas._depth],["range",atlas._ranges[atlas._back]]]:
		var viewport:SubViewport=pair[1]
		var rid:=viewport.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid,true)
		viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		for i in 6: await RenderingServer.frame_post_draw
		var samples:Array[float]=[]
		for i in 24:
			await RenderingServer.frame_post_draw
			var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			if ms>0.0: samples.append(ms)
		viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
		result[pair[0]]=_summary(samples)
	return result

func _transition(enabled:bool)->Dictionary:
	if not scene.set_cinematic_state(0,0.0) or not clouds.set_shape_mode(4) or not clouds.set_solar_atlas(enabled):
		fail("Transition setup failed")
		return {}
	if enabled and not await _wait_current():
		fail("Atlas not ready before transition")
		return {}
	var bake_cost:={}
	if enabled:
		bake_cost=await _bake_cost()
		if bake_cost.is_empty() or bake_cost.depth.count<12 or bake_cost.range.count<12:
			fail("Bake cost unavailable")
			return {}
	await physics(20)
	var rid:=root.get_viewport_rid()
	clouds.animation_enabled=true
	if not scene.set_cinematic_state(1,3.0):
		fail("Weather transition unavailable")
		return {}
	var frames:Array[Dictionary]=[]
	var completed_before:int=clouds.solar_atlas.state().completed
	for i in 240:
		await RenderingServer.frame_post_draw
		var st:Dictionary=clouds.solar_atlas.state()
		frames.append({"coverage":clouds.state().coverage,"gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(rid),"atlas_used":clouds._material.get_shader_parameter("cloud_solar_atlas_enabled"),"pending":st.pending})
		if clouds._material.get_shader_parameter("cloud_solar_atlas_enabled") and not st.current:
			fail("Stale atlas sampled during transition")
			return {}
	clouds.animation_enabled=false
	if enabled and not await _wait_current():
		fail("Atlas did not converge after transition")
		return {}
	var gpu:Array[float]=[]
	var used:=0
	for f in frames:
		if f.gpu_ms>0.0: gpu.append(f.gpu_ms)
		if f.atlas_used: used+=1
	# Root viewport time excludes the bake SubViewports; bake cost is reported
	# separately and must be added for a whole-frame comparison.
	return {"enabled":enabled,"frames":frames.size(),"atlas_frames":used,"gpu":_summary(gpu),"bake_cost":bake_cost,
		"bakes":clouds.solar_atlas.state().completed-completed_before if enabled else 0,"final_coverage":clouds.state().coverage}

func _motion(enabled:bool)->Dictionary:
	if not scene.set_cinematic_state(0,0.0) or not clouds.set_solar_atlas(enabled) or (enabled and not await _wait_current()):
		fail("Motion setup failed")
		return {}
	var rid:=root.get_viewport_rid()
	var gpu:Array[float]=[]
	var start:=player.position
	var collect:=func()->void:
		var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if ms>0.0: gpu.append(ms)
	RenderingServer.frame_post_draw.connect(collect)
	var ok:=true
	for target:Vector2 in [Vector2(-13,10),Vector2(-4,14),Vector2(-13,10)]:
		ok=ok and await walk(target)
	RenderingServer.frame_post_draw.disconnect(collect)
	if not ok:
		fail("Route failed")
		return {}
	var im:=await _shot("motion_%d_%s"%[routes.size(),"atlas" if enabled else "exact"])
	if im==null:
		fail("Motion capture failed")
		return {}
	return {"enabled":enabled,"start":str(start),"gpu":_summary(gpu),"atlas_used_at_end":clouds._material.get_shader_parameter("cloud_solar_atlas_enabled")}

func _summary(values:Array[float])->Dictionary:
	if values.is_empty(): return {"count":0}
	values.sort()
	return {"count":values.size(),"p50_ms":values[ceili(values.size()*0.5)-1],"p95_ms":values[ceili(values.size()*0.95)-1],"p99_ms":values[ceili(values.size()*0.99)-1],"max_ms":values[-1]}
