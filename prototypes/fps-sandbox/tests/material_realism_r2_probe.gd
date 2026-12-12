extends SceneTree
const Scene = preload("res://labs/material_lab/material_realism_scene.gd")
const Daylight = preload("res://labs/material_lab/realism_daylight.gd")
const SIZE := Vector2i(1280,720)
const VIEWS := [
	[Vector3(3.65,2.0,6.7),Vector3(0.6,1.1,0.35),49.0],
	[Vector3(-2.2,1.44,1.36),Vector3(-0.95,1.27,0.0),48.0],
	[Vector3(3.9,1.37,1.65),Vector3(3.0,1.04,0.03),49.0],
	[Vector3(-0.95,1.36,0.43),Vector3(-2.2,1.30,0.0),60.0],
]
var viewport: SubViewport
var camera: Camera3D
var output := ""
var rows: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)

func _capture(label: String,mode: int,light: int,view: int,scene: Node3D) -> bool:
	var pose: Array=VIEWS[view]
	camera.position=pose[0]
	camera.look_at(pose[1])
	camera.fov=pose[2]
	for i in 48:
		await RenderingServer.frame_post_draw
	var im:=viewport.get_texture().get_image()
	var filename:=label+"_v%d.png"%view
	var path:=output.path_join(filename)
	if im==null or im.get_size()!=SIZE or im.save_png(path)!=OK:
		return false
	var wall:=scene.get_node("RealMasonry")
	var counts: PackedInt32Array=wall.get_meta("aged_triangle_counts",PackedInt32Array())
	var chips:=0
	var triangles:=0
	for count in counts:
		chips+=int(count>28)
		triangles+=count
	rows.append({"label":label,"mode":mode,"light":light,"view":view,"file":filename,"sha256":FileAccess.get_sha256(path),
		"camera_position":str(camera.position),"camera_rotation":str(camera.rotation),
		"brick_count":wall.get_meta("brick_count"),"chipped_bricks":chips,"aged_brick_triangles":triangles,
		"render_primitives":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)})
	print("REALISM R2 CAPTURE ",filename)
	return true

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/realism-r2-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		_fail("Expected fresh Forward+ local output")
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		_fail("Output exists")
		return
	var lib:=Scene.load_library()
	if lib.is_empty():
		_fail("Pinned runtime library unavailable")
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
	var sun:=Scene.lighting(viewport)
	camera=Camera3D.new()
	camera.near=0.05
	camera.far=40
	viewport.add_child(camera)
	camera.current=true
	for mode in [2,3]:
		var scene:=Scene.build(lib,mode)
		if scene==null:
			_fail("Scene construction failed, mode "+str(mode))
			return
		viewport.add_child(scene)
		for frame in 36:
			await RenderingServer.frame_post_draw
		var label: String="r1" if mode==2 else "r2"
		for view in VIEWS.size():
			if not await _capture(label,mode,0,view,scene):
				_fail("Material comparison failed")
				return
		if mode==3:
			for profile in [1,2,0]:
				if not Daylight.apply(sun,profile):
					_fail("Lighting profile failed")
					return
				var light_label: String=["r2_return","daylight","grazing"][profile]
				for view in ([0,1,2] if profile>0 else [0]):
					if not await _capture(light_label,mode,profile,view,scene):
						_fail("Lighting comparison failed")
						return
		viewport.remove_child(scene)
		scene.free()
	var stable: bool=rows[4]["sha256"]==rows[-1]["sha256"]
	var f:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"completed":true,"lighting_return_identical":stable,"adapter":RenderingServer.get_video_adapter_name(),
		"renderer":RenderingServer.get_current_rendering_method(),"resolution":[SIZE.x,SIZE.y],"cases":rows,
		"qualification":"Static material revision comparison at same reference light; additional independent daylight/grazing profiles with physical sky, SSIL and local reflection probe. No performance or physical calibration claim."},"\t"))
	f.close()
	# Drop render targets and world references before engine shutdown.
	display.texture=null
	root.remove_child(display)
	display.free()
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.remove_child(viewport)
	viewport.free()
	lib.clear()
	for i in 12:
		await process_frame
		await RenderingServer.frame_post_draw
	quit(0 if stable else 1)
