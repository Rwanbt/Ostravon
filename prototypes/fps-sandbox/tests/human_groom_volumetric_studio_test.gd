extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_tied_example.gd")
const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition


func _run() -> void:
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		quit(1)
		return
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	_check_volume(lab)
	await _check_layout(lab)
	_check_attachment(lab)
	lab.queue_free()
	await process_frame
	print("Human groom volumetric studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _check_volume(lab: Control) -> void:
	var original: Dictionary = lab.identity.groom.to_dictionary()
	lab.fiber_toggle.button_pressed = true
	expect(lab.backend.fiber_stats.get("fibers",0)==3072,"Legacy preview preserved")
	lab.volume_toggle.button_pressed = true
	var stats: Dictionary = lab.backend.fiber_stats
	if not expect(lab.backend.fiber_node.visible and stats.get("fibers",0)==12288,"16 fibres on 768 roots"):
		return
	expect(stats.vertices<=Volume.DEFAULT_VERTICES and stats.skipped_roots==0,"Budget and complete root coverage")
	expect(lab.identity.groom.to_dictionary()==original,"Preview nonpersistent")
	print("Volumetric studio 16: ",stats)
	var mesh: Mesh = lab.backend.fiber_node.mesh
	var selection: Array[int] = [0]
	lab.backend.set_selection(selection)
	expect(lab.backend.fiber_node.mesh==mesh,"Selection does not rebuild volume")
	lab.backend.set_fiber_color(Color("#654321"))
	expect(lab.backend.fiber_node.mesh==mesh,"Color does not rebuild volume")
	lab.volume_spread.value = 6.0
	expect(lab.backend.fiber_node.mesh==mesh,"Pending volume settings do not rebuild before confirmation")
	lab._toggle_fibers(true)
	expect(lab.backend.fiber_node.mesh!=mesh and lab.backend.fiber_stats.fibers==12288,"Explicit volume recalculation")
	lab.backend.suspend_blend_preview(true)
	expect(not lab.backend.fiber_node.visible,"Volume suspended during editing")
	lab.backend.suspend_blend_preview(false)
	expect(lab.backend.fiber_node.visible,"Volume restored after editing")
	lab.fiber_count_menu.select(4)
	lab._toggle_fibers(true)
	stats = lab.backend.fiber_stats
	expect(stats.get("fibers",0)==24576 and stats.vertices<=Volume.DEFAULT_VERTICES,"32 fibres on 768 roots within budget")
	print("Volumetric studio 32: ",stats)
	lab.sim_count.select(0)
	lab.sim_toggle.button_pressed = true
	expect(lab.backend.simulating() and not lab.backend.fiber_node.visible,"No unqualified simulated dense fibres")
	lab.sim_toggle.button_pressed = false
	expect(lab.backend.fiber_node.visible and lab.backend.fiber_stats.fibers==24576,"Rest preview restored after simulation")
	lab.volume_toggle.button_pressed = false
	expect(lab.backend.fiber_stats.get("fibers",0)==3072,"Switch back to legacy preview")
	expect(lab.identity.groom.to_dictionary()==original,"Render modes do not modify authored document")
	lab.fiber_toggle.button_pressed = false


func _check_layout(lab: Control) -> void:
	lab.volume_toggle.button_pressed = true
	lab.fiber_toggle.button_pressed = true
	for resolution: Vector2i in [Vector2i(1152,648),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = resolution
		lab.size = Vector2(resolution)
		await process_frame
		await process_frame
		var scroll: ScrollContainer = lab.workspace_panel.scrolls[Workspace.Page.RENDER]
		for control: Control in [lab.fiber_toggle,lab.volume_toggle,lab.fiber_count_menu,lab.volume_spread,lab.volume_clump,lab.volume_variation]:
			expect(control.is_visible_in_tree() and scroll.get_global_rect().encloses(control.get_global_rect()),"Primary volume control visible at %s: %s"%[resolution,control.name])
	lab.fiber_toggle.button_pressed = false


func _check_attachment(lab: Control) -> void:
	if not expect(Example.install(lab),"Install nine guide ponytail fixture"):
		return
	Example.open_panel(lab)
	var tied: Control = lab.group_panel.tied_panel
	tied.preview_button.pressed.emit()
	if not expect(lab.tied_tool.draft_records.size()==1,"Author tie candidate"):
		return
	tied.apply_button.pressed.emit()
	tied.close_button.pressed.emit()
	var original: Dictionary = lab.identity.groom.to_dictionary()
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	lab.volume_toggle.button_pressed = true
	lab.fiber_count_menu.select(2)
	lab.fiber_toggle.button_pressed = true
	if not expect(lab.backend.fiber_node.visible,"Volume on tied coiffure"):
		return
	var stats: Dictionary = lab.backend.fiber_stats
	print("Volumetric tied studio: ",stats)
	expect(stats.get("attached_corrected",0)>0,"At least one child follows accessory")
	expect(stats.get("attached_omitted",-1)>=0,"Explicit omitted children count")
	expect(stats.get("max_pin_offset_m",INF)<=0.000002,"Generated centreline offsets vanish at pins")
	expect(lab.backend.accessory_preview.fit_status[0].valid and lab.backend.accessory_preview.nodes[0].visible,"Persistent accessory still visible")
	expect(lab.identity.groom.to_dictionary()==original,"Volume correction never modifies coiffure")
	lab.blend_toggle.button_pressed = true
	expect(lab.backend.fiber_node.visible and lab.backend.fiber_stats.get("attached_corrected",0)>0,"Attachment-aware blended volume")
	expect(lab.identity.groom.to_dictionary()==original,"Blending remains nonpersistent")
	lab.fiber_toggle.button_pressed = false
