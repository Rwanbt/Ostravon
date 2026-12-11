extends "res://tests/human_groom_layered_studio_test.gd"
## Actual renderer diagnostic. All cases share a single mode-7 mesh.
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
	await RenderingServer.frame_post_draw
	return lab.preview.viewport.get_texture().get_image()

func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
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
	lab.fiber_count_menu.select(6 if "--master" in OS.get_cmdline_user_args() else 5)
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
	var doc: Dictionary = lab.identity.groom.to_dictionary()
	if not expect(mesh!=null and stats.get("layered_core_fibers",0)>0 and stats.skipped_roots==0,"Mode 7 mesh"):
		quit(1)
		return
	var surface: int = stats.layered_core_surface
	var core: ShaderMaterial = mesh.surface_get_material(surface)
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
	node.hide()
	lab.backend.body.material_override = Coverage.material()
	var mask: Dictionary = Coverage.mask_pixels(await _settle(8))
	lab.backend.body.material_override = Coverage.band_material()
	mask.bands = Coverage.band_masks(await _settle(8),mask)
	if not expect(mask.get("scalp",PackedInt32Array()).size()>0 and mask.bands.get("dense_7_18mm",PackedInt32Array()).size()>0,"Fixed anatomical mask"):
		quit(1)
		return
	node.show()
	lab.backend.body.material_override = skin
	var camera: Camera3D = lab.preview.camera
	var preview = lab.backend._scalp_preview
	var projected: Array[float] = []
	var radius: float = preview._optical_radius*preview._optical_scale
	# Camera-plane diameter of a nominal root, using actual source widths.
	for id: int in preview._optical_curves:
		var line: PackedVector3Array = preview._optical_curves[id]
		var world: Vector3 = node.to_global(line[0])
		var offset: Vector3 = camera.global_basis.x*radius*float(preview._optical_widths[id])
		if not camera.is_position_behind(world):
			projected.append(camera.unproject_position(world-offset).distance_to(camera.unproject_position(world+offset)))
	projected.sort()
	var diameters: Dictionary = {"radius_m":radius,"root_count":projected.size(),"p10_px":projected[int((projected.size()-1)*0.1)],"p50_px":projected[int((projected.size()-1)*0.5)],"p90_px":projected[int((projected.size()-1)*0.9)]}
	print("PROJECTED DIAMETER ",JSON.stringify(diameters))
	var cases: Array[Dictionary] = [
		{"id":"native-no-aa","scale":1.0,"msaa":Viewport.MSAA_DISABLED,"taa":false},
		{"id":"native-msaa4","scale":1.0,"msaa":Viewport.MSAA_4X,"taa":false},
		{"id":"spatial150-msaa4","scale":1.5,"msaa":Viewport.MSAA_4X,"taa":false},
		{"id":"spatial200-msaa4","scale":2.0,"msaa":Viewport.MSAA_4X,"taa":false},
		{"id":"native-taa-msaa4","scale":1.0,"msaa":Viewport.MSAA_4X,"taa":true},
		{"id":"spatial200-repeat","scale":2.0,"msaa":Viewport.MSAA_4X,"taa":false}
	]
	var rows: Array[Dictionary] = []
	var diagnostic: StandardMaterial3D = Coverage.fiber_material()
	var bare: ShaderMaterial = Coverage.material()
	for c: Dictionary in cases:
		_settings(v,c.scale,c.msaa,c.taa)
		var frames: int = 32 if c.taa else 8
		var color: Image = await _settle(frames)
		expect(color.get_size()==SIZE and color.save_png(output.path_join(c.id+".png"))==OK,"Color "+c.id)
		lab.backend.body.material_override = bare
		for i: int in mesh.get_surface_count():
			if i==surface:
				core.set_shader_parameter("debug_coverage",true)
			else:
				node.set_surface_override_material(i,diagnostic)
		var geometry: Image = await _settle(frames)
		expect(geometry.get_size()==SIZE and geometry.save_png(output.path_join(c.id+"-geometry.png"))==OK,"Diagnostic "+c.id)
		var row: Dictionary = {"id":c.id,"scale":v.scaling_3d_scale,"msaa_enum":v.msaa_3d,"taa":v.use_taa,"output":[geometry.get_width(),geometry.get_height()],"settle_frames":frames,"regions":{}}
		row.regions.all = Metrics.measure(geometry,mask.scalp)
		for name: String in Coverage.BAND_NAMES:
			row.regions[name] = Metrics.measure(geometry,mask.bands[name])
		expect(not row.regions.all.is_empty() and not row.regions.dense_7_18mm.is_empty(),"Coverage metrics "+c.id)
		expect(node.mesh==mesh and lab.backend.fiber_stats==stats and lab.identity.groom.to_dictionary()==doc,"Identical geometry and document "+c.id)
		rows.append(row)
		print("SAMPLING ",JSON.stringify(row))
		core.set_shader_parameter("debug_coverage",false)
		lab.backend.body.material_override = skin
		lab.backend._sync_fiber_material()
	# Restore original preview filter, never global project settings.
	lab.fiber_filter.enable(v,2,RenderingServer.get_current_rendering_method())
	var file := FileAccess.open(output.path_join("sampling-review.json"),FileAccess.WRITE)
	if expect(file!=null,"Manifest"):
		file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"stats":stats,"diameters":diameters,"cases":rows},"\t"))
		file.close()
	lab.fiber_toggle.button_pressed = false
	lab.queue_free()
	await process_frame
	print("Human groom sampling: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
