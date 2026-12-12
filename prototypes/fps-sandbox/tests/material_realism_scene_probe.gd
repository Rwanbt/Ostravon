extends SceneTree
const Scene = preload("res://labs/material_lab/material_realism_scene.gd")
const SIZE := Vector2i(1280,720)
var viewport: SubViewport
var camera: Camera3D
var output := ""
var rows: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)

func _capture(mode: int,view: int,scene: Node3D) -> bool:
	Scene.set_view(camera,view)
	for i in 18:
		await RenderingServer.frame_post_draw
	var im := viewport.get_texture().get_image()
	var filename := "mode%d_view%d.png"%[mode,view]
	var path := output.path_join(filename)
	if im==null or im.get_size()!=SIZE or im.save_png(path)!=OK:
		return false
	rows.append({"mode":mode,"view":view,"file":filename,"sha256":FileAccess.get_sha256(path),
		"camera_position":str(camera.position),"camera_rotation":str(camera.rotation),
		"mesh_instances":scene.find_children("*","MeshInstance3D",true,false).size(),
		"brick_count":scene.get_node("RealMasonry").get_meta("brick_count") if scene.has_node("RealMasonry") else 0,
		"render_objects":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_OBJECTS_IN_FRAME),
		"render_primitives":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)})
	print("REALISM CAPTURE ",filename)
	return true

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/realism-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		_fail("Expected fresh local Forward+ review")
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		_fail("Output exists")
		return
	var lib := Scene.load_library()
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
	Scene.lighting(viewport)
	camera=Camera3D.new()
	camera.near=0.05
	camera.far=40
	viewport.add_child(camera)
	camera.current=true
	for mode in [0,1,2,0]:
		var scene:=Scene.build(lib,mode)
		if scene==null:
			_fail("Scene construction failed, mode "+str(mode))
			return
		viewport.add_child(scene)
		for frame in 36:
			await RenderingServer.frame_post_draw
		var views: Array = [0,1,2,3,4] if rows.size()<15 else [0]
		for view in views:
			var capture_mode: int=mode if rows.size()<15 else 3
			if not await _capture(capture_mode,view,scene):
				_fail("Capture failed")
				return
		viewport.remove_child(scene)
		scene.free()
	var stable: bool=rows[0]["sha256"]==rows[-1]["sha256"]
	var f:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"completed":true,"control_identical":stable,"adapter":RenderingServer.get_video_adapter_name(),
		"renderer":RenderingServer.get_current_rendering_method(),"resolution":[SIZE.x,SIZE.y],"cases":rows,
		"qualification":"Static architectural scene, selected compressed native maps; same camera/light; mode 0 flat PBR, 1 real geometry, 2 geometry and contextual shader, 3 baseline return. No performance or production approval."},"\t"))
	f.close()
	quit(0 if stable else 1)
