extends SceneTree
## Real rendered, fixed-frame comparison. No gameplay or collision claim.
## Run each mode in a fresh process for less cross-case cache bias.
const Scene = preload("res://labs/material_lab/material_realism_scene.gd")
const Passage = preload("res://labs/material_lab/realism_industrial_passage.gd")
const Art = preload("res://labs/material_lab/industrial_art_direction.gd")
const ArtLight = preload("res://labs/material_lab/industrial_art_lighting.gd")
const Cinematic = preload("res://systems/lighting/cinematic_lighting.gd")
const Bounce = preload("res://labs/material_lab/industrial_bounce_lighting.gd")
const SIZE := Vector2i(1280,720)
const POSITIONS := [
	Vector3(-1.9,1.65,5.6),Vector3(-1.2,1.65,3.0),
	Vector3(-0.9,1.80,0.65),Vector3(0.5,1.80,0.48),
	Vector3(2.1,1.80,0.65),Vector3(2.1,1.65,3.8)]
const TARGETS := [
	Vector3(0,1.55,-0.65),Vector3(-2.7,1.35,-0.8),
	Vector3(-2.6,1.55,-1.05),Vector3(0.0,1.5,-1.1),
	Vector3(3.53,1.3,-0.98),Vector3(0.0,1.4,-0.8)]
var viewport: SubViewport
var camera: Camera3D
var output := ""
var sample_count := 240
var gpu_supported := false
var cases: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _fail(reason: String) -> void:
	push_error("INDUSTRIAL WALK: "+reason)
	quit(1)


static func route(phase: float) -> Dictionary:
	var t := clampf(phase,0.0,1.0)*float(POSITIONS.size()-1)
	var i := mini(floori(t),POSITIONS.size()-2)
	var f := t-float(i)
	# C1 ease-in/out at each authored waypoint; no spline overshoot into piers.
	f = f*f*(3.0-2.0*f)
	return {"position":POSITIONS[i].lerp(POSITIONS[i+1],f),
		"target":TARGETS[i].lerp(TARGETS[i+1],f),"fov":60.0}


func _pose(phase: float) -> void:
	var view := route(phase)
	camera.position = view.position
	camera.look_at(view.target)
	camera.fov = view.fov


static func stats(values: Array[float]) -> Dictionary:
	if values.is_empty():
		return {}
	var sorted := values.duplicate()
	sorted.sort()
	var sum := 0.0
	for value: float in sorted:
		sum += value
	return {"count":sorted.size(),"mean":sum/sorted.size(),
		"p50":sorted[ceili(sorted.size()*0.50)-1],
		"p95":sorted[ceili(sorted.size()*0.95)-1],
		"p99":sorted[ceili(sorted.size()*0.99)-1],"max":sorted[-1]}


func _wait_frames(count: int) -> void:
	for i: int in count:
		await RenderingServer.frame_post_draw


static func _image_delta(a: Image,b: Image) -> Dictionary:
	if a==null or b==null or a.get_size()!=b.get_size():
		return {}
	# Full resolution encoded RGB pixel delta, excluding alpha. No readback
	# or CPU image processing during benchmark timing.
	var ia := a.duplicate() as Image
	var ib := b.duplicate() as Image
	ia.convert(Image.FORMAT_RGB8)
	ib.convert(Image.FORMAT_RGB8)
	var aa := ia.get_data()
	var bb := ib.get_data()
	var sum := 0.0
	var peak := 0
	var changed := 0
	for i: int in aa.size():
		var delta := absi(int(aa[i])-int(bb[i]))
		sum += delta
		peak = maxi(peak,delta)
		changed += int(delta>2)
	return {"identical":aa==bb,"mean_abs_rgb_8bit":sum/aa.size(),
		"max_abs_rgb_8bit":peak,"channel_fraction_delta_gt_2":float(changed)/aa.size()}


