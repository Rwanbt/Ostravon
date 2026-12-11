extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_bundle_example.gd")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)


func _run() -> void:
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review or not Example.install(lab):
		printerr("Invalid anatomical example")
		quit(1)
		return
	Example.open_panel(lab)
	await process_frame
	await process_frame
	var panel: Control = lab.group_panel.bundle_panel
	expect(panel.is_visible_in_tree() and not lab.group_panel.group_list.is_visible_in_tree(),"Dedicated three-lock panel")
	expect(panel.bundles().size()==3 and not panel.preview_button.disabled and panel.apply_button.disabled,"Three groups selected through menus")
	_check_preview(lab,panel)
	_check_history(lab,panel)
	await _check_layout(lab,panel)
	lab.queue_free()
	await process_frame
	print("Human groom bundle studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _check_preview(lab: Control, panel: Control) -> void:
	var original: Dictionary = lab.identity.groom.to_dictionary()
	panel.preview_button.pressed.emit()
	expect(lab.bundle_preview.nodes.size()==3 and lab.bundle_preview.changes.size()==12,"Twelve authored curves previewed in three visible bundles")
	expect(lab.identity.groom.to_dictionary()==original and not panel.apply_button.disabled,"Candidate does not mutate document")
	expect(not lab.backend.node.visible,"Original guides hidden only for isolated preview")
	for node: MeshInstance3D in lab.bundle_preview.nodes:
		expect(node.visible and node.mesh.get_surface_count()==1,"Renderable bundle geometry")
	lab._start_stroke(Vector2(100,100))
	expect(not lab.brush.active and lab.identity.groom.to_dictionary()==original,"Preview workspace blocks incidental sculpt")
	panel.turns.value = 2
	expect(lab.bundle_preview.nodes.is_empty() and panel.apply_button.disabled and lab.backend.node.visible,"Changing parameters revokes candidate and restores scene")
	expect(lab.identity.groom.to_dictionary()==original,"Changing preview parameters preserves document")
	panel.turns.value = Example.TURNS
	panel.preview_button.pressed.emit()
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	expect(lab.bundle_preview.nodes.is_empty() and panel.apply_button.disabled and lab.backend.node.visible,"Workspace change cancels preview")
	lab.workspace_panel.show_page(Workspace.Page.GROUPS)
	panel.preview_button.pressed.emit()
	lab.group_panel.bundle_button.button_pressed = false
	expect(lab.bundle_preview.nodes.is_empty() and panel.apply_button.disabled and lab.group_panel.group_list.is_visible_in_tree(),"Return cancels preview and restores group list")
	lab.group_panel.bundle_button.button_pressed = true
	# Duplicate choices must disable the action, not silently braid the same lock.
	panel.menus[1].select(panel.menus[0].selected)
	panel.menus[1].item_selected.emit(panel.menus[1].selected)
	expect(panel.preview_button.disabled and panel.bundles().is_empty(),"Reject duplicate group choice")
	Example.open_panel(lab)
	expect(not panel.preview_button.disabled,"Restore valid three-group selection")


func _check_history(lab: Control, panel: Control) -> void:
	var document: RefCounted = lab.identity.groom.curves
	var original: Dictionary = lab.identity.groom.to_dictionary()
	var groups: Dictionary = document.groups()
	var untouched: PackedVector3Array = document.points(0)
	panel.preview_button.pressed.emit()
	var candidate: Dictionary = lab.bundle_preview.changes.duplicate(true)
	expect(candidate.size()==12 and not panel.apply_button.disabled,"Qualified candidate ready")
	if candidate.is_empty():
		return
	panel.apply_button.pressed.emit()
	var braided: Dictionary = lab.identity.groom.to_dictionary()
	expect(braided!=original and document.groups()==groups and document.points(0)==untouched,"Apply edits only selected guides, preserves groups")
	for id: int in candidate:
		expect(document.points(id)==candidate[id],"Exact candidate committed")
	expect(lab.bundle_preview.changes.is_empty() and lab.bundle_preview.nodes.size()==3 and panel.apply_button.disabled,"Committed inspection is not an unapplied candidate")
	expect(panel.close_preview_button.text=="Afficher toute la coiffure" and not panel.close_preview_button.disabled,"Inspection provides clear close action")
	panel.close_preview_button.pressed.emit()
	expect(lab.bundle_preview.nodes.is_empty() and lab.backend.node.visible and lab.identity.groom.to_dictionary()==braided,"Closing committed inspection keeps the braid")
	lab.undo()
	expect(lab.identity.groom.to_dictionary()==original and lab.bundle_preview.nodes.is_empty() and lab.backend.node.visible,"Undo restores original document and clears inspection")
	lab.redo()
	expect(lab.identity.groom.to_dictionary()==braided,"Redo exact")
	expect(lab.save_groom(),"Save braided document")
	lab.undo()
	expect(lab.load_groom() and lab.identity.groom.to_dictionary()==braided,"Load exact braided guides and groups")
	expect(panel.preview_button.disabled and panel.apply_button.disabled,"Loading a document invalidates draft group assignments")


func _check_layout(lab: Control, panel: Control) -> void:
	for resolution: Vector2i in [Vector2i(1152,648),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = resolution
		lab.size = Vector2(resolution)
		await process_frame
		await process_frame
		var scroll: ScrollContainer = lab.workspace_panel.scrolls[Workspace.Page.GROUPS]
		for control: Control in [panel.menus[0],panel.menus[1],panel.menus[2],panel.preview_button,panel.apply_button,panel.close_preview_button]:
			expect(control.is_visible_in_tree() and scroll.get_global_rect().encloses(control.get_global_rect()),"Primary braid action visible at %s"%resolution)
