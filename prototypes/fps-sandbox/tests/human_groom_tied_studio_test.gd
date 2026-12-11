extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_tied_example.gd")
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
		quit(1)
		return
	Example.open_panel(lab)
	await process_frame
	await process_frame
	var panel: Control = lab.group_panel.tied_panel
	expect(panel.is_visible_in_tree() and not lab.group_panel.group_list.is_visible_in_tree(),"Dedicated tie panel")
	await _check_single(lab,panel)
	expect(Example.install(lab,true),"Install double fixture")
	Example.open_panel(lab,true)
	await process_frame
	await process_frame
	_check_double(lab,panel)
	await _check_layout(lab,panel)
	lab.queue_free()
	await process_frame
	print("Human groom tied studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _check_single(lab: Control, panel: Control) -> void:
	var original: Dictionary = lab.identity.groom.to_dictionary()
	panel.preview_button.pressed.emit()
	expect(lab.tied_tool.preview.changes.size()==9 and lab.tied_tool.rings.size()==1,"Nine-guide ponytail with ring")
	expect(lab.identity.groom.to_dictionary()==original and not panel.apply_button.disabled,"Preview non-destructive")
	if lab.tied_tool.preview.changes.is_empty():
		printerr(panel.feedback.text)
		return
	panel.radius.value = 3.5
	expect(lab.tied_tool.preview.nodes.is_empty() and lab.tied_tool.rings.is_empty() and panel.apply_button.disabled and lab.backend.node.visible,"Parameter edit invalidates preview")
	panel.radius.value = 4
	# Use the actual viewport click path at the proposed center.
	var center: Vector3 = lab.tied_tool._center(lab._gather_data(panel.sections()[0]))
	var world: Vector3 = lab.backend.body.to_global(center)
	lab.preview.view("Back")
	lab.preview.frame(world,0.45)
	await process_frame
	await process_frame
	panel.place_buttons[0].pressed.emit()
	expect(lab.tied_tool.armed_slot==0,"Placement armed")
	var screen: Vector2 = lab.preview.camera.unproject_position(world)
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = screen*lab.preview.container.size/Vector2(lab.preview.viewport.size)
	mouse.pressed = true
	lab._view_input(mouse)
	mouse.pressed = false
	lab._view_input(mouse)
	expect(lab.tied_tool.armed_slot==-1 and lab.tied_tool.targets.has(0),"Viewport click records target")
	if lab.tied_tool.targets.has(0):
		expect(lab.tied_tool.targets[0].distance_to(center)<0.00001,"Click placement matches intended point")
	panel.preview_button.pressed.emit()
	expect(not panel.apply_button.disabled,"Placed target qualifies")
	var candidate: Dictionary = lab.tied_tool.preview.changes.duplicate(true)
	if candidate.is_empty():
		return
	var groups: Dictionary = lab.editor.document.groups()
	panel.apply_button.pressed.emit()
	var committed: Dictionary = lab.identity.groom.to_dictionary()
	expect(committed!=original and lab.editor.document.groups()==groups,"Apply preserves groups")
	for id: int in candidate:
		expect(lab.editor.document.points(id)==candidate[id],"Exact candidate applied")
	expect(lab.tied_tool.rings.size()==1 and lab.tied_tool.preview.changes.is_empty(),"Committed view not pending")
	panel.close_button.pressed.emit()
	expect(lab.tied_tool.rings.is_empty() and lab.identity.groom.to_dictionary()==committed,"Close inspection keeps coiffure")
	lab.undo()
	expect(lab.identity.groom.to_dictionary()==original,"Undo exact")
	lab.redo()
	expect(lab.identity.groom.to_dictionary()==committed,"Redo exact")
	expect(lab.save_groom(),"Save tied geometry")
	lab.undo()
	expect(lab.load_groom() and lab.identity.groom.to_dictionary()==committed,"Reload exact")
	expect(panel.preview_button.disabled and panel.apply_button.disabled,"Reload invalidates selection")


func _check_double(lab: Control, panel: Control) -> void:
	var original: Dictionary = lab.identity.groom.to_dictionary()
	expect(panel.sections().size()==2,"Two distinct groups selected")
	panel.preview_button.pressed.emit()
	expect(lab.tied_tool.preview.changes.size()==6 and lab.tied_tool.rings.size()==2,"Two ties previewed together")
	if lab.tied_tool.preview.changes.is_empty():
		printerr(panel.feedback.text)
	expect(lab.identity.groom.to_dictionary()==original,"Two ties non-destructive")
	var center: Vector3 = lab.tied_tool._center(lab._gather_data(panel.sections()[0]))
	lab.tied_tool.targets[0] = center
	lab.tied_tool.targets[1] = center
	panel.preview_button.pressed.emit()
	expect(lab.tied_tool.preview.changes.is_empty() and lab.tied_tool.rings.is_empty() and panel.apply_button.disabled,"Overlapping tie centers reject both groups")
	expect(lab.identity.groom.to_dictionary()==original and lab.backend.node.visible,"Rejected two-group candidate leaves document and view unchanged")
	lab.tied_tool.targets.clear()
	panel.preview_button.pressed.emit()
	expect(lab.tied_tool.rings.size()==2,"Preview recovers after rejection")
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	expect(lab.tied_tool.rings.is_empty() and panel.apply_button.disabled,"Page switch cancels ties")
	lab.workspace_panel.show_page(Workspace.Page.GROUPS)
	panel.preview_button.pressed.emit()
	lab.group_panel.bundle_button.button_pressed = true
	expect(lab.tied_tool.rings.is_empty() and not panel.is_visible_in_tree() and lab.group_panel.bundle_panel.is_visible_in_tree(),"Tressage mutually exclusive with ties")
	Example.open_panel(lab,true)
	panel.menus[1].select(panel.menus[0].selected)
	panel.menus[1].item_selected.emit(panel.menus[1].selected)
	expect(panel.preview_button.disabled,"Duplicate groups rejected")
	Example.open_panel(lab,true)
	panel.preview_button.pressed.emit()
	if not lab.tied_tool.preview.changes.is_empty():
		panel.apply_button.pressed.emit()
		expect(lab.identity.groom.to_dictionary()!=original,"Two ties applied together")
		lab.undo()
		expect(lab.identity.groom.to_dictionary()==original,"Both ties undone together")


func _check_layout(lab: Control, panel: Control) -> void:
	for resolution: Vector2i in [Vector2i(1152,648),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = resolution
		lab.size = Vector2(resolution)
		await process_frame
		await process_frame
		var scroll: ScrollContainer = lab.workspace_panel.scrolls[Workspace.Page.GROUPS]
		for control: Control in [panel.style_menu,panel.menus[0],panel.menus[1],panel.preview_button,panel.apply_button]:
			expect(control.is_visible_in_tree() and scroll.get_global_rect().encloses(control.get_global_rect()),"Primary tie controls visible at %s: %s"%[resolution,control.name])
