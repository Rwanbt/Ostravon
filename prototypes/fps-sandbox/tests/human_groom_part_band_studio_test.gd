extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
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
	var lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not expect(lab.ready_for_review,"Studio ready"):
		_finish(lab)
		return
	lab.workspace_panel.show_page(Workspace.Page.START)
	lab.groom_start_menu.select(1)
	lab.groom_start_menu.item_selected.emit(1)
	lab.groom_guide_density.select(1)
	lab.profile_menu.select(2)
	lab.profile_menu.item_selected.emit(2)
	lab.length_slider.value = 0.28
	if not expect(lab.generate_groom(),"Long wavy reference"):
		_finish(lab)
		return
	var before: Dictionary = lab.identity.groom.to_dictionary()
	lab.groom_part_position.value = -30.0
	lab.groom_part_strength.value = 80.0
	expect(lab.groom_part_position.is_visible_in_tree() and lab.groom_part_strength.editable,"Part controls visible for supported texture")
	expect(lab.identity.groom.to_dictionary()==before,"Part settings do not mutate authored guides")
	if not expect(lab.generate_groom(),"Explicit part generation with legacy flow zero"):
		_finish(lab)
		return
	var after: Dictionary = lab.identity.groom.to_dictionary()
	expect(after!=before and lab.editor.document.count()==192,"Part changes curves at fixed guide budget")
	lab.groom_part_crown_preserve.value = 100.0
	expect(lab.identity.groom.to_dictionary()==after,"Crown protection changes only next generation")
	expect(lab.generate_groom() and lab.identity.groom.to_dictionary()!=after,"Regional part generates distinct guides")
	lab.groom_part_crown_preserve.value = 0.0
	expect(lab.generate_groom() and lab.identity.groom.to_dictionary()==after,"Zero protection restores prior part exactly")
	expect(lab.save_groom(),"Save authored part curves")
	lab.groom_part_strength.value = 0.0
	expect(lab.generate_groom() and lab.identity.groom.to_dictionary()==before,"Zero part restores historical curves")
	expect(lab.load_groom() and lab.identity.groom.to_dictionary()==after,"Load authored part curves exactly")
	lab.profile_menu.select(9)
	lab.profile_menu.item_selected.emit(9)
	expect(not lab.groom_part_strength.editable and not lab.groom_part_position.editable,"Part controls disabled for 4C")
	lab.profile_menu.select(2)
	lab.profile_menu.item_selected.emit(2)
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = true
	lab.hairline_density_menu.select(2)
	lab.hairline_taper_menu.select(2)
	lab.fiber_count_menu.select(0)
	lab.fiber_width_menu.select(0)
	lab.fiber_lod_menu.select(11)
	lab.fiber_toggle.button_pressed = true
	var backend = lab.backend
	var original: Dictionary = backend.fiber_stats.duplicate(true)
	var token: int = backend._ribbon_source_token
	var reference: Dictionary = backend._scalp_preview.source_data(token).duplicate(true)
	if not expect(original.get("fibers",0)==3072 and original.get("surface_front_band_bias",-1.0)==0.0 and not reference.is_empty(),"Direct GPU baseline"):
		_finish(lab)
		return
	expect(lab.front_band_menu.is_visible_in_tree(),"Targeted redistribution control visible")
	lab.front_band_menu.select(2)
	lab.front_band_menu.item_selected.emit(2)
	var changed: Dictionary = backend.fiber_stats.duplicate(true)
	var next_token: int = backend._ribbon_source_token
	var candidate: Dictionary = backend._scalp_preview.source_data(next_token)
	expect(changed.get("surface_front_band_bias",0.0)==1.0 and changed.get("surface_front_band_count",0)>original.get("surface_front_band_count",0),"Target band increases root allocation")
	expect(changed.get("fibers",0)==3072 and changed.get("surface_omitted",-1)==0 and candidate.get("radius",0.0)==reference.radius and candidate.get("visual_scale",0.0)==reference.visual_scale,"Fixed count and nominal calibre")
	expect(next_token!=token and backend._scalp_preview.source_data(token).is_empty() and candidate.get("root_positions")==backend._scalp_preview.source_data(next_token).root_positions and candidate.root_positions!=reference.root_positions,"New sampling, old source invalidated")
	expect(lab.identity.groom.to_dictionary()==after,"Render redistribution does not mutate document")
	var node: Node3D = backend._ribbon_node
	lab.front_band_menu.item_selected.emit(2)
	expect(backend._ribbon_node==node and backend._ribbon_source_token==next_token and backend.fiber_stats.get("surface_sample_cache_hit",false),"Warm identical band reuses source and renderer")
	lab.front_band_menu.select(0)
	lab.front_band_menu.item_selected.emit(0)
	expect(backend._scalp_preview.source_data(backend._ribbon_source_token)==reference,"Zero band restores exact geometry and bindings")
	var base_token: int = backend._ribbon_source_token
	lab.hairline_irregularity_menu.select(2)
	lab.hairline_irregularity_menu.item_selected.emit(2)
	var irregular_token: int = backend._ribbon_source_token
	var irregular: Dictionary = backend._scalp_preview.source_data(irregular_token)
	expect(backend.fiber_stats.get("surface_hairline_irregularity",0.0)==1.0 and irregular_token!=base_token and not irregular.is_empty(),"Irregularity changes sampling and source token")
	expect(irregular.get("radius")==reference.radius and irregular.get("visual_scale")==reference.visual_scale and irregular.curves.size()==reference.curves.size() and irregular.root_positions!=reference.root_positions,"Same nominal calibre/count, new neutral sampling")
	expect(lab.identity.groom.to_dictionary()==after,"Irregularity leaves authored curves unchanged")
	var irregular_node: Node3D = backend._ribbon_node
	lab.hairline_irregularity_menu.item_selected.emit(2)
	expect(backend._ribbon_node==irregular_node and backend._ribbon_source_token==irregular_token and backend.fiber_stats.get("surface_sample_cache_hit",false),"Warm irregular source reused")
	lab.hairline_irregularity_menu.select(0)
	lab.hairline_irregularity_menu.item_selected.emit(0)
	expect(backend._scalp_preview.source_data(backend._ribbon_source_token)==reference,"Zero irregularity restores exact reference")
	expect(not backend.set_fiber_preview(true,4,1.0,{},false,0,0,0,0,0.006,0,0,0,0,1.0),"Irregularity rejected outside anatomical mode")
	expect(not backend.set_fiber_preview(true,4,1.0,{},true,0,0,0,0,0.006,0,0,0,0,NAN),"Invalid irregularity rejected")
	expect(not backend.set_fiber_preview(true,4,1.0,{},false,0,0,0,0,0.006,0,0,0,1.0),"Reject targeted distribution outside anatomical mode")
	expect(not backend.set_fiber_preview(true,4,1.0,{},true,0,0,0,0,0.006,0,0,0,NAN),"Reject invalid target bias")
	print("TARGET BAND ",JSON.stringify({"baseline":original.get("surface_front_band_count",0),"target":changed.get("surface_front_band_count",0)}))
	_finish(lab)

func _finish(lab: Node) -> void:
	if is_instance_valid(lab):
		lab.free()
	print("Human groom part and band Studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
