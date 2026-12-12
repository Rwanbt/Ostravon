extends SceneTree
const Scene=preload("res://labs/material_lab/material_realism_scene.gd")
const Passage=preload("res://labs/material_lab/realism_industrial_passage.gd")
const SIZE:=Vector2i(1280,720)
var viewport:SubViewport
var camera:Camera3D
var output: String
var rows:Array[Dictionary]=[]

func _initialize()->void:
	_run.call_deferred()

func fail(reason:String)->void:
	push_error(reason)
	quit(1)

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/industrial-weathering-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		fail("Expected real desktop review and fresh output")
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		fail("Fresh output required")
		return
	var lib:=Scene.load_library()
	if not lib.has_all(Scene.RgbReview.IDS):
		fail("Pinned source set missing")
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
	Passage.lighting(viewport)
	camera=Camera3D.new()
	camera.near=0.05
	camera.far=45.0
	viewport.add_child(camera)
	camera.current=true
	for i in 3:
		var weathered:=i==1
		var stage:=Passage.build(lib,weathered)
		if stage==null or stage.get_meta("anchors")!=8:
			fail("Construction failed")
			return
		viewport.add_child(stage)
		for frame in 36:
			await RenderingServer.frame_post_draw
		var label: String=["dry","weathered","dry_return"][i]
		for view in (range(4) if i<2 else [0]):
			Passage.set_view(camera,view)
			for frame in 24:
				await RenderingServer.frame_post_draw
			var im:=viewport.get_texture().get_image()
			var filename:=label+"_v%d.png"%view
			if im==null or im.get_size()!=SIZE or im.save_png(output.path_join(filename))!=OK:
				fail("Capture failed")
				return
			rows.append({"label":label,"view":view,"file":filename,"sha256":FileAccess.get_sha256(output.path_join(filename)),
				"panels":stage.get_meta("panels"),"ties":stage.get_meta("ties"),"anchors":stage.get_meta("anchors"),
				"mesh_instances":stage.find_children("*","MeshInstance3D",true,false).size(),
				"render_primitives":viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)})
			print("INDUSTRIAL CAPTURE ",filename)
		viewport.remove_child(stage)
		stage.free()
	var stable:bool=rows[0]["sha256"]==rows[-1]["sha256"]
	var changed:=0
	for i in 4:
		if rows[i]["sha256"]!=rows[i+4]["sha256"]:
			changed+=1
	var f:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"completed":true,"control_identical":stable,"changed_views":changed,"adapter":RenderingServer.get_video_adapter_name(),
		"renderer":RenderingServer.get_current_rendering_method(),"resolution":[SIZE.x,SIZE.y],"cases":rows,
		"qualification":"Static service passage, identical geometry and light; world-anchored moisture toggle only. No gameplay or performance benchmark."},"\t"))
	f.close()
	display.texture=null
	display.free()
	viewport.free()
	lib.clear()
	for i in 8:
		await process_frame
		await RenderingServer.frame_post_draw
	quit(0 if stable and changed>0 else 1)
