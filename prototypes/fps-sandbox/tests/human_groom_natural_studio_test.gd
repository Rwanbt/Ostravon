extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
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
	var reference: Dictionary = lab.identity.groom.to_dictionary()
	expect(lab.editor.document.count()==96 and not lab.groom_density_row.visible,"Legacy default unchanged")
	lab.workspace_panel.show_page(Workspace.Page.START)
	lab.groom_start_menu.select(1)
	lab.groom_start_menu.item_selected.emit(1)
	expect(lab.groom_density_row.visible and lab.identity.groom.to_dictionary()==reference,"Choosing recipe does not edit document")
	lab.groom_guide_density.select(0)
	if not expect(lab.generate_groom(),"Generate anatomical 96"):
		printerr(lab.status.text)
		quit(1)
		return
	var natural: Dictionary = lab.identity.groom.to_dictionary()
	expect(natural!=reference and lab.editor.document.count()==96,"Natural 96 changes actual guide geometry")
	var first: Dictionary = {}
	for id: int in lab.editor.document.ids():
		first[id] = lab.editor.document.points(id)
	lab.groom_guide_density.select(1)
	if not expect(lab.generate_groom(),"Generate anatomical 192"):
		quit(1)
		return
	expect(lab.editor.document.count()==192,"192 authored")
	for id: int in first:
		expect(lab.editor.document.points(id)==first[id],"Existing root shape independent of subset")
	var natural192: Dictionary = lab.identity.groom.to_dictionary()
	lab.groom_front_lift.value = 20.0
	expect(lab.identity.groom.to_dictionary()==natural192,"Generation settings do not mutate authored curves")
	expect(lab.generate_groom() and lab.identity.groom.to_dictionary()!=natural192,"Front lift changes authored geometry")
	lab.groom_front_lift.value = 10.0
	expect(lab.generate_groom() and lab.identity.groom.to_dictionary()==natural192,"Restore default lift deterministically")
	lab.groom_sweep.value = -55.0
	expect(lab.generate_groom() and lab.identity.groom.to_dictionary()!=natural192,"Sweep control changes geometry")
	lab.groom_sweep.value = 55.0
	lab.groom_crown_swirl.value = -45.0
	expect(lab.generate_groom() and lab.identity.groom.to_dictionary()!=natural192,"Crown swirl control changes geometry")
	lab.groom_crown_swirl.value = 45.0
	expect(lab.generate_groom() and lab.identity.groom.to_dictionary()==natural192,"Restore all defaults")
	expect(lab.save_groom(),"Save generated curves")
	lab.groom_guide_density.select(2)
	expect(lab.generate_groom() and lab.editor.document.count()==384,"384 authored")
	lab.groom_guide_density.select(3)
	expect(lab.generate_groom() and lab.editor.document.count()==768,"768 authored")
	expect(lab.load_groom() and lab.identity.groom.to_dictionary()==natural192,"Load authored natural curves exactly")
	lab.profile_menu.select(9)
	lab.length_slider.value = 0.4
	expect(not lab.generate_groom() and lab.identity.groom.to_dictionary()==natural192,"Tight profile resolution refusal is atomic")
	lab.profile_menu.select(0)
	lab.length_slider.value = 0.12
	lab.groom_guide_density.select(1)
	expect(lab.generate_groom() and lab.identity.groom.to_dictionary()==natural192,"Deterministic regeneration")
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = true
	lab.fiber_count_menu.select(0)
	lab.fiber_width_menu.select(0)
	lab.fiber_toggle.button_pressed = true
	var stats: Dictionary = lab.backend.fiber_stats
	expect(lab.backend.fiber_node.visible and stats.get("fibers",0)==3072 and stats.get("surface_omitted",-1)==0,"Natural groom with independent continuous fibers")
	expect(lab.identity.groom.to_dictionary()==natural192,"Rendering does not mutate document")
	print("NATURAL STUDIO ",stats)
	lab.fiber_toggle.button_pressed = false
	lab.workspace_panel.show_page(Workspace.Page.START)
	for resolution: Vector2i in [Vector2i(1152,648),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = resolution
		lab.size = Vector2(resolution)
		await process_frame
		await process_frame
		var scroll: ScrollContainer = lab.workspace_panel.scrolls[Workspace.Page.START]
		for control: Control in [lab.profile_menu,lab.groom_start_menu,lab.groom_guide_density,lab.groom_front_lift,lab.groom_sweep,lab.groom_crown_swirl,lab.length_slider]:
			expect(control.is_visible_in_tree() and scroll.get_global_rect().encloses(control.get_global_rect()),"Primary controls at %s: %s"%[resolution,control.name])
	lab.groom_start_menu.select(0)
	lab.groom_start_menu.item_selected.emit(0)
	expect(not lab.groom_density_row.visible,"Reference hides density")
	expect(lab.generate_groom() and lab.identity.groom.to_dictionary()==reference,"Reference generation exact")
	lab.queue_free()
	await process_frame
	print("Human groom natural studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
