extends "res://tests/human_groom_layered_studio_test.gd"
const Metrics = preload("res://tools/human/groom/scalp_sampling_metrics.gd")
const SIZE = Vector2i(798,571)

func _settings(v: SubViewport, scale: float, aa: int, taa: bool) -> void:
	v.use_taa = false
	v.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	v.scaling_3d_scale = scale
	v.msaa_3d = aa
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	v.use_taa = taa

func _settle(frames: int) -> Image:
	for i: int in frames:
		await process_frame
		RenderingServer.force_draw(false,1.0/60.0)
		RenderingServer.force_sync()
	return lab.preview.viewport.get_texture().get_image()

func _save(image: Image, stem: String) -> void:
	expect(image.get_size()==SIZE and image.save_png(output.path_join(stem+".png"))==OK,"Capture "+stem)

func _run() -> void:
	var diagnose: bool = "--diagnose" in OS.get_cmdline_user_args()
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if (not diagnose and (DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus")) or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		printerr("Actual Forward+ renderer and absolute output required")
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
	var profile: int = 0
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--profile="):
			profile = int(arg.trim_prefix("--profile="))
	if not expect(profile in [0,4,9],"Supported comparison profile"):
		quit(1)
		return
	lab.profile_menu.select(profile)
	lab.length_slider.value = 0.12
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
	lab.fiber_count_menu.select(6)
	lab.fiber_width_menu.select(0)
	lab.fiber_filter_menu.select(2)
	lab.fiber_lod_menu.select(7)
	lab.fiber_toggle.button_pressed = true
	lab.backend.set_hair_shader(true)
	lab.backend.set_advanced_hair(true)
	lab.backend.set_hair_settings({"color":Color("#654321"),"melanin":0.45,"redness":0.2})
	lab.scalp_coverage_menu.select(4)
	lab.scalp_coverage_menu.item_selected.emit(4)
	lab.hair_lighting.apply(1,false)
	lab.backend.set_hair_occlusion(0.5)
	lab.coherent_core_toggle.button_pressed = true
	var stats: Dictionary = lab.backend.fiber_stats.duplicate()
	var node: MeshInstance3D = lab.backend.fiber_node
	var mesh: ArrayMesh = node.mesh
	print("MASTER STYLE STATS ",profile," ",JSON.stringify(stats)," mesh=",mesh!=null)
	var doc: Dictionary = lab.identity.groom.to_dictionary()
	if not expect(lab.fiber_lod_menu.get_selected_id()==7 and mesh!=null and stats.get("fibers",-1)==98304 and stats.skipped_roots==0 and stats.surface_omitted==0 and stats.layered_core_fibers+stats.layered_tube_fibers==98304 and stats.vertices<=stats.max_vertices,"Mode 7 mesh"):
		var fail_file := FileAccess.open(output.path_join("master-style-failure.json"),FileAccess.WRITE)
		if fail_file!=null:
			fail_file.store_string(JSON.stringify({"profile":profile,"requested_mode":7,"selected_mode":lab.fiber_lod_menu.get_selected_id(),"stats":stats,"mesh_present":mesh!=null,"checks":checks,"failures":failures},"\t"))
			fail_file.close()
		if diagnose:
			lab.fiber_lod_menu.select(0)
			lab.fiber_lod_menu.item_selected.emit(0)
			print("MASTER STYLE REFERENCE STATS ",JSON.stringify(lab.backend.fiber_stats))
		quit(1)
		return
	var surface: int = stats.layered_core_surface
	var core: ShaderMaterial = mesh.surface_get_material(surface) if surface>=0 else null
	var skin: ShaderMaterial = lab.backend._skin_surface
	var v: SubViewport = lab.preview.viewport
	lab.preview.container.stretch = false
	v.size = SIZE
	var points: PackedVector3Array = lab.backend.fitted.positions
	var bounds := AABB(points[0],Vector3.ZERO)
	for point: Vector3 in points:
		bounds = bounds.expand(point)
	lab.preview.frame(lab.backend.body.to_global(bounds.get_center()-Vector3(0,0.028,0)),0.43,false)
	lab.preview.view("Front")
	lab.backend.node.hide()
	_settings(v,2.0,Viewport.MSAA_4X,false)
	lab.preview.camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	lab.preview.camera.reset_physics_interpolation()
	var p = lab.backend._scalp_preview
	var sources: Dictionary = p._optical_curves
	expect(sources.size()==98304 and p._optical_widths.size()==98304,"Full source data")
	var optical: Dictionary = lab.backend._optical_status.duplicate()
	var density_valid: bool = lab.backend.advanced_hair_material.get_shader_parameter("density_valid")
	print("MASTER OPTICAL ",JSON.stringify(optical)," active_roots=",lab.backend.scalp_coverage_stats.active_roots," density_valid=",density_valid)
	expect(lab.backend.scalp_coverage_stats.active_roots==98304,"Full backing")
	expect(density_valid and optical.get("strands",0)==98304 and optical.get("samples",INF)<=4000000 and optical.get("mass_relative_error",INF)<0.00001,"Full optical volume within budget and mass tolerance")
	if diagnose:
		quit(0 if failures==0 else 1)
		return
	var backing: ShaderMaterial = Coverage.root_material(skin.get_shader_parameter("studio_scalp_coverage"),skin.get_shader_parameter("studio_scalp_strength"))
	var diagnostic: StandardMaterial3D = Coverage.fiber_material()
	var bare: ShaderMaterial = Coverage.material()
	var bands: ShaderMaterial = Coverage.band_material()
	var rows: Array[Dictionary] = []
	RenderingServer.render_loop_enabled = false
	for direction: String in ["Front","Left","Back","Top"]:
		lab.preview.view(direction)
		lab.preview.camera.force_update_transform()
		RenderingServer.force_sync()
		var stem: String = direction.to_lower()
		node.hide()
		lab.backend.body.material_override = bare
		var mask_img: Image = await _settle(8)
		var mask: Dictionary = Coverage.mask_pixels(mask_img)
		_save(mask_img,stem+"-mask")
		lab.backend.body.material_override = bands
		var band_img: Image = await _settle(8)
		mask.bands = Coverage.band_masks(band_img,mask)
		_save(band_img,stem+"-bands")
		node.show()
		lab.backend.body.material_override = skin
		var color: Image = await _settle(8)
		_save(color,stem+"-shaded")
		lab.backend.body.material_override = bare
		for i: int in mesh.get_surface_count():
			if i==surface:
				core.set_shader_parameter("debug_coverage",true)
			else:
				node.set_surface_override_material(i,diagnostic)
		var geometry: Image = await _settle(8)
		_save(geometry,stem+"-geometry")
		lab.backend.body.material_override = backing
		var combined: Image = await _settle(8)
		_save(combined,stem+"-backing")
		var row: Dictionary = {"view":direction,"regions":{},"layers":Coverage.measure_layers(geometry,combined,mask)}
		row.regions.all = Metrics.measure(geometry,mask.scalp)
		for name: String in Coverage.BAND_NAMES:
			row.regions[name] = Metrics.measure(geometry,mask.bands[name])
		expect(not row.regions.all.is_empty() and not row.layers.is_empty(),"Valid scalp ROI "+direction)
		if direction=="Front":
			expect(not row.regions.dense_7_18mm.is_empty(),"Valid frontal dense ROI")
		if core!=null:
			core.set_shader_parameter("debug_coverage",false)
		lab.backend.body.material_override = skin
		lab.backend._sync_fiber_material()
		expect(node.mesh==mesh and lab.backend.fiber_stats==stats and lab.identity.groom.to_dictionary()==doc,"Geometry and document unchanged "+direction)
		rows.append(row)
		print("MASTER STYLE ",profile," ",direction," ",JSON.stringify(row))
	RenderingServer.render_loop_enabled = true
	var file := FileAccess.open(output.path_join("master-style-review.json"),FileAccess.WRITE)
	if expect(file!=null,"Manifest"):
		file.store_string(JSON.stringify({"profile":profile,"profile_name":lab.profile_menu.get_item_text(profile),"length_m":lab.length_slider.value,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"output":[SIZE.x,SIZE.y],"stats":stats,"optical":optical,"density_valid":density_valid,"backing_roots":lab.backend.scalp_coverage_stats.active_roots,"rows":rows,"checks":checks,"failures":failures},"\t"))
		file.close()
	lab.fiber_toggle.button_pressed = false
	lab.queue_free()
	await process_frame
	print("Human groom master style: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
