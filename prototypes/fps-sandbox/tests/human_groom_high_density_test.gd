extends SceneTree
## Same authored groom and physical radius across the density comparison.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Coverage = preload("res://tools/human/groom/scalp_coverage_probe.gd")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
const Limits = preload("res://systems/character/groom/data/scalp_preview_limits.gd")
var lab: Control
var output: String
var checks: int = 0
var failures: int = 0
var records: Array[Dictionary] = []
var views: Array[String] = ["Front","Left","Top","Back"]


func _initialize() -> void:
	_run.call_deferred()


func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok


func _master_mode() -> bool:
	return false


func _run() -> void:
	var capture: bool = "--capture" in OS.get_cmdline_user_args()
	var master: bool = _master_mode()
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
	if not expect(lab.generate_groom(),"Natural groom generated"):
		quit(1)
		return
	var before: Dictionary = lab.identity.groom.to_dictionary()
	lab.volume_toggle.button_pressed = true
	expect(lab.fiber_count_menu.item_count==5,"Bundled budget unchanged")
	lab.anatomical_toggle.button_pressed = true
	expect(lab.fiber_count_menu.item_count==7 and lab.fiber_count_menu.get_item_id(5)==64 and lab.fiber_count_menu.get_item_id(6)==128,"High density and master available only on individual roots")
	lab.flow_toggle.button_pressed = true
	lab.hairline_density_menu.select(2)
	lab.hairline_taper_menu.select(2)
	lab.micro_strength.value = 50
	lab.micro_flyaway.value = 35
	lab.fiber_width_menu.select(0)
	if capture:
		lab.fiber_filter_menu.select(2)
	var skin: Material = lab.backend.body.material_override
	var mask_material: ShaderMaterial = Coverage.material()
	var fiber_mask: StandardMaterial3D = Coverage.fiber_material()
	var masks: Dictionary = {}
	if capture:
		var points: PackedVector3Array = lab.backend.fitted.positions
		var bounds := AABB(points[0],Vector3.ZERO)
		for point: Vector3 in points:
			bounds = bounds.expand(point)
		lab.preview.frame(lab.backend.body.to_global(bounds.get_center()-Vector3(0,0.028,0)),0.43,false)
		lab.backend.body.material_override = mask_material
		lab.backend.node.hide()
		for view: String in views:
			lab.preview.view(view)
			var bare: Image = await _image()
			masks[view] = Coverage.mask_pixels(bare)
			if not expect(not masks[view].is_empty() and not masks[view].scalp.is_empty(),"Valid bare mask "+view):
				quit(1)
				return
		lab.backend.body.material_override = skin
	var baseline_triangles: int = 0
	var baseline_weights := PackedVector3Array()
	var baseline_triangles_binding := PackedInt32Array()
	var baseline_parents := PackedInt32Array()
	var baseline_widths: Dictionary = {}
	var first_index: int = 5 if master else 4
	var old_count: int = Limits.HIGH_DENSITY_ROOTS if master else Limits.LEGACY_ROOTS
	var new_count: int = Limits.MAX_ROOTS if master else Limits.HIGH_DENSITY_ROOTS
	for index: int in [first_index,first_index+1]:
		lab.fiber_count_menu.select(index)
		if index==first_index:
			lab.fiber_toggle.button_pressed = true
			lab.backend.set_hair_shader(true)
			lab.backend.set_advanced_hair(true)
			lab.backend.set_hair_settings({"color":Color("#654321"),"melanin":0.45,"redness":0.2})
			if capture:
				lab.hair_lighting.apply(1,false)
				lab.backend.set_hair_occlusion(0.5)
		else:
			lab.fiber_lod_menu.item_selected.emit(0)
		var stats: Dictionary = lab.backend.fiber_stats.duplicate(true)
		var count: int = old_count if index==first_index else new_count
		if not expect(lab.backend.fiber_node.visible and stats.get("fibers",0)==count and stats.get("surface_samples",0)==count,"All %d unique fibres rendered"%count):
			quit(1)
			return
		expect(stats.surface_omitted==0 and stats.skipped_roots==0,"No omitted fibres")
		expect(lab.backend._fiber_visual_scale==1.0 and stats.effective_samples_max==16,"Physical calibre and 16 samples retained")
		expect(lab.identity.groom.to_dictionary()==before,"Authored document unchanged")
		var sampler: RefCounted = lab.backend._scalp_preview.sampler
		if index==first_index:
			baseline_triangles = stats.triangles
			baseline_weights = sampler.weights.duplicate()
			baseline_triangles_binding = sampler.triangles.duplicate()
			baseline_parents = sampler.parents.duplicate()
			baseline_widths = lab.backend._scalp_preview._optical_widths.duplicate()
		else:
			expect(stats.vertices<=(Limits.MASTER_VERTICES if master else Limits.HIGH_DENSITY_VERTICES) and stats.triangles==baseline_triangles*2,"Bounded doubled geometry")
			expect(sampler.weights.slice(0,old_count)==baseline_weights and sampler.triangles.slice(0,old_count*3)==baseline_triangles_binding and sampler.parents.slice(0,old_count)==baseline_parents,"Exact previous root prefix preserved")
			if master:
				expect(lab.backend.fiber_node.mesh.get_surface_count()==4 and stats.get("master_batches",0)==4,"Four bounded master batches")
			var widths: Dictionary = lab.backend._scalp_preview._optical_widths
			var same: bool = true
			for id: int in baseline_widths:
				if widths.get(id,-1.0)!=baseline_widths[id]:
					same = false
					break
			expect(same,"Existing physical width scales preserved")
			if capture:
				expect(lab.backend._optical_status.get("strands",0)==count,"High density optical volume available")
		print("DENSITY METRICS ",JSON.stringify(stats))
		if capture:
			for view: String in views:
				lab.preview.view(view)
				var stem: String = "%d-%s"%[count,view.to_lower()]
				var picture: Image = await _image()
				if not expect(picture.save_png(output.path_join(stem+".png"))==OK,"Save "+stem):
					quit(1)
					return
				lab.backend.body.material_override = mask_material
				lab.backend.fiber_node.material_override = fiber_mask
				lab.backend.node.hide()
				var mask: Image = await _image()
				var metrics: Dictionary = Coverage.measure(mask,masks[view])
				if not expect(not metrics.is_empty() and mask.save_png(output.path_join(stem+"-mask.png"))==OK,"Measure "+stem):
					quit(1)
					return
				lab.backend.body.material_override = skin
				lab.backend._sync_fiber_material()
				records.append({"file":stem+".png","view":view,"roots":count,"metrics":metrics,"stats":stats,"dimensions":[picture.get_width(),picture.get_height()]})
				print("CAPTURE ",stem," ",metrics)
	if not capture:
		lab.fiber_lod_menu.select(1)
		lab.fiber_lod_menu.item_selected.emit(1)
		var near: Dictionary = lab.backend.fiber_stats.duplicate()
		expect(near.get("fibers",0)==old_count and near.get("lod_source_fibers",0)==new_count and near.get("skipped_roots",-1)==0,"High-density source supports fibre LOD")
		lab.fiber_lod_menu.select(3)
		lab.fiber_lod_menu.item_selected.emit(3)
		var cards: Dictionary = lab.backend.fiber_stats.duplicate()
		expect(cards.get("fibers",0)==new_count and cards.get("card_count",0)==768 and cards.get("skipped_roots",-1)==0,"High-density source supports original cards")
		lab.fiber_lod_menu.select(4)
		lab.fiber_lod_menu.item_selected.emit(4)
		var hybrid: Dictionary = lab.backend.fiber_stats.duplicate()
		expect(hybrid.get("hybrid_card_source_fibers",0)==new_count and hybrid.get("hybrid_tube_fibers",-1)==0,"Unprotected high-density source supports hybrid")
		expect(lab.identity.groom.to_dictionary()==before,"LOD conversions leave authored groom unchanged")
	lab.fiber_toggle.button_pressed = false
	lab.anatomical_toggle.button_pressed = false
	expect(lab.fiber_count_menu.item_count==5 and lab.fiber_count_menu.get_selected_id()==32,"Return to bundled maximum safely")
	if capture:
		var file := FileAccess.open(output.path_join("density-review.json"),FileAccess.WRITE)
		if file==null:
			quit(1)
			return
		file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"captures":records},"\t"))
		file.close()
	lab.queue_free()
	await process_frame
	print("Human groom high density: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _image() -> Image:
	for i: int in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	return lab.preview.viewport.get_texture().get_image()
