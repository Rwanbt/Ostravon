extends SceneTree
## Studio integration and optional GPU capture. Root shading is not hair geometry.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Coverage = preload("res://tools/human/groom/scalp_coverage_probe.gd")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
var lab: Control
var checks: int = 0
var failures: int = 0
var output: String
var records: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok


func _run() -> void:
	var capture: bool = "--capture" in OS.get_cmdline_user_args()
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if capture and (DisplayServer.get_name()=="headless" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK):
		quit(1)
		return
	root.size = Vector2i(1600,1000)
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not expect(lab.ready_for_review,"Studio ready"):
		quit(1)
		return
	lab.workspace_panel.show_page(Workspace.Page.START)
	lab.groom_start_menu.select(1)
	lab.groom_start_menu.item_selected.emit(1)
	lab.groom_guide_density.select(1)
	lab.groom_hairline_flow.value = 50
	if not expect(lab.generate_groom(),"Natural groom"):
		quit(1)
		return
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = true
	lab.hairline_density_menu.select(2)
	lab.hairline_taper_menu.select(2)
	lab.micro_strength.value = 50
	lab.micro_flyaway.value = 35
	lab.fiber_count_menu.select(6 if capture else 0)
	lab.fiber_width_menu.select(0)
	if capture:
		lab.fiber_filter_menu.select(2)
	lab.fiber_toggle.button_pressed = true
	lab.backend.set_hair_shader(true)
	lab.backend.set_advanced_hair(true)
	lab.backend.set_hair_settings({"color":Color("#654321"),"melanin":0.45,"redness":0.2})
	if capture:
		lab.hair_lighting.apply(1,false)
		lab.backend.set_hair_occlusion(0.5)
	var before: Dictionary = lab.identity.groom.to_dictionary()
	var mesh: Mesh = lab.backend.fiber_node.mesh
	var skin: ShaderMaterial = lab.backend._skin_surface
	if not expect(mesh!=null and skin!=null and skin.get_shader_parameter("studio_scalp_strength")==0.0,"Disabled by default"):
		quit(1)
		return
	if capture:
		var points: PackedVector3Array = lab.backend.fitted.positions
		var bounds := AABB(points[0],Vector3.ZERO)
		for point: Vector3 in points:
			bounds = bounds.expand(point)
		lab.preview.frame(lab.backend.body.to_global(bounds.get_center()-Vector3(0,0.028,0)),0.43,false)
		lab.backend.node.hide()
		for view: String in ["Front","Left","Top","Back"]:
			lab.preview.view(view)
			var image: Image = await _image()
			expect(image.save_png(output.path_join("fibers-"+view.to_lower()+".png"))==OK,"Save baseline "+view)
	lab.scalp_coverage_menu.select(4)
	lab.scalp_coverage_menu.item_selected.emit(4)
	var stats: Dictionary = lab.backend.scalp_coverage_stats.duplicate()
	if not expect(not stats.is_empty() and stats.active_roots==lab.backend.fiber_stats.surface_samples and stats.covered_texels>0 and stats.mean_coverage>0.0,"Baked from active strands"):
		quit(1)
		return
	var texture: Texture2D = skin.get_shader_parameter("studio_scalp_coverage")
	expect(texture!=null and skin.get_shader_parameter("studio_scalp_strength")==1.0 and lab.backend.fiber_node.mesh==mesh,"Material-only activation")
	expect(not lab.backend.set_scalp_coverage(NAN) and skin.get_shader_parameter("studio_scalp_strength")==1.0,"Invalid strength rejected")
	print("SCALP CAP METRICS ",JSON.stringify(stats))
	if capture:
		texture.get_image().save_png(output.path_join("scalp-coverage.png"))
		for view: String in ["Front","Left","Top","Back"]:
			lab.preview.view(view)
			var picture: Image = await _image()
			expect(picture.save_png(output.path_join("layered-"+view.to_lower()+".png"))==OK,"Save cap+fibres "+view)
			lab.backend.fiber_node.hide()
			var only: Image = await _image()
			expect(only.save_png(output.path_join("cap-only-"+view.to_lower()+".png"))==OK,"Save cap only "+view)
			lab.backend.fiber_node.show()
		var file := FileAccess.open(output.path_join("scalp-review.json"),FileAccess.WRITE)
		if file!=null:
			file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"stats":stats,"fibers":lab.backend.fiber_stats.fibers},"\t"))
			file.close()
		else:
			expect(false,"Manifest")
	expect(lab.backend.set_scalp_coverage(0.5) and skin.get_shader_parameter("studio_scalp_coverage")==texture and lab.backend.scalp_coverage_stats.cache_hit,"Strength uses cached bake")
	lab.backend.set_fiber_color(Color("#20150f"))
	expect(skin.get_shader_parameter("studio_scalp_color")==Color("#20150f") and skin.get_shader_parameter("studio_scalp_coverage")==texture and lab.backend.fiber_node.mesh==mesh,"Recolor without reconstruction")
	expect(lab.backend.set_scalp_coverage(0.0) and skin.get_shader_parameter("studio_scalp_strength")==0.0 and skin.get_shader_parameter("studio_scalp_coverage")==null,"Disable and clear texture")
	expect(lab.backend.set_scalp_coverage(1.0) and skin.get_shader_parameter("studio_scalp_coverage")==texture,"Exact cache reuse")
	expect(lab.identity.groom.to_dictionary()==before,"No authored changes")
	if not capture:
		lab.fiber_lod_menu.select(3)
		lab.fiber_lod_menu.item_selected.emit(3)
		expect(lab.backend.fiber_stats.has("card_count") and skin.get_shader_parameter("studio_scalp_strength")==0.0 and lab.scalp_coverage_menu.disabled,"Cards suspend root shading")
		lab.fiber_lod_menu.select(0)
		lab.fiber_lod_menu.item_selected.emit(0)
		expect(skin.get_shader_parameter("studio_scalp_strength")==1.0 and not lab.scalp_coverage_menu.disabled and not lab.backend.scalp_coverage_stats.is_empty(),"Return restores root shading")
	lab.fiber_toggle.button_pressed = false
	expect(skin.get_shader_parameter("studio_scalp_strength")==0.0 and lab.backend.scalp_coverage_stats.is_empty(),"Hidden fibres disable cap")
	lab.queue_free()
	await process_frame
	print("Human groom scalp coverage studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _image() -> Image:
	for i: int in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	return lab.preview.viewport.get_texture().get_image()
