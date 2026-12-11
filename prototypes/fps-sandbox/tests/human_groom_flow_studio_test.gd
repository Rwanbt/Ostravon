extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_tied_example.gd")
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
	_check_flow(lab)
	await _check_layout(lab)
	_check_attachment(lab)
	lab.queue_free()
	await process_frame
	print("Human groom flow studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _enable_reference(lab: Control) -> void:
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = false
	lab.fiber_count_menu.select(0)
	lab.fiber_toggle.button_pressed = true

func _check_flow(lab: Control) -> void:
	var original: Dictionary = lab.identity.groom.to_dictionary()
	_enable_reference(lab)
	var baseline: Dictionary = lab.backend.fiber_stats.duplicate(true)
	if not expect(lab.backend.fiber_node.visible and baseline.get("fibers",0)==3072,"Individual reference"):
		return
	var reference: Array = lab.backend.fiber_node.mesh.surface_get_arrays(0)
	lab.flow_toggle.button_pressed = true
	var stats: Dictionary = lab.backend.fiber_stats
	if not expect(lab.backend.fiber_node.visible and stats.get("flow_blended",0)>0,"Continuous flow applies"):
		return
	expect(stats.fibers==baseline.fibers and stats.surface_omitted==baseline.surface_omitted,"Flow keeps strand count")
	expect(stats.vertices==baseline.vertices and stats.triangles==baseline.triangles,"Flow keeps topology on uniform reference")
	expect(lab.backend.fiber_node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]!=reference[Mesh.ARRAY_VERTEX],"Flow changes actual geometry")
	expect(lab.identity.groom.to_dictionary()==original,"Flow does not change authoring")
	print("FLOW STUDIO FULL ",stats)
	lab.flow_strength_menu.select(1)
	lab.flow_strength_menu.item_selected.emit(1)
	expect(is_equal_approx(lab.backend.fiber_stats.get("flow_strength",0.0),0.5),"Strength control")
	expect(lab.backend.fiber_stats.get("flow_weights_ms",INF)<20.0,"Cached neutral weights reused")
	var mesh: Mesh = lab.backend.fiber_node.mesh
	lab.hair_panel.enabled.button_pressed = true
	expect(lab.backend.fiber_node.mesh==mesh,"Material only")
	expect(not lab.backend.set_fiber_preview(true,4,1.0,{},false,1.0),"Reject flow without individual roots")
	expect(lab.backend.fiber_node.mesh==mesh,"Invalid option atomic")
	lab.flow_toggle.button_pressed = false
	expect(lab.backend.fiber_node.mesh.surface_get_arrays(0)==reference,"Disable restores exact reference mesh")
	expect(lab.identity.groom.to_dictionary()==original,"Reference document unchanged")

func _check_layout(lab: Control) -> void:
	for resolution: Vector2i in [Vector2i(1152,648),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = resolution
		lab.size = Vector2(resolution)
		await process_frame
		await process_frame
		var scroll: ScrollContainer = lab.workspace_panel.scrolls[Workspace.Page.RENDER]
		for control: Control in [lab.flow_toggle,lab.flow_strength_menu,lab.fiber_count_menu,lab.hair_panel.enabled]:
			expect(control.is_visible_in_tree() and scroll.get_global_rect().encloses(control.get_global_rect()),"Primary flow controls visible at %s: %s"%[resolution,control.name])
	lab.anatomical_toggle.button_pressed = false
	expect(not lab.flow_row.visible,"Flow hidden outside independent roots")
	lab.fiber_toggle.button_pressed = false

func _check_attachment(lab: Control) -> void:
	if not expect(Example.install(lab),"Install nine guide tie"):
		return
	Example.open_panel(lab)
	var tied: Control = lab.group_panel.tied_panel
	tied.preview_button.pressed.emit()
	if not expect(lab.tied_tool.draft_records.size()==1,"Tie draft"):
		return
	tied.apply_button.pressed.emit()
	tied.close_button.pressed.emit()
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	_enable_reference(lab)
	var original: Dictionary = lab.identity.groom.to_dictionary()
	var baseline: Dictionary = lab.backend.fiber_stats.duplicate(true)
	if not expect(baseline.get("surface_attached",0)>0,"Attached reference"):
		return
	var prepared: Dictionary = lab.backend._prepare_volume_curves()
	var labels: Dictionary = lab.backend._flow_labels(prepared.curves)
	var distinct: Dictionary = {}
	for id: int in prepared.pin_fractions:
		distinct[labels[id]] = true
	expect(distinct.size()==prepared.pin_fractions.size(),"Pinned roots protected individually")
	lab.flow_toggle.button_pressed = true
	var stats: Dictionary = lab.backend.fiber_stats
	expect(lab.backend.fiber_node.visible and stats.get("surface_attached",0)==baseline.surface_attached,"Attached count preserved")
	expect(stats.get("surface_pin_error_m",INF)==baseline.surface_pin_error_m,"Pin residual unchanged")
	expect(lab.backend.accessory_preview.fit_status[0].valid and lab.backend.accessory_preview.nodes[0].visible,"Accessory visible and valid")
	expect(lab.identity.groom.to_dictionary()==original,"Attachment document unchanged")
	print("FLOW STUDIO TIED ",stats)
	lab.fiber_toggle.button_pressed = false
