extends "res://tests/material_original_light_probe.gd"
## Real GPU timing of the exact review candidates, separate from capture readback.
## Review ImageTextures are uncompressed; this is not production import or MMO qualification.
const PERF_SIZE := Vector2i(1920,1080)
const WARMUP := 60
const SAMPLES := 180
const COUNTERS := [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]
const PERF_KEYS := ["frame_ms","gpu_ms","cpu_ms","visible_draws","shadow_draws","engine_vram_mib","engine_ram_mib"]

func _pose(index: int) -> void:
	var t := TAU*float(index)/SAMPLES
	var d := 0.8+5.6*(1.0-cos(t))
	if id == &"cobble_stone":
		var p := Vector3(3.0*sin(t),1.65,clampf(d,-8.0,8.0))
		stage._camera.global_position=p
		stage._camera.look_at(Vector3(p.x,0,maxf(-9.0,p.z-3.0)))
	else:
		var p := Vector3(4.0*sin(t),1.65,d)
		stage._camera.global_position=p
		stage._camera.look_at(Vector3(p.x+0.75,1.65,0))

func _pipeline() -> Array[int]:
	var result: Array[int]=[]
	for key in COUNTERS:
		result.append(RenderingServer.get_rendering_info(key))
	return result

func _summary(frames: Array[Dictionary]) -> Dictionary:
	var result: Dictionary={}
	for key: String in PERF_KEYS:
		var values: Array[float]=[]
		for f: Dictionary in frames:
			var v:=float(f[key])
			if is_finite(v) and v>=0 and (key not in ["cpu_ms","gpu_ms"] or v>0):
				values.append(v)
		values.sort()
		result[key]={"valid":values.size()}
		if not values.is_empty():
			for q in [0.5,0.95,0.99]:
				result[key]["p%d" % roundi(q*100.0)]=values[ceili(q*values.size())-1]
			result[key]["max"]=values.back()
	return result

func _measure(label: String, mat: Material) -> Dictionary:
	var before:=_pipeline()
	var start:=Time.get_ticks_usec()
	stage.set_material(mat)
	_pose(0)
	await RenderingServer.frame_post_draw
	var initial_ms:=(Time.get_ticks_usec()-start)/1000.0
	for i in WARMUP:
		_pose(i)
		await RenderingServer.frame_post_draw
	var rid:=viewport.get_viewport_rid()
	var frames: Array[Dictionary]=[]
	var previous:=Time.get_ticks_usec()
	for i in SAMPLES:
		_pose(i)
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		frames.append({"frame_ms":(now-previous)/1000.0,
			"gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(rid),
			"cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(rid),
			"visible_draws":RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			"shadow_draws":RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			"engine_vram_mib":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576.0,
			"engine_ram_mib":Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0})
		previous=now
	var after:=_pipeline()
	var delta: Array[int]=[]
	for i in before.size():
		delta.append(after[i]-before[i])
	return {"case":label,"first_frame_ms":initial_ms,"pipeline_delta":delta,"summary":_summary(frames),"frames":frames}

func _run() -> void:
	if not _parse() or fixture or micro or roughness_mips or not appearance.is_empty() or DisplayServer.get_name()=="headless" \
		or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_video_adapter_type()==RenderingDevice.DEVICE_TYPE_CPU:
		quit(1)
		return
	for arg: String in OS.get_cmdline_args():
		if arg.begins_with("--fixed-fps") or arg=="--disable-render-loop":
			quit(1)
			return
	var start:=Time.get_ticks_usec()
	var candidate:=_select(source_root.path_join(str(id)),"generated_" if id==&"plaster_aged" else "reliefmicro_",SOURCE_SHA[str(id)])
	if candidate==null:
		quit(1)
		return
	var load_ms:=(Time.get_ticks_usec()-start)/1000.0
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))!=OK:
		quit(1)
		return
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size=Vector2i(640,360)
	root.disable_3d=true
	viewport=SubViewport.new()
	viewport.size=PERF_SIZE
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	stage=MaterialLabStage.new()
	stage.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	viewport.add_child(stage)
	stage._camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	stage.set_ground_visible(false)
	stage.set_shape(6 if id==&"cobble_stone" else 4)
	stage.set_quality(2)
	stage.set_light(0)
	viewport.scaling_3d_scale=1.0
	viewport.msaa_3d=Viewport.MSAA_DISABLED
	viewport.use_taa=false
	viewport.screen_space_aa=Viewport.SCREEN_SPACE_AA_DISABLED
	stage._camera.fov=65.0
	var preview:=TextureRect.new()
	preview.texture=viewport.get_texture()
	preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(),true)
	var native:=MaterialVisuals.variant(candidate.material,20.0,1.0) as ORMMaterial3D
	if native==null:
		quit(1)
		return
	if native.uv1_triplanar:
		native.uv1_scale=candidate.material.uv1_scale
	native.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var materials: Dictionary={"native":native}
	if id!=&"plaster_aged":
		materials["macro"]=candidate.variation(native,1,0.0,0.14,0.10)
		materials["pom_macro"]=candidate.parallax(native,1.0,1.0,24,0.0,0.14,0.10)
		materials["pom_wet"]=candidate.parallax(native,1.0,1.0,24,0.75,0.14,0.10)
	for mat: Material in materials.values():
		if mat==null:
			quit(1)
			return
	report={"complete":false,"fixture":false,"qualification":"Real GPU review candidate, uncompressed ImageTexture, single 20m surface; not production imports or MMO benchmark", "material":id,"size":size,"source_sha256":candidate.source_sha,"revision":candidate.revision,"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"display":DisplayServer.get_name(),"resolution":[PERF_SIZE.x,PERF_SIZE.y],"warmup":WARMUP,"samples":SAMPLES,"candidate_load_ms":load_ms,"engine":Engine.get_version_info(),"vsync":DisplayServer.window_get_vsync_mode(),"max_fps":Engine.max_fps,"runs":[]}
	for i in WARMUP:
		await RenderingServer.frame_post_draw
	for label: String in materials:
		var run:=await _measure(label,materials[label])
		report["runs"].append(run)
		if not _write():
			quit(1)
			return
		print("MEASURE ",label," ",run["summary"]["gpu_ms"])
	report["complete"]=true
	quit(0 if _write() else 1)