func _capture(label: String,index: int,phase: float,gi: bool) -> Dictionary:
	_pose(phase)
	await _wait_frames(120 if gi else 24)
	var image := viewport.get_texture().get_image()
	var filename := "%s_v%d.png"%[label,index]
	var path := output.path_join(filename)
	if image==null or image.get_size()!=SIZE or image.save_png(path)!=OK:
		return {}
	await _wait_frames(24)
	var next := viewport.get_texture().get_image()
	var delta := _image_delta(image,next)
	if delta.is_empty():
		return {}
	return {"view":index,"phase":phase,"file":filename,"sha256":FileAccess.get_sha256(path),
		"camera_position":str(camera.position),"camera_rotation":str(camera.rotation),
		"settle_frames":120 if gi else 24,"repeat_after_frames":24,"static_delta":delta}


func _run_case(lib: Dictionary,label: String,sun: DirectionalLight3D) -> Dictionary:
	var gi := label=="gi"
	var combined := label!="clean"
	var art := label in ["art","cinematic"]
	var cinema:=Cinematic.new()
	var cinematic:=label=="cinematic"
	var stage := Passage.build(lib,combined,combined)
	if stage==null:
		return {}
	viewport.add_child(stage)
	if not Bounce.apply(sun,gi):
		stage.free()
		return {}
	if art:
		var meshes:Array[MeshInstance3D]=[]
		for node in stage.find_children("*","MeshInstance3D",true,false):
			meshes.append(node as MeshInstance3D)
		var art_data:=Art.prepare(stage,lib,meshes)
		if art_data.is_empty() or not ArtLight.apply(sun,stage,true):
			stage.free()
			return {}
		for i in meshes.size():
			meshes[i].material_override=art_data["materials"][i]
		art_data["layer"].show()
	if cinematic:
		var world:WorldEnvironment
		for child in viewport.get_children():
			if child is WorldEnvironment: world=child
		if not cinema.start(world,sun,1,true):
			ArtLight.apply(sun,stage,false)
			stage.free()
			return {}
		cinema.zones=[{"bounds":AABB(Vector3(-4.4,0.0,-1.45),Vector3(8.8,4.0,3.35)),
			"margin":1.5,"priority":1,"exposure_ev":0.45,"fog_multiplier":1.0}]
	_pose(0.0)
	await _wait_frames(240 if gi or cinematic else 90)
	# Warm up the same route at reduced sampling density before timing.
	for i: int in 60:
		_pose(float(i)/59.0)
		if cinematic: cinema.tick(1.0/60.0,camera.position)
		await RenderingServer.frame_post_draw
	_pose(0.0)
	await _wait_frames(120 if gi else 30)
	var wall: Array[float] = []
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	var visible: Array[float] = []
	var shadow: Array[float] = []
	var start := Time.get_ticks_usec()
	var previous := start
	var rid := viewport.get_viewport_rid()
	for i: int in sample_count:
		_pose(float(i)/float(sample_count-1))
		if cinematic: cinema.tick(1.0/60.0,camera.position)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		wall.append(float(now-previous)/1000.0)
		previous = now
		visible.append(float(viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)))
		shadow.append(float(viewport.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)))
		if gpu_supported:
			var g := float(RenderingServer.call("viewport_get_measured_render_time_gpu",rid))
			var c := float(RenderingServer.call("viewport_get_measured_render_time_cpu",rid))
			if is_finite(g) and g>0.0:
				gpu.append(g)
			if is_finite(c) and c>0.0:
				cpu.append(c)
	var seconds := float(previous-start)/1000000.0
	var captures: Array[Dictionary] = []
	for i: int in 3:
		if cinematic:
			_pose([0.0,0.4,0.8][i])
			cinema.tick(10.0,camera.position)
		var capture := await _capture(label,i,[0.0,0.4,0.8][i],gi or cinematic)
		if capture.is_empty():
			cinema.stop()
			if art: ArtLight.apply(sun,stage,false)
			stage.free()
			return {}
		captures.append(capture)
	var frame_stats := stats(wall)
	var row := {"mode":label,"weathered":combined,"worn":combined,"sdfgi_ssr_profile":gi,"art_profile":art,"cinematic_profile":cinematic,
		"frames":wall.size(),"wall_seconds":seconds,"fps":wall.size()/maxf(seconds,0.000001),
		"wall_frame_ms":frame_stats,"viewport_gpu_ms":stats(gpu),"viewport_cpu_ms":stats(cpu),
		"visible_primitives":stats(visible),"shadow_primitives":stats(shadow),
		"wall_frame_ms_samples":wall,"captures":captures,
		"panels":stage.get_meta("panels",0),"ties":stage.get_meta("ties",0),
		"worn_panels":stage.get_meta("worn_panels",0),
		"mesh_instances":stage.find_children("*","MeshInstance3D",true,false).size()}
	cinema.stop()
	if art: ArtLight.apply(sun,stage,false)
	stage.free()
	await _wait_frames(12)
	print("INDUSTRIAL WALK ",label," frames=",wall.size()," p50/p95/p99 ms=",frame_stats.p50,"/",frame_stats.p95,"/",frame_stats.p99)
	return row


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or RegEx.create_from_string("^res://[.]godot/industrial-walk-[a-zA-Z0-9_-]+$").search(args[0])==null \
			or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		_fail("Expected real desktop Forward+ and fresh output")
		return
	var adapter := RenderingServer.get_video_adapter_name()
	for marker: String in ["llvmpipe","lavapipe","swiftshader","software"]:
		if adapter.to_lower().contains(marker):
			_fail("Software renderer rejected")
			return
	var modes: Array[String] = ["clean","combined","gi"]
	for arg: String in args.slice(1):
		if arg.begins_with("--frames=") and arg.get_slice("=",1).is_valid_int():
			sample_count=int(arg.get_slice("=",1))
		elif arg.begins_with("--mode=") and arg.get_slice("=",1) in ["all","clean","combined","gi","art","art_compare","cinematic","cinematic_compare"]:
			var mode := arg.get_slice("=",1)
			modes.assign(["clean","combined","gi"] if mode=="all" else (["combined","art"] if mode=="art_compare" else (["art","cinematic"] if mode=="cinematic_compare" else [mode])))
		else:
			_fail("Unknown option "+arg)
			return
	if sample_count<120 or sample_count>1200:
		_fail("Frames must be 120–1200")
		return
	var lib := Scene.load_library()
	if not lib.has_all(Scene.RgbReview.IDS):
		_fail("Pinned runtime library missing")
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		_fail("Fresh output required")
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
	var display:=TextureRect.new()
	display.texture=viewport.get_texture()
	display.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	root.add_child(display)
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sun:=Passage.lighting(viewport)
	camera=Camera3D.new()
	camera.near=0.05
	camera.far=45.0
	viewport.add_child(camera)
	camera.current=true
	gpu_supported=RenderingServer.has_method("viewport_set_measure_render_time") \
		and RenderingServer.has_method("viewport_get_measured_render_time_gpu") \
		and RenderingServer.has_method("viewport_get_measured_render_time_cpu")
	if gpu_supported:
		RenderingServer.call("viewport_set_measure_render_time",viewport.get_viewport_rid(),true)
	for mode: String in modes:
		var row := await _run_case(lib,mode,sun)
		if row.is_empty() or row.frames!=sample_count or viewport.size!=SIZE:
			_fail("Case failed "+mode)
			return
		cases.append(row)
	var file := FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if file==null:
		_fail("Report write failed")
		return
	file.store_string(JSON.stringify({"completed":true,"adapter":adapter,
		"renderer":RenderingServer.get_current_rendering_method(),"resolution":[SIZE.x,SIZE.y],
		"sample_count":sample_count,"vsync":str(DisplayServer.window_get_vsync_mode()),
		"gpu_measurement_api":gpu_supported,"route_positions":POSITIONS.map(func(v:Vector3):return str(v)),
		"route_targets":TARGETS.map(func(v:Vector3):return str(v)),"cases":cases,
		"qualification":"Static service passage with moving camera, fixed frames not fixed travel time. Wall frame intervals include engine/presentation; viewport GPU/CPU render times optional and may lag. GI profile includes SDFGI, SSR and ambient/SSAO changes. Art profile includes surface changes, decorative geometry and authored local lights, not physical GI. Cinematic case uses original overcast profile, sky, fog and spatial exposure updated at fixed simulated 60 Hz. Paired static images test settling only, not moving-camera flicker. Captures excluded from timing. No collision/gameplay/production claim."},"\t"))
	file.close()
	display.texture=null
	display.free()
	viewport.free()
	lib.clear()
	await _wait_frames(8)
	quit(0)
