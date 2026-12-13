extends SceneTree
## Native visual qualification only; no gameplay/profile defaults changed.
const LAB = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Coverage = preload("res://tools/human/groom/scalp_coverage_probe.gd")
const Metrics = preload("res://tools/human/groom/scalp_sampling_metrics.gd")
const SIZE = Vector2i(900,900)
var lab: Control
var output: String
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool,msg: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",msg)
	return ok

func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		quit(1)
		return
	var style: String = "crop"
	var count: int = 49152
	var guide_count: int = 384
	var look: bool = false
	var fast: bool = false
	var drape: bool = false
	var compact: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--style="):
			style = arg.trim_prefix("--style=")
		if arg.begins_with("--guides="):
			guide_count = int(arg.trim_prefix("--guides="))
		if arg.begins_with("--count="):
			count = int(arg.trim_prefix("--count="))
		look = look or arg=="--look"
		fast = fast or arg=="--fast"
		drape = drape or arg=="--drape"
		compact = compact or arg=="--compact"
	if not style in ["crop","side_part","curtains","afro","bob","long_straight","wavy","curly","baseline"] or not count in [18432,49152,98304] or not guide_count in [384,768] or (compact and (style!="afro" or drape)):
		quit(1)
		return
	root.size = Vector2i(1600,1000)
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not expect(lab.ready_for_review,"Actual Studio ready"):
		_finish()
		return
	var backend = lab.backend
	var ids: Array[int] = Distribution.select(backend._neutral_roots.positions,guide_count)
	var generator: Script = load("res://systems/character/groom/curves/"+("anatomical_groom" if style=="baseline" else "reference_"+style)+".gd")
	if not expect(generator!=null and ids.size()==guide_count,"Reference generator and canonical roots"):
		_finish()
		return
	var started: int = Time.get_ticks_usec()
	var curves: Dictionary = generator.generate(backend.fitted,ids,0.045,0,{"sweep":0.65,"front_lift_m":0.008,"hairline_flow":0.5}) if style=="baseline" else generator.generate(backend.fitted,ids,1.0)
	if not expect(curves.size()==ids.size(),"Generate all requested real guides"):
		_finish()
		return
	var corrected: Dictionary = Clearance.correct(backend.fitted,curves,lab.pick_surface)
	if not expect(corrected.size()==ids.size(),"Anatomical clearance"):
		_finish()
		return
	var guides := Set.new()
	var parameters: Dictionary = Set.DEFAULT_PARAMETERS.duplicate()
	parameters["profile"] = {"curtains":2,"afro":9,"wavy":2,"curly":4}.get(style,0)
	if not expect(guides.set_parameters(parameters) and guides.replace_batch(corrected),"Valid editable document"):
		_finish()
		return
	lab.identity.groom.curves = guides
	lab.editor.bind(guides)
	lab._sync_loaded_groom_controls()
	if not expect(lab._refresh("Reference candidate"),"Publish candidate"):
		_finish()
		return
	var guide_ms: float = (Time.get_ticks_usec()-started)/1000.0
	var before: Dictionary = lab.identity.groom.to_dictionary()
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = not drape and style not in ["afro","curly"]
	lab.reference_drape_transport = 1.0 if drape else 0.0
	lab.hairline_density_menu.select(2)
	lab.hairline_taper_menu.select(2)
	lab.front_band_menu.select(lab.front_band_menu.get_item_index(50))
	lab.hairline_irregularity_menu.select(lab.hairline_irregularity_menu.get_item_index(100))
	lab.micro_strength.value = 15 if style in ["afro","curly"] else 35
	lab.micro_flyaway.value = 20
	lab.fiber_count_menu.select(lab.fiber_count_menu.get_item_index(count/768))
	lab.fiber_width_menu.select(0)
	lab.fiber_lod_menu.select(15 if compact else 11)
	lab.fiber_filter_menu.select(2)
	started = Time.get_ticks_usec()
	lab.fiber_toggle.button_pressed = true
	var build_ms: float = (Time.get_ticks_usec()-started)/1000.0
	if not expect(is_instance_valid(backend._ribbon_node) and backend.fiber_stats.get("fibers",0)==count and backend.fiber_stats.get("surface_omitted",-1)==0,"Exact dense GPU source"):
		_finish()
		return
	var pigment: Color = Color("#241b17") if style=="afro" else Color("#4b3022")
	backend.set_hair_settings({"color":pigment,"melanin":0.55,"redness":0.18})
	lab.scalp_coverage_menu.select(4)
	lab.scalp_coverage_menu.item_selected.emit(4)
	lab.hair_lighting.apply(1,false)
	if look:
		backend.set_hair_settings({"primary_strength":0.88,"secondary_strength":0.45,"primary_roughness":0.19,"secondary_roughness":0.32,"transmission":0.18,"variation":0.8})
		backend.set_advanced_hair_settings({"root_darkening":0.24,"tip_lightening":0.10,"ambient_fill":0.01})
		lab.hair_lighting.apply(3,false)
		backend.set_optical_hdr(true)
		backend.set_hair_occlusion(0.32)
	else:
		backend.set_hair_occlusion(0.5)
	var v: SubViewport = lab.preview.viewport
	lab.preview.container.stretch = false
	v.size = SIZE
	v.use_taa = false
	v.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	v.scaling_3d_scale = 2.0
	v.msaa_3d = Viewport.MSAA_4X
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	lab.preview.camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	lab.preview.camera.reset_physics_interpolation()
	var fitted: PackedVector3Array = backend.fitted.positions
	var bounds := AABB(fitted[0],Vector3.ZERO)
	for point: Vector3 in fitted:
		bounds = bounds.expand(point)
	var offset: float = 0.055
	var distance: float = 0.56
	if style=="long_straight":
		offset = 0.23
		distance = 1.10
	elif style in ["wavy","curly","bob","curtains"]:
		offset = 0.11
		distance = 0.78
	lab.preview.frame(backend.body.to_global(bounds.get_center()-Vector3(0,offset,0)),distance,false)
	backend.node.hide()
	var skin: ShaderMaterial = backend._skin_surface
	var bare: ShaderMaterial = Coverage.material()
	var rows: Array[Dictionary] = []
	for name: String in (["Front","Left"] if fast else ["Front","Left","Back","Top"]):
		lab.preview.view(name)
		lab.preview.camera.force_update_transform()
		var stem: String = name.to_lower()
		if fast:
			await _image(stem)
			continue
		backend.fiber_node.hide()
		backend.body.material_override = bare
		var mask: Dictionary = Coverage.mask_pixels(await _image(stem+"-mask"))
		backend.body.material_override = skin
		backend.fiber_node.show()
		await _image(stem)
		backend.body.material_override = bare
		for m: ShaderMaterial in backend._ribbon_materials:
			m.set_shader_parameter("debug_coverage",true)
		var geometry: Image = await _image(stem+"-geometry")
		for m: ShaderMaterial in backend._ribbon_materials:
			m.set_shader_parameter("debug_coverage",false)
		backend.body.material_override = skin
		rows.append({"view":name,"coverage":Metrics.measure(geometry,mask.scalp)})
	expect(lab.identity.groom.to_dictionary()==before,"Author document unchanged")
	var report: Dictionary = {"style":style,"guide_count":guide_count,"count":count,"look":look,"fast":fast,"drape":drape,"compact":compact,"guide_ms":guide_ms,"build_ms":build_ms,"radius_m":guides.parameters().fiber_radius_m,"stats":backend.fiber_stats,"views":rows,"adapter":RenderingServer.get_video_adapter_name()}
	var f: FileAccess = FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if expect(f!=null,"Write report"):
		f.store_string(JSON.stringify(report,"\t"))
		f.close()
	print("REFERENCE REVIEW ",style," ",count," ",guide_ms,"ms guide ",build_ms,"ms render build")
	_finish()

func _image(name: String) -> Image:
	for i: int in 6:
		await process_frame
		await RenderingServer.frame_post_draw
	var img: Image = lab.preview.viewport.get_texture().get_image()
	expect(img.get_size()==SIZE and img.save_png(output.path_join(name+".png"))==OK,"Capture "+name)
	return img

func _finish() -> void:
	print("Human groom reference style probe: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
