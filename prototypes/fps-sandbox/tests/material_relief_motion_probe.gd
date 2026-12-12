extends SceneTree
## Matched trajectory, same revision and progressive shader for every case.
## Capture and timing passes are separate. No saved player setting changes.
const FIELD := preload("res://labs/material_lab/relief_budget_field.gd")
const SIZE := Vector2i(1920,1080)
const CAPS := [72,300000,1000000]
const METRICS := ["frame_ms","gpu_ms","cpu_ms","policy_ms","triangles","visible_draws","shadow_draws","engine_mib"]
var viewport: SubViewport
var stage: MaterialLabStage
var field: Node3D
var output := ""
var samples := 300
var warmup := 120
var repetitions := 3
var short := false
var report: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

static func pose(index: int, count: int) -> Vector3:
	# Smooth closed path, passing a four-tile junction at close range.
	var t := TAU*float(index)/count
	return Vector3(1.9*sin(t),0.60+0.65*(1.0-cos(t)),0.34*sin(2*t))

func _parse() -> bool:
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--short":
			short=true
			samples=60
			warmup=30
			repetitions=1
		elif arg.begins_with("--output="):
			output=arg.trim_prefix("--output=")
		else:
			return false
	return output.begins_with("res://.godot/") and not output.contains("..") and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(output))

func _write() -> bool:
	var path:=output.path_join("results.json")
	var file:=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file==null:
		return false
	file.store_string(JSON.stringify(report,"\t")+"\n")
	var error:=file.get_error()
	file.close()
	return error==OK and DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))==OK

func _position(index: int) -> float:
	var p:=pose(index,samples)
	var cam:=field.to_global(p)
	stage._camera.global_position=cam
	stage._camera.look_at(field.to_global(Vector3(p.x+0.15,0,p.z-1.6)))
	var start:=Time.get_ticks_usec()
	field.update_camera(cam,1.0/60.0)
	return (Time.get_ticks_usec()-start)/1000.0

func _summary(frames: Array[Dictionary]) -> Dictionary:
	var result: Dictionary={}
	for key: String in METRICS:
		var values: Array[float]=[]
		for frame: Dictionary in frames:
			var v: Variant=frame.get(key)
			if v!=null and is_finite(float(v)) and float(v)>=0.0 and (key not in ["gpu_ms","cpu_ms"] or float(v)>0.0):
				values.append(float(v))
		values.sort()
		result[key]={"valid":values.size(),"p50":values[ceili(values.size()*0.5)-1] if not values.is_empty() else null,
			"p95":values[ceili(values.size()*0.95)-1] if not values.is_empty() else null,
			"p99":values[ceili(values.size()*0.99)-1] if not values.is_empty() else null,
			"max":values.back() if not values.is_empty() else null}
	return result

func _measure(cap: int, rep: int, id: StringName) -> Dictionary:
	field.set_budget(cap)
	field.far_radius=0.0
	for i in warmup:
		_position(0)
		await RenderingServer.frame_post_draw
	var frames: Array[Dictionary]=[]
	var rid:=viewport.get_viewport_rid()
	var previous:=Time.get_ticks_usec()
	for i in samples:
		var policy_ms:=_position(i)
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		var frame: Dictionary={"index":i,"frame_ms":(now-previous)/1000.0,
			"gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(rid),
			"cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(rid),
			"policy_ms":policy_ms,"triangles":field.submitted_triangles,"active_tiles":field.active_count,
			"far_radius":field.far_radius,"visible_draws":RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			"shadow_draws":RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			"engine_mib":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576.0}
		for key: String in METRICS:
			if not is_finite(float(frame[key])) or float(frame[key])<0:
				frame[key]=null
		if field.submitted_triangles>cap:
			return {}
		frames.append(frame)
		previous=now
	return {"id":id,"cap":cap,"repetition":rep,"frames":frames,"summary":_summary(frames)}

