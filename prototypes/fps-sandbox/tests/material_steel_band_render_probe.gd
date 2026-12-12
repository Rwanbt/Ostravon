extends SceneTree
## Review-only single metric ramp fixture, fixed camera/light, component isolation.
const Metric = preload("res://labs/arena_lab/arena_metric_box_visual.gd")
const SIZE := Vector2i(960,540)
const MAP_ROOT := "res://assets/materials/runtime_candidates/steel_plate/"
const HASHES := {"albedo.png":"31976a468f77323644549a4f89c892002d247c73af1d1e01fc6a2c8d27378e2b","normal.png":"29f5b0d02094f10f46df51d1a14fc3ccbbb70e3f4c99c551088b541074607d71","orm.png":"247237339bc879f2035d473eac27190a1f304a14ec791fb1fe73083b88123dc3"}
const REVIEW_ROOT := "res://.godot/steel-band-corrected-input/"
const REVIEW_HASHES := {"albedo.png":"9f8e6d14af8f1aff3421d3c9dddd1b85fd59b4e1787136c5c280650c27ff180f","orm.png":"d40cb1c525f6189331a419573b74f65643771fcd0719bf59c574416f60bce64d"}
var viewport: SubViewport
var ramp: MeshInstance3D
var output := ""
var rows: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func fail(reason: String) -> void:
	push_error(reason)
	quit(1)

func raw_map(name: String, corrected: bool = false) -> Image:
	var path := (REVIEW_ROOT if corrected else MAP_ROOT)+name
	if FileAccess.get_sha256(path)!=(REVIEW_HASHES[name] if corrected else HASHES[name]):
		return null
	var im := Image.new()
	if im.load_png_from_buffer(FileAccess.get_file_as_bytes(path))!=OK or im.get_size()!=Vector2i(1024,1024) or im.get_format()!=Image.FORMAT_RGB8:
		return null
	return im

func texture(im: Image, normal: bool = false) -> ImageTexture:
	if im.generate_mipmaps(normal)!=OK:
		return null
	return ImageTexture.create_from_image(im)

func capture(name: String, material: ORMMaterial3D) -> String:
	ramp.material_override=material
	for i in 12:
		await RenderingServer.frame_post_draw
	var im := viewport.get_texture().get_image()
	var filename := name+".png"
	if im==null or im.get_size()!=SIZE or im.save_png(output.path_join(filename))!=OK:
		return ""
	var sha := FileAccess.get_sha256(output.path_join(filename))
	rows.append({"case":name,"file":filename,"sha256":sha})
	print("STEEL CAPTURE ",name)
	return sha

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/steel-band-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		fail("Expected real Forward+ and fresh review directory")
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		fail("Output exists")
		return
	var compressed := load(MAP_ROOT+"material.tres") as ORMMaterial3D
	var albedo := raw_map("albedo.png")
	var normal := raw_map("normal.png")
	var orm := raw_map("orm.png")
	if compressed==null or albedo==null or normal==null or orm==null:
		fail("Pinned steel maps unavailable")
		return
	var native := compressed.duplicate(false) as ORMMaterial3D
	native.albedo_texture=texture(albedo)
	native.normal_texture=texture(normal,true)
	native.orm_texture=texture(orm)
	var corrected_albedo := raw_map("albedo.png",true)
	var corrected_orm := raw_map("orm.png",true)
	if corrected_albedo==null or corrected_orm==null:
		fail("Pinned corrected maps unavailable")
		return
	var corrected := native.duplicate(false) as ORMMaterial3D
	corrected.albedo_texture=texture(corrected_albedo)
	corrected.orm_texture=texture(corrected_orm)
	var corrected_rough := native.duplicate(false) as ORMMaterial3D
	corrected_rough.orm_texture=corrected.orm_texture
	var no_normal := native.duplicate(false) as ORMMaterial3D
	no_normal.normal_enabled=false
	var no_aniso := native.duplicate(false) as ORMMaterial3D
	no_aniso.anisotropy_enabled=false
	var flat_rough := native.duplicate(false) as ORMMaterial3D
	var raw := orm.get_data()
	var total := 0
	# Base mip only, AO and metallic preserved exactly.
	raw.resize(1024*1024*3)
	for j in range(1,raw.size(),3):
		total+=raw[j]
	var mean := roundi(float(total)/(1024*1024))
	for j in range(1,raw.size(),3):
		raw[j]=mean
	flat_rough.orm_texture=texture(Image.create_from_data(1024,1024,false,Image.FORMAT_RGB8,raw))
	var flat_albedo := native.duplicate(false) as ORMMaterial3D
	var avg := Color.BLACK
	for y in range(0,1024,4):
		for x in range(0,1024,4):
			avg+=albedo.get_pixel(x,y).srgb_to_linear()
	avg/=65536.0
	var flat := Image.create_empty(1024,1024,false,Image.FORMAT_RGB8)
	flat.fill(avg.linear_to_srgb())
	flat_albedo.albedo_texture=texture(flat)
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size=Vector2i(640,360)
	root.disable_3d=true
	viewport=SubViewport.new()
	viewport.size=SIZE
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var display := TextureRect.new()
	display.texture=viewport.get_texture()
	display.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	root.add_child(display)
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var env := WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color(0.17,0.19,0.22)
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color.WHITE
	env.environment.ambient_light_energy=0.65
	viewport.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-35,-35,0)
	sun.light_energy=2.0
	viewport.add_child(sun)
	ramp=MeshInstance3D.new()
	ramp.mesh=Metric.build_mesh(Vector3(8.65,0.3,2.9))
	ramp.rotation.z=0.38051
	viewport.add_child(ramp)
	var camera := Camera3D.new()
	camera.position=Vector3(-6.0,1.3,0.35)
	viewport.add_child(camera)
	camera.look_at(Vector3(1.0,0.5,0))
	camera.current=true
	for i in 32:
		await RenderingServer.frame_post_draw
	var names := ["compressed","native","flat_albedo","native_after_albedo","flat_roughness","native_after_roughness","normal_off","native_after_normal","anisotropy_off","native_after_anisotropy","corrected_roughness","native_after_corrected_roughness","corrected_combined","native_after_corrected_combined"]
	var materials := [compressed,native,flat_albedo,native,flat_rough,native,no_normal,native,no_aniso,native,corrected_rough,native,corrected,native]
	var baseline := ""
	var stable := true
	for i in names.size():
		var digest := await capture(names[i],materials[i])
		if digest.is_empty():
			fail("Capture failed")
			return
		if i==1:
			baseline=digest
		elif names[i].begins_with("native_after"):
			stable=stable and baseline==digest
	var f := FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"completed":true,"control_identical":stable,"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"resolution":[SIZE.x,SIZE.y],"map_hashes":HASHES,"corrected_map_hashes":REVIEW_HASHES,"ramp_size_m":[8.65,0.3,2.9],"ramp_rotation_z":0.38051,"cases":rows,"roughness_u8":mean,"qualification":"Isolated metric steel ramp fixture, raw component A/B/A; compressed comparison separate; not actual gameplay."},"\t"))
	f.close()
	quit(0 if stable else 1)
