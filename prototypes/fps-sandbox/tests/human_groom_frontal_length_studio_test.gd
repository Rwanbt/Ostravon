extends "res://tests/human_groom_layered_studio_test.gd"
## Focused A/B using one identical authored groom, same bindings and widths.
func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var capture: bool = "--capture" in args
	capture_views = ["Front"]
	if "--front-side" in args:
		capture_views.append("Left")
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
	lab.fiber_count_menu.select(6 if "--master" in args else (5 if (capture or "--large" in args) and not "--small" in args else 3))
	lab.fiber_width_menu.select(0)
	if capture:
		lab.fiber_filter_menu.select(2)
	lab.fiber_lod_menu.select(7)
	lab.fiber_toggle.button_pressed = true
	lab.backend.set_hair_shader(true)
	lab.backend.set_advanced_hair(true)
	lab.backend.set_hair_settings({"color":Color("#654321"),"melanin":0.45,"redness":0.2})
	lab.scalp_coverage_menu.select(4)
	lab.scalp_coverage_menu.item_selected.emit(4)
	if capture:
		lab.hair_lighting.apply(1,false)
		lab.backend.set_hair_occlusion(0.5)
	lab.coherent_core_toggle.button_pressed = true
	var before: Dictionary = lab.identity.groom.to_dictionary()
	var baseline: Dictionary = lab.backend.fiber_stats.duplicate()
	if not expect(baseline.get("layered_core_fibers",0)>0 and baseline.get("skipped_roots",-1)==0,"Baseline layered preview"):
		quit(1)
		return
	var preview = lab.backend._scalp_preview
	var binding: PackedByteArray = preview._sampler_state.duplicate()
	var source_curves: Dictionary = preview._optical_curves.duplicate()
	var source_widths: Dictionary = preview._optical_widths.duplicate()
	var saved_mesh: int = hash(var_to_bytes(lab.backend.fiber_node.mesh.surface_get_arrays(0))) if not capture else 0
	var skin: ShaderMaterial = lab.backend._skin_surface
	var masks: Dictionary = {}
	if capture:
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
			lab.backend.fiber_node.hide()
			lab.backend.body.material_override = Coverage.material()
			masks[view] = Coverage.mask_pixels(await _image())
			lab.backend.body.material_override = Coverage.band_material()
			var band_image: Image = await _image()
			masks[view].bands = Coverage.band_masks(band_image,masks[view])
			expect(not masks[view].bands.is_empty(),"Anatomical mask "+view)
			expect(band_image.save_png(output.path_join("bands-"+view.to_lower()+".png"))==OK,"Save bands "+view)
			lab.backend.fiber_node.show()
			lab.backend.body.material_override = skin
		await _capture("baseline-coherent",masks,skin)
	lab.fiber_lod_menu.select(10)
	lab.fiber_lod_menu.item_selected.emit(10)
	var final: Dictionary = lab.backend.fiber_stats.duplicate()
	if not expect(final.get("frontal_length_changed",0)>0 and final.get("lod_level",-1)==10,"Length-only recovery active"):
		quit(1)
		return
	expect(final.fibers==baseline.fibers and final.skipped_roots==0,"Fixed population, no omission")
	expect(final.layered_core_fibers+final.layered_tube_fibers==final.fibers and final.vertices<=final.max_vertices,"Full partition and joint budget")
	expect(final.frontal_length_max_relative_recovery<=0.100001 and final.frontal_length_max_displacement_m<=0.005001,"Bounded recovery")
	expect(final.surface_sample_cache_hit and final.surface_expand_cache_hit and final.surface_clump_cache_hit and preview._sampler_state==binding,"Source stages retained")
	expect(source_widths==preview._optical_widths,"Exact width metadata")
	var changed: int = 0
	var mismatch: int = 0
	for id: int in source_curves:
		var old: PackedVector3Array = source_curves[id]
		var line: PackedVector3Array = preview._optical_curves.get(id,PackedVector3Array())
		if line.size()!=old.size() or line[0]!=old[0]:
			mismatch += 1
		elif line!=old:
			changed += 1
	expect(mismatch==0 and changed==final.frontal_length_changed,"Exact source IDs and roots; count matches")
	expect(lab.identity.groom.to_dictionary()==before and lab.backend.scalp_coverage_stats.active_roots==baseline.fibers,"Authored groom and backing preserved")
	print("FRONTAL LENGTH METRICS ",JSON.stringify(final))
	if capture:
		await _capture("length-coherent",masks,skin)
		var file := FileAccess.open(output.path_join("frontal-review.json"),FileAccess.WRITE)
		if file!=null:
			file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"baseline":baseline,"final":final,"captures":records},"\t"))
			file.close()
		else:
			expect(false,"Manifest")
	else:
		lab.fiber_lod_menu.select(7)
		lab.fiber_lod_menu.item_selected.emit(7)
		expect(hash(var_to_bytes(lab.backend.fiber_node.mesh.surface_get_arrays(0)))==saved_mesh,"Exact baseline mesh restored")
		expect(preview._optical_curves==source_curves,"Exact original trajectories restored")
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
				var tied_before: Dictionary = lab.backend.fiber_stats.duplicate()
				var tied_doc: Dictionary = lab.identity.groom.to_dictionary()
				var tied_curves: Dictionary = preview._optical_curves.duplicate()
				var pins: Dictionary = preview._clumped_strands.pin_fractions
				lab.fiber_lod_menu.select(10)
				lab.fiber_lod_menu.item_selected.emit(10)
				var tied_final: Dictionary = lab.backend.fiber_stats
				expect(tied_final.get("pin_samples",-1)==tied_before.pin_samples and tied_before.pin_samples>0 and tied_final.get("max_pin_offset_m",-1.0)==0.0,"All tie pins preserved")
				var untouched: bool = true
				for id: int in pins:
					untouched = untouched and preview._optical_curves.get(id)==tied_curves.get(id)
				expect(untouched and lab.identity.groom.to_dictionary()==tied_doc,"Pinned trajectories and tied document unchanged")
	lab.fiber_toggle.button_pressed = false
	lab.queue_free()
	await process_frame
	print("Human groom frontal studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
