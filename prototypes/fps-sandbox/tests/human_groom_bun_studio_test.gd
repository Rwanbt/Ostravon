extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_bun_example.gd")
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
	expect(panel.is_bun() and panel.sections().size()==1,"Chignon selects exactly one group")
	expect(panel.coil_settings.is_visible_in_tree() and panel.clockwise.is_visible_in_tree(),"Bun controls visible")
	_check_preview(lab,panel)
	await _check_layout(lab,panel)
	lab.queue_free()
	await process_frame
	print("Human groom bun studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _check_preview(lab: Control, panel: Control) -> void:
	var original: Dictionary = lab.identity.groom.to_dictionary()
	panel.preview_button.pressed.emit()
	expect(lab.tied_tool.preview.changes.size()==Example.IDS.size() and lab.tied_tool.rings.size()==1,"Bun candidate and ring")
	expect(not panel.apply_button.disabled and lab.identity.groom.to_dictionary()==original,"Non-destructive bun candidate")
	if lab.tied_tool.preview.changes.is_empty():
		printerr(panel.feedback.text)
		return
	var clockwise: Dictionary = lab.tied_tool.preview.changes.duplicate(true)
	panel.clockwise.button_pressed = false
	expect(lab.tied_tool.preview.nodes.is_empty() and panel.apply_button.disabled and lab.backend.node.visible,"Changing direction invalidates preview")
	panel.preview_button.pressed.emit()
	expect(not panel.apply_button.disabled and not lab.tied_tool.preview.changes.is_empty(),"Counterclockwise qualifies")
	expect(lab.tied_tool.preview.changes!=clockwise,"Direction reverses actual geometry")
	panel.bun_radius.value = panel.bun_radius.max_value
	panel.bun_turns.value = panel.bun_turns.max_value
	panel.preview_button.pressed.emit()
	expect(panel.apply_button.disabled and lab.tied_tool.preview.changes.is_empty(),"Insufficient length rejects large winding")
	expect(lab.identity.groom.to_dictionary()==original and lab.backend.node.visible,"Rejection is atomic")
	Example.open_panel(lab)
	panel.preview_button.pressed.emit()
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	expect(lab.tied_tool.preview.nodes.is_empty() and lab.tied_tool.rings.is_empty(),"Page change clears bun preview")
	lab.workspace_panel.show_page(Workspace.Page.GROUPS)
	panel.preview_button.pressed.emit()
	var candidate: Dictionary = lab.tied_tool.preview.changes.duplicate(true)
	expect(candidate.size()==Example.IDS.size(),"Restored valid candidate")
	if candidate.is_empty():
		return
	var groups: Dictionary = lab.editor.document.groups()
	panel.apply_button.pressed.emit()
	var committed: Dictionary = lab.identity.groom.to_dictionary()
	expect(committed!=original and lab.editor.document.groups()==groups,"Apply preserves groups")
	for id: int in candidate:
		expect(lab.editor.document.points(id)==candidate[id],"Exact guide committed")
	expect(panel.apply_button.disabled and lab.tied_tool.preview.changes.is_empty(),"Committed view not pending")
	panel.close_button.pressed.emit()
	expect(lab.tied_tool.rings.is_empty() and lab.identity.groom.to_dictionary()==committed,"Closing inspection preserves bun")
	lab.undo()
	expect(lab.identity.groom.to_dictionary()==original,"Undo exact")
	lab.redo()
	expect(lab.identity.groom.to_dictionary()==committed,"Redo exact")
	expect(lab.save_groom(),"Save bun geometry")
	lab.undo()
	expect(lab.load_groom() and lab.identity.groom.to_dictionary()==committed,"Reload exact")
	expect(panel.preview_button.disabled and panel.apply_button.disabled,"Reload invalidates selection")
	Example.open_panel(lab)
	panel.style_menu.select(0)
	panel.style_menu.item_selected.emit(0)
	expect(not panel.coil_settings.visible and not panel.clockwise.visible and panel.sections().size()==1,"Ponytail preserves original controls")
	Example.open_panel(lab)


func _check_layout(lab: Control, panel: Control) -> void:
	for resolution: Vector2i in [Vector2i(1152,648),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = resolution
		lab.size = Vector2(resolution)
		await process_frame
		await process_frame
		var scroll: ScrollContainer = lab.workspace_panel.scrolls[Workspace.Page.GROUPS]
		for control: Control in [panel.style_menu,panel.menus[0],panel.bun_radius,panel.bun_turns,panel.clockwise,panel.preview_button,panel.apply_button]:
			expect(control.is_visible_in_tree() and scroll.get_global_rect().encloses(control.get_global_rect()),"Primary bun control visible at %s: %s"%[resolution,control.name])
