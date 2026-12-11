extends SceneTree
## H2 A/B: same source groom, physical fibre radius, root backing and camera.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Coverage = preload("res://tools/human/groom/scalp_coverage_probe.gd")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_tied_example.gd")
var lab: Control
var checks: int = 0
var failures: int = 0
var output: String
var records: Array[Dictionary] = []
var capture_views: Array[String] = ["Front","Left","Top","Back"]


func _initialize() -> void:
	_run.call_deferred()


func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok


func _adaptive_mode() -> bool:
	return false


func _coverage_mode() -> bool:
	return false


func _upper_mode() -> bool:
	return false


func _drape_mode() -> bool:
	return false


func _run() -> void:
	var capture: bool = "--capture" in OS.get_cmdline_user_args()
	if "--front-only" in OS.get_cmdline_user_args():
		capture_views = ["Front"]
	elif "--front-side" in OS.get_cmdline_user_args():
		capture_views = ["Front","Left"]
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
	lab.fiber_count_menu.select(5 if (capture and not "--small" in OS.get_cmdline_user_args()) or "--large" in OS.get_cmdline_user_args() else 3)
	lab.fiber_width_menu.select(0)
	if capture:
		lab.fiber_filter_menu.select(2)
	lab.fiber_toggle.button_pressed = true
	lab.backend.set_hair_shader(true)
	lab.backend.set_advanced_hair(true)
	lab.backend.set_hair_settings({"color":Color("#654321"),"melanin":0.45,"redness":0.2})
	lab.scalp_coverage_menu.select(4)
	lab.scalp_coverage_menu.item_selected.emit(4)
	if capture:
		lab.hair_lighting.apply(1,false)
		lab.backend.set_hair_occlusion(0.5)
	var before: Dictionary = lab.identity.groom.to_dictionary()
	var reference: Dictionary = lab.backend.fiber_stats.duplicate()
	var skin: ShaderMaterial = lab.backend._skin_surface
	if not expect(lab.backend.fiber_node.visible and reference.fibers>0 and skin.get_shader_parameter("studio_scalp_strength")==1.0,"Reference and root backing active"):
		quit(1)
		return
	var reference_hash: int = hash(var_to_bytes(lab.backend.fiber_node.mesh.surface_get_arrays(0))) if not capture else 0
	var bare_material: ShaderMaterial = Coverage.material()
	var masks: Dictionary = {}
	if capture:
		# Diagnostic capture uses a fixed viewport independent of desktop
		# window resizes and the dynamically sized control panel.
		lab.preview.container.stretch = false
		lab.preview.viewport.size = Vector2i(798,571)
		var points: PackedVector3Array = lab.backend.fitted.positions
		var bounds := AABB(points[0],Vector3.ZERO)
		for point: Vector3 in points:
			bounds = bounds.expand(point)
		lab.preview.frame(lab.backend.body.to_global(bounds.get_center()-Vector3(0,0.028,0)),0.43,false)
		lab.backend.node.hide()
		for view: String in capture_views:
			lab.preview.view(view)
			lab.backend.body.material_override = bare_material
			lab.backend.fiber_node.hide()
			masks[view] = Coverage.mask_pixels(await _image())
			lab.backend.fiber_node.show()
		lab.backend.body.material_override = skin
		if not _drape_mode():
			await _capture("reference",masks,skin)
	lab.fiber_lod_menu.select(5)
	lab.fiber_lod_menu.item_selected.emit(5)
	var stats: Dictionary = lab.backend.fiber_stats.duplicate()
	print("LAYERED METRICS ",JSON.stringify(stats))
	if not expect(lab.fiber_lod_menu.get_selected_id()==5 and stats.get("layered_core_fibers",0)>0,"Compatible interior geometry"):
		quit(1)
		return
	var mesh: ArrayMesh = lab.backend.fiber_node.mesh
	var surface: int = stats.layered_core_surface
	expect(stats.layered_tube_fibers+stats.layered_core_fibers==reference.fibers and stats.fibers==reference.fibers and stats.skipped_roots==0,"Exact source partition")
	expect(stats.triangles<reference.triangles and stats.vertices<=stats.get("max_vertices",4800000),"Joint budget and triangle reduction")
	expect(surface==mesh.get_surface_count()-1 and surface>=1,"Separate core surface")
	expect(lab.backend.fiber_node.material_override==null and lab.backend.fiber_node.get_surface_override_material(0)!=null,"Tube and core materials separated")
	expect(skin.get_shader_parameter("studio_scalp_strength")==1.0 and lab.backend.scalp_coverage_stats.active_roots==reference.fibers,"Full-source backing preserved")
	expect(lab.identity.groom.to_dictionary()==before,"No authored changes")
	var baseline_layered: Dictionary = stats.duplicate()
	var adaptive_stats: Dictionary = {}
	var adaptive_mode: bool = _adaptive_mode()
	var coverage_mode: bool = _coverage_mode()
	var upper_mode: bool = _upper_mode()
	var drape_mode: bool = _drape_mode()
	var coverage_stats: Dictionary = {}
	if adaptive_mode:
		if capture and not coverage_mode:
			await _capture("layered",masks,skin)
		var old_binding: PackedByteArray = lab.backend._scalp_preview._sampler_state.duplicate()
		lab.fiber_lod_menu.select(6)
		lab.fiber_lod_menu.item_selected.emit(6)
		stats = lab.backend.fiber_stats.duplicate()
		if not expect(lab.fiber_lod_menu.get_selected_id()==6 and stats.get("layered_rescued_parents",0)>0,"Adaptive groups recovered"):
			quit(1)
			return
		expect(stats.layered_core_fibers>baseline_layered.layered_core_fibers and stats.triangles<baseline_layered.triangles,"More source fibres represented at lower triangle count")
		expect(stats.layered_tube_fibers+stats.layered_core_fibers==reference.fibers and stats.skipped_roots==0,"Adaptive partition exhaustive")
		expect(lab.backend._scalp_preview._sampler_state==old_binding and stats.surface_sample_cache_hit and stats.surface_expand_cache_hit,"Adaptive reuses source stages")
		adaptive_stats = stats.duplicate()
		print("ADAPTIVE METRICS ",JSON.stringify(stats))
		if capture and not drape_mode:
			await _capture("adaptive",masks,skin)
		if coverage_mode:
			lab.fiber_lod_menu.select(7)
			lab.fiber_lod_menu.item_selected.emit(7)
			stats = lab.backend.fiber_stats.duplicate()
			if not expect(lab.fiber_lod_menu.get_selected_id()==7 and stats.get("layered_core_fibers",0)>0,"Coverage mode published"):
				quit(1)
				return
			expect(stats.layered_inner_sources>0 and stats.layered_middle_sources>0,"Interior and intermediate layers present")
			expect(stats.layered_inner_sources+stats.layered_middle_sources==stats.layered_core_fibers,"Tier source accounting")
			expect(stats.layered_inner_cards+stats.layered_middle_cards==stats.layered_card_count,"Tier card accounting")
			expect(stats.layered_core_fibers+stats.layered_tube_fibers==reference.fibers and stats.skipped_roots==0,"Coverage partition exhaustive")
			expect(stats.layered_coverage_rejected_fits>0 and stats.triangles<reference.triangles,"Poor projections rejected within budget")
			expect(stats.surface_front_volume==0.0 and lab.backend._scalp_preview._sampler_state==old_binding and stats.surface_sample_cache_hit and stats.surface_expand_cache_hit,"Identical source distribution, cache reuse")
			expect(lab.backend.scalp_coverage_stats.active_roots==reference.fibers and skin.get_shader_parameter("studio_scalp_strength")==1.0,"Full source backing preserved")
			expect(lab.identity.groom.to_dictionary()==before,"Coverage remains preview-only")
			print("COVERAGE METRICS ",JSON.stringify(stats))
			coverage_stats = stats.duplicate()
			if upper_mode:
				if capture:
					lab.coherent_core_toggle.button_pressed = true
					await _capture("coverage-coherent",masks,skin)
				lab.fiber_lod_menu.select(8)
				lab.fiber_lod_menu.item_selected.emit(8)
				stats = lab.backend.fiber_stats.duplicate()
				if not expect(lab.fiber_lod_menu.get_selected_id()==8 and stats.get("layered_upper_sources",0)>0,"Upper mode published"):
					quit(1)
					return
				expect(stats.layered_upper_sources+stats.layered_finishing_sources==stats.layered_tube_fibers,"Upper and finishing source partition")
				expect(stats.layered_tube_fibers==coverage_stats.layered_tube_fibers and stats.layered_core_fibers==coverage_stats.layered_core_fibers and stats.skipped_roots==0,"Identical core and full source population")
				expect(stats.vertices<=stats.max_vertices and stats.triangles>coverage_stats.triangles,"Additional topology within joint budget")
				expect(stats.effective_samples_min==coverage_stats.effective_samples_min and stats.effective_samples_max==coverage_stats.effective_samples_max,"Same longitudinal detail")
				expect(stats.surface_sample_cache_hit and stats.surface_expand_cache_hit and lab.identity.groom.to_dictionary()==before,"Upper mode reuses unchanged source geometry")
				print("UPPER METRICS ",JSON.stringify(stats))
			if drape_mode:
				var clump_before: Dictionary = lab.backend._scalp_preview._clumped_strands.curves
				if capture:
					lab.coherent_core_toggle.button_pressed = true
					await _capture("coverage-coherent",masks,skin)
				lab.fiber_lod_menu.select(9)
				lab.fiber_lod_menu.item_selected.emit(9)
				stats = lab.backend.fiber_stats.duplicate()
				if not expect(lab.fiber_lod_menu.get_selected_id()==9 and stats.has("drape_changed"),"Drape mode published"):
					quit(1)
					return
				expect(stats.drape_candidates>0 and stats.drape_energy_after<=stats.drape_energy_before,"Projected overlap objective nonincreasing")
				expect(stats.drape_changed>0 and stats.drape_max_displacement_m<=0.003002,"Bounded selective relaxation")
				expect(absf(stats.drape_mass_after-stats.drape_mass_before)<=stats.drape_mass_before*0.005,"Projection mass retained")
				expect(stats.fibers==reference.fibers and stats.skipped_roots==0 and stats.layered_core_fibers+stats.layered_tube_fibers==reference.fibers,"Full source partition")
				expect(stats.vertices<=stats.max_vertices and stats.surface_clump_cache_hit and stats.surface_expand_cache_hit,"Budget and pre-drape caches")
				expect(lab.backend._scalp_preview._clumped_strands.curves==clump_before,"Original clump cache retained")
				expect(lab.identity.groom.to_dictionary()==before and lab.backend.scalp_coverage_stats.active_roots==reference.fibers,"Authored groom and backing preserved")
				print("DRAPE METRICS ",JSON.stringify(stats))
		else:
			lab.front_volume_menu.select(2)
			lab.front_volume_menu.item_selected.emit(2)
			stats = lab.backend.fiber_stats.duplicate()
			if not expect(lab.fiber_lod_menu.get_selected_id()==6 and stats.get("layered_core_fibers",0)>0,"Frontal adaptive mesh published"):
				quit(1)
				return
			expect(stats.surface_front_volume==1.0 and stats.surface_front_dense_count>adaptive_stats.surface_front_dense_count and stats.surface_samples==reference.surface_samples,"Frontal density increased at fixed count")
			expect(not stats.surface_sample_cache_hit and lab.backend._scalp_preview._sampler_state!=old_binding,"Front option invalidates root cache")
			expect(stats.layered_tube_fibers+stats.layered_core_fibers==reference.fibers and stats.skipped_roots==0 and stats.surface_omitted==0,"Redistributed sources preserved")
			expect(lab.backend.scalp_coverage_stats.active_roots==reference.fibers and skin.get_shader_parameter("studio_scalp_strength")==1.0,"Backing rebaked for front distribution")
			expect(lab.identity.groom.to_dictionary()==before,"Adaptive and front options remain preview-only")
			print("FRONT METRICS ",JSON.stringify(stats))
		mesh = lab.backend.fiber_node.mesh
		surface = stats.layered_core_surface
	# Snapshot cache state around diagnostic-only material overrides. Do not
	# assume the live graphical skeleton has an unchanged bitwise pose.
	var key_before: PackedByteArray = lab.backend._scalp_preview._last_key.duplicate()
	var eval_before: PackedByteArray = lab.backend._scalp_preview._evaluate_key.duplicate()
	var binding_before: PackedByteArray = lab.backend._scalp_preview._sampler_state.duplicate()
	var prepared: Dictionary = lab.backend._prepare_volume_curves()
	var labels: Dictionary = lab.backend._flow_labels(prepared.curves)
	print("H2 KEY ",{"size":key_before.size(),"eligible":lab.backend._scalp_preview._key_eligible(lab.backend._neutral_roots,lab.backend.fitted,prepared,labels,lab.backend._volume_options),"curves":prepared.curves.size(),"options":lab.backend._volume_options,"mesh_retained":lab.backend._scalp_preview._last_mesh==mesh})
	if capture:
		await _capture("drape-coherent" if drape_mode else ("upper-coherent" if upper_mode else ("coverage" if coverage_mode else ("front-adaptive" if adaptive_mode else "layered"))),masks,skin)
		if upper_mode or drape_mode:
			lab.coherent_core_toggle.button_pressed = false
		if coverage_mode and not upper_mode and not drape_mode and "--coherent" in OS.get_cmdline_user_args():
			lab.coherent_core_toggle.button_pressed = true
			await _capture("coverage-coherent",masks,skin)
			lab.coherent_core_toggle.button_pressed = false
		var file := FileAccess.open(output.path_join("layered-review.json"),FileAccess.WRITE)
		if file!=null:
			file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"reference":reference,"layered":baseline_layered,"adaptive":adaptive_stats,"coverage":coverage_stats,"final":stats,"captures":records},"\t"))
			file.close()
		else:
			expect(false,"Manifest")
	var material: ShaderMaterial = mesh.surface_get_material(surface) as ShaderMaterial
	if coverage_mode:
		var atlas: Texture2D = material.get_shader_parameter("strand_atlas")
		var arcs: PackedVector2Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_TEX_UV2]
		expect(arcs.size()==mesh.surface_get_array_len(surface) and is_equal_approx(arcs[0].x,0.0) and is_equal_approx(arcs[-1].x,1.0),"Independent normalized arc coordinate")
		expect(lab.coherent_core_toggle.visible and not lab.coherent_core_toggle.button_pressed,"Coherent shading opt-in")
		lab.coherent_core_toggle.button_pressed = true
		expect(material.shader==lab.backend.CORE_COHERENT and material.get_shader_parameter("strand_atlas")==atlas and lab.backend.fiber_node.mesh==mesh,"Material-only switch retains atlas and mesh")
		expect(lab.backend.set_advanced_hair_settings({"root_darkening":0.31,"ambient_fill":0.025}) and is_equal_approx(material.get_shader_parameter("root_darkening"),0.31) and is_equal_approx(material.get_shader_parameter("ambient_fill"),0.025),"Advanced optical settings mirrored")
		expect(lab.backend.set_hair_settings({"melanin":0.6,"primary_roughness":0.4}) and is_equal_approx(material.get_shader_parameter("melanin"),0.6) and is_equal_approx(material.get_shader_parameter("primary_roughness"),0.4),"Common optics mirrored")
		expect(lab.backend.set_hair_occlusion(0.5) and material.get_shader_parameter("density_valid")==true and material.get_shader_parameter("density_volume")==lab.backend.advanced_hair_material.get_shader_parameter("density_volume"),"Shared source density volume")
		expect(lab.backend.set_hair_occlusion(0.0) and material.get_shader_parameter("density_valid")==false,"Density clear mirrored")
		lab.backend.set_advanced_hair(false)
		expect(material.shader==lab.backend.CORE_LEGACY and material.get_shader_parameter("strand_atlas")==atlas,"Basic shader uses legacy core")
		lab.backend.set_advanced_hair(true)
		expect(material.shader==lab.backend.CORE_COHERENT and material.get_shader_parameter("strand_atlas")==atlas,"Advanced shader restores coherent core")
		lab.coherent_core_toggle.button_pressed = false
		expect(material.shader==lab.backend.CORE_LEGACY and material.get_shader_parameter("strand_atlas")==atlas and lab.backend.fiber_node.mesh==mesh,"Reversible material switch")
		expect(lab.identity.groom.to_dictionary()==before,"Optics leave authored groom unchanged")
	lab.backend.set_fiber_color(Color("#20150f"))
	expect(material.get_shader_parameter("color")==Color("#20150f") and lab.backend.fiber_node.mesh==mesh,"Material-only color")
	lab._toggle_fibers(true)
	var preview = lab.backend._scalp_preview
	var same_input: bool = key_before==preview._last_key and not key_before.is_empty() and binding_before==preview._sampler_state
	print("H2 CACHE ",{"same_input":same_input,"same_evaluate":eval_before==preview._evaluate_key,"cache_hit":lab.backend.fiber_stats.get("surface_cache_hit",false),"same_mesh":lab.backend.fiber_node.mesh==mesh,"key_size":key_before.size()})
	expect(lab.backend.fiber_stats.get("surface_cache_hit",false) and lab.backend.fiber_node.mesh==mesh,"Exact cache reuse")
	if not capture:
		if adaptive_mode:
			lab.front_volume_menu.select(0)
			lab.front_volume_menu.item_selected.emit(0)
		lab.fiber_lod_menu.select(0)
		lab.fiber_lod_menu.item_selected.emit(0)
		expect(lab.backend.fiber_node.material_override!=null and hash(var_to_bytes(lab.backend.fiber_node.mesh.surface_get_arrays(0)))==reference_hash,"Original tube mesh restored")
		expect(lab.identity.groom.to_dictionary()==before,"Roundtrip unchanged")
		lab.fiber_toggle.button_pressed = false
		lab.backend.set_scalp_coverage(0.0)
		if expect(Example.install(lab),"Install tied fixture"):
			Example.open_panel(lab)
			var tied: Control = lab.group_panel.tied_panel
			tied.preview_button.pressed.emit()
			if expect(lab.tied_tool.draft_records.size()==1,"Tie draft"):
				tied.apply_button.pressed.emit()
				tied.close_button.pressed.emit()
				lab.fiber_count_menu.select(0)
				lab.fiber_toggle.button_pressed = true
				var tied_reference: Dictionary = lab.backend.fiber_stats.duplicate()
				var tied_doc: Dictionary = lab.identity.groom.to_dictionary()
				var target: int = 9 if drape_mode else (8 if upper_mode else (7 if coverage_mode else (6 if adaptive_mode else 5)))
				lab.fiber_lod_menu.select(target)
				lab.fiber_lod_menu.item_selected.emit(target)
				var result: Dictionary = lab.backend.fiber_stats
				expect(lab.fiber_lod_menu.get_selected_id()==target and result.get("layered_tube_fibers",0)>=tied_reference.surface_attached,"Protected tied sources remain tubes")
				expect(result.get("pin_samples",-1)==tied_reference.pin_samples and result.get("max_pin_offset_m",-1.0)==0.0 and tied_reference.pin_samples>0,"All tie pins preserved")
				expect(lab.identity.groom.to_dictionary()==tied_doc,"Tied document unchanged")
	lab.fiber_toggle.button_pressed = false
	expect(skin.get_shader_parameter("studio_scalp_strength")==0.0,"Hide clears backing")
	lab.queue_free()
	await process_frame
	print("Human groom layered studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _capture(name: String, masks: Dictionary, skin: ShaderMaterial) -> void:
	var node: MeshInstance3D = lab.backend.fiber_node
	var mesh: ArrayMesh = node.mesh
	var surface: int = lab.backend.fiber_stats.get("layered_core_surface",-1)
	var diagnostic_fiber: StandardMaterial3D = Coverage.fiber_material()
	var backing: ShaderMaterial = Coverage.root_material(skin.get_shader_parameter("studio_scalp_coverage"),1.0)
	var bare: ShaderMaterial = Coverage.material()
	for view: String in capture_views:
		lab.preview.view(view)
		var stem: String = name+"-"+view.to_lower()
		var color: Image = await _image()
		expect(color.save_png(output.path_join(stem+".png"))==OK,"Save "+stem)
		node.material_override = null
		for i: int in mesh.get_surface_count():
			if i==surface:
				var core: ShaderMaterial = mesh.surface_get_material(i) as ShaderMaterial
				core.set_shader_parameter("debug_coverage",true)
				node.set_surface_override_material(i,null)
			else:
				node.set_surface_override_material(i,diagnostic_fiber)
		lab.backend.body.material_override = bare
		var geometry: Image = await _image()
		lab.backend.body.material_override = backing
		var combined: Image = await _image()
		var metrics: Dictionary = Coverage.measure_layers(geometry,combined,masks[view])
		expect(not metrics.is_empty(),"Diagnostic "+stem)
		expect(geometry.save_png(output.path_join(stem+"-geometry.png"))==OK and combined.save_png(output.path_join(stem+"-layers.png"))==OK,"Save diagnostic "+stem)
		var record: Dictionary = {"mode":name,"view":view,"size":[color.get_width(),color.get_height()],"metrics":metrics}
		if _drape_mode():
			var regional: Dictionary = Coverage.regions(geometry,combined,masks[view])
			var total: int = 0
			for tile: Dictionary in regional.get("cells",[]):
				total += tile.pixels
			expect(total==metrics.scalp_pixels,"Regional diagnostic accounts for all scalp pixels")
			record.regions = regional
		if masks[view].has("bands"):
			var bands: Dictionary = Coverage.measure_bands(geometry,combined,masks[view])
			var total: int = 0
			for band: Dictionary in bands.values():
				total += band.get("scalp_pixels",0)
			expect(total==metrics.scalp_pixels,"Anatomical diagnostic accounts for all scalp pixels")
			record.bands = bands
		records.append(record)
		print("H2 CAPTURE ",stem," ",metrics)
		if surface>=0:
			mesh.surface_get_material(surface).set_shader_parameter("debug_coverage",false)
		for i: int in mesh.get_surface_count():
			node.set_surface_override_material(i,null)
		lab.backend.body.material_override = skin
		lab.backend._sync_fiber_material()


func _image() -> Image:
	for i: int in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	return lab.preview.viewport.get_texture().get_image()
