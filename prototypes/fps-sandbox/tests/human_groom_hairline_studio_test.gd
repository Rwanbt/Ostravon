extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_tied_example.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void:
	_run.call_deferred()
func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok
func _run() -> void:
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not expect(lab.ready_for_review,"Studio ready"):
		quit(1)
		return
	lab.workspace_panel.show_page(Workspace.Page.START)
	lab.groom_start_menu.select(1)
	lab.groom_start_menu.item_selected.emit(1)
	expect(lab.groom_hairline_flow.is_visible_in_tree(),"Regional flow control visible in anatomical mode")
	lab.groom_guide_density.select(1)
	if not expect(lab.generate_groom(),"Generate anatomical reference"):
		quit(1)
		return
	var before: Dictionary = lab.identity.groom.to_dictionary()
	lab.groom_hairline_flow.value = 50.0
	expect(lab.identity.groom.to_dictionary()==before,"Settings do not mutate authored guides")
	if not expect(lab.generate_groom(),"Generate regional flow"):
		quit(1)
		return
	var after: Dictionary = lab.identity.groom.to_dictionary()
	expect(before!=after and lab.editor.document.count()==192,"Authored geometry changed, same guide budget")
	expect(lab.save_groom(),"Save")
	lab.groom_hairline_flow.value = 0.0
	expect(lab.generate_groom() and lab.identity.groom.to_dictionary()==before,"Zero option restores reference")
	expect(lab.load_groom() and lab.identity.groom.to_dictionary()==after,"Load actual regional geometry")
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = true
	lab.fiber_count_menu.select(0)
	lab.fiber_width_menu.select(0)
	lab.fiber_toggle.button_pressed = true
	var baseline: Dictionary = lab.backend.fiber_stats.duplicate(true)
	if not expect(baseline.get("surface_samples",0)==3072 and lab.backend.fiber_node.visible,"Independent preview"):
		quit(1)
		return
	expect(lab.hairline_render_row.is_visible_in_tree(),"Render options visible in individual roots mode")
	var mesh: Mesh = lab.backend.fiber_node.mesh
	lab.hairline_density_menu.select(2)
	lab.hairline_density_menu.item_selected.emit(2)
	var density: Dictionary = lab.backend.fiber_stats.duplicate(true)
	expect(density.get("surface_density_bias",-1.0)==1.0 and density.get("surface_anterior_samples",0)>baseline.surface_anterior_samples,"Density changes allocation")
	expect(density.fibers==baseline.fibers and density.vertices==baseline.vertices and density.surface_omitted==0,"Same budget without omissions")
	expect(lab.backend.fiber_node.mesh!=mesh,"Density rebuild invalidates old mesh")
	var bound_triangles: PackedInt32Array = lab.backend._scalp_preview.sampler.triangles.duplicate()
	lab.hairline_taper_menu.select(2)
	lab.hairline_taper_menu.item_selected.emit(2)
	var taper: Dictionary = lab.backend.fiber_stats.duplicate(true)
	expect(taper.get("surface_regional_taper",-1.0)==1.0 and taper.surface_anterior_samples==density.surface_anterior_samples,"Taper separate from sampling")
	expect(lab.backend._scalp_preview.sampler.triangles==bound_triangles,"Taper keeps sample bindings")
	expect(lab.identity.groom.to_dictionary()==after,"Render controls do not modify authored document")
	expect(not lab.backend.set_fiber_preview(true,4,1.0,{},false,0.0,1.0,0.0),"Reject regional options outside anatomical preview")
	lab.hairline_density_menu.select(0)
	lab.hairline_density_menu.item_selected.emit(0)
	lab.hairline_taper_menu.select(0)
	lab.hairline_taper_menu.item_selected.emit(0)
	expect(lab.backend.fiber_stats.surface_anterior_samples==baseline.surface_anterior_samples,"Return to initial sampling")
	lab.anatomical_toggle.button_pressed = false
	expect(not lab.hairline_render_row.visible,"Regional options hidden for bundles")
	lab.fiber_toggle.button_pressed = false
	if expect(Example.install(lab),"Install nine-guide attached fixture"):
		Example.open_panel(lab)
		lab.group_panel.tied_panel.preview_button.pressed.emit()
		lab.group_panel.tied_panel.apply_button.pressed.emit()
		lab.group_panel.tied_panel.close_button.pressed.emit()
		var attached: Dictionary = lab.identity.groom.to_dictionary()
		lab.workspace_panel.show_page(Workspace.Page.RENDER)
		lab.anatomical_toggle.button_pressed = true
		lab.hairline_density_menu.select(2)
		lab.hairline_taper_menu.select(2)
		lab.fiber_count_menu.select(0)
		lab.fiber_toggle.button_pressed = true
		var stats: Dictionary = lab.backend.fiber_stats
		print("REGIONAL TIED ",stats)
		expect(lab.backend.fiber_node.visible and stats.get("surface_attached",0)>0,"Attached children retained")
		expect(stats.get("surface_pin_error_m",INF)<=0.000002 and lab.backend.accessory_preview.fit_status[0].valid,"Attachment residual bounded")
		expect(lab.identity.groom.to_dictionary()==attached,"Attached document unchanged")
	lab.fiber_toggle.button_pressed = false
	lab.queue_free()
	await process_frame
	print("Human groom hairline studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