func _captures(id: StringName,cap: int) -> bool:
	field.set_budget(cap)
	field.far_radius=0.0
	for i in warmup:
		_position(0)
		await RenderingServer.frame_post_draw
	# Replay every pose with the same deterministic policy step. Readback only
	# at twelve fixed indices; never mix readback with benchmark timing.
	for i in samples:
		_position(i)
		if i % (samples/12) != 0:
			continue
		for j in 3:
			await RenderingServer.frame_post_draw
		var image:=viewport.get_texture().get_image()
		var label:="%s_%d_%03d" % [id,cap,i]
		var path:=output.path_join(label+".png")
		if image==null or image.get_size()!=SIZE or image.save_png(path)!=OK:
			return false
		report["captures"].append({"id":id,"cap":cap,"index":i,"position":str(pose(i,samples)),
			"triangles":field.submitted_triangles,"active_tiles":field.active_count,"far_radius":field.far_radius,
			"file":label+".png","sha256":FileAccess.get_sha256(path)})
	return true

func _run() -> void:
	var adapter:=RenderingServer.get_video_adapter_name()
	if not _parse() or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" \
			or RenderingServer.get_video_adapter_type()==RenderingDevice.DEVICE_TYPE_CPU or not adapter.to_lower().contains("rtx"):
		push_error("Requires actual RTX Forward+ rendering and new --output=res://.godot/... path.")
		quit(1)
		return
	for arg: String in OS.get_cmdline_args():
		if arg.begins_with("--fixed-fps") or arg=="--disable-render-loop":
			quit(1)
			return
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))!=OK:
		quit(1)
		return
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size=Vector2i(640,360)
	root.disable_3d=true
	viewport=SubViewport.new()
	viewport.size=SIZE
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	stage=MaterialLabStage.new()
	stage.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	viewport.add_child(stage)
	stage._camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	stage.set_sample_visible(false)
	stage.set_ground_visible(false)
	stage.set_quality(2)
	viewport.scaling_3d_scale=1.0
	viewport.use_taa=false
	viewport.msaa_3d=Viewport.MSAA_DISABLED
	viewport.screen_space_aa=Viewport.SCREEN_SPACE_AA_DISABLED
	stage._camera.fov=65.0
	var preview:=TextureRect.new()
	preview.texture=viewport.get_texture()
	preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(),true)
	field=FIELD.new()
	field.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	stage.add_child(field)
	await RenderingServer.frame_post_draw
	if viewport.size!=SIZE or viewport.get_texture().get_size()!=Vector2(SIZE) or viewport.scaling_3d_scale!=1.0:
		quit(1)
		return
	report={"schema":1,"complete":false,"adapter":adapter,"adapter_api":RenderingServer.get_video_adapter_api_version(),
		"engine":Engine.get_version_info(),"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),
		"resolution":[SIZE.x,SIZE.y],"render_scale":viewport.scaling_3d_scale,"vsync":DisplayServer.window_get_vsync_mode(),"max_fps":Engine.max_fps,
		"msaa":viewport.msaa_3d,"taa":viewport.use_taa,"screen_aa":viewport.screen_space_aa,"warmup":warmup,"samples":samples,"repetitions":repetitions,
		"short":short,"camera_physics_interpolation":false,"path":"index-based fixed poses; policy delta 1/60 s; not wall-clock motion","runs":[],"captures":[],"revisions":{}}
	for id: StringName in [&"cobble_stone",&"brick_red"]:
		var folder:=GeneratedPlasterPreview.SOURCE_ROOT.path_join(str(id))
		var revision:=""
		for name: String in GeneratedPlasterPreview.available(folder):
			if name.begins_with("relief_"):
				revision=name
				break
		var review:=GeneratedPlasterPreview.new()
		if revision.is_empty() or review.load_candidate(revision,folder,id)!=OK or not field.configure(review,6,0,300000):
			quit(1)
			return
		report["revisions"][id]=revision
		field.rotation_degrees.x=0.0 if id==&"cobble_stone" else 90.0
		for rep in repetitions:
			var order:=CAPS.duplicate()
			if rep%2==1:
				order.reverse()
			for cap: int in order:
				var result:=await _measure(cap,rep+1,id)
				if result.is_empty():
					quit(1)
					return
				report["runs"].append(result)
				if not _write():
					quit(1)
					return
				print("MEASURE ",id," ",cap," rep=",rep+1," GPU ",result["summary"]["gpu_ms"])
		for cap: int in CAPS:
			if not await _captures(id,cap) or not _write():
				quit(1)
				return
		print("CAPTURES ",id)
	report["complete"]=true
	quit(0 if _write() else 1)
