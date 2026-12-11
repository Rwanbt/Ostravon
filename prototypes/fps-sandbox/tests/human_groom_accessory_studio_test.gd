extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_tied_example.gd")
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
	if not lab.ready_for_review or not Example.install(lab):
		quit(1)
		return
	Example.open_panel(lab)
	var tied: Control = lab.group_panel.tied_panel
	var original: Dictionary = lab.identity.groom.to_dictionary()
	tied.accessory_kind.select(1)
	tied.accessory_kind.item_selected.emit(1)
	tied.accessory_color.color = Color("#d6a5ff")
	tied.accessory_color.color_changed.emit(tied.accessory_color.color)
	tied.preview_button.pressed.emit()
	expect(lab.editor.document.accessories().is_empty() and lab.identity.groom.to_dictionary()==original,"Accessory draft is non-destructive")
	if expect(lab.tied_tool.draft_records.size()==1 and lab.tied_tool.rings.size()==1,"Scrunchie draft"):
		var draft: Dictionary = lab.tied_tool.draft_records.duplicate(true)
		var changed: Dictionary = lab.tied_tool.preview.changes.duplicate(true)
		tied.apply_button.pressed.emit()
		expect(lab.editor.document.accessories()==draft and not changed.is_empty(),"Accessory and hairstyle committed together")
		expect(lab.backend.accessory_preview.fit_status[0].valid,"Committed accessory fit")
		expect(lab.tied_tool.rings.size()==1 and not lab.backend.accessory_preview.nodes[0].visible,"No duplicated accessory during inspection")
		tied.close_button.pressed.emit()
		expect(lab.tied_tool.rings.is_empty() and lab.backend.accessory_preview.nodes[0].visible,"Closing inspection restores persistent node")
		var committed: Dictionary = lab.identity.groom.to_dictionary()
		tied.preview_button.pressed.emit()
		expect(tied.apply_button.disabled and lab.identity.groom.to_dictionary()==committed,"Reject overlap with existing accessory")
		lab.undo()
		expect(lab.identity.groom.to_dictionary()==original and lab.backend.accessory_preview.nodes.is_empty(),"Undo removes accessory and restores geometry")
		lab.redo()
		expect(lab.identity.groom.to_dictionary()==committed and lab.backend.accessory_preview.nodes[0].visible,"Redo restores geometry and accessory")
		_check_manager(lab,changed)
		await _check_layout(lab)
	lab.queue_free()
	await process_frame
	print("Human groom accessory studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _check_manager(lab: Control, geometry: Dictionary) -> void:
	lab.group_panel.accessory_button.button_pressed = true
	var panel: Control = lab.group_panel.accessory_panel
	expect(panel.is_visible_in_tree() and panel.items.item_count==1 and not lab.group_panel.tied_panel.visible,"Dedicated persistent list")
	expect(panel.selected_id==0 and panel.kind.selected==1,"Saved appearance selected")
	panel.name_field.text = "Pince cuivre"
	panel.kind.select(2)
	panel.color.color = Color("#aa6633")
	panel.apply_button.pressed.emit()
	var record: Dictionary = lab.editor.document.accessories()[0]
	expect(record.name=="Pince cuivre" and record.kind==2 and record.color==Color("#aa6633"),"Rename, recolor and change kind")
	expect(lab.backend.accessory_preview.nodes[0].mesh is ArrayMesh,"Clip mesh after changing kind")
	panel.select_button.pressed.emit()
	expect(lab.brush.selected==record.members,"Select accessory-linked guides")
	for id: int in geometry:
		expect(lab.editor.document.points(id)==geometry[id],"Appearance edit preserves curves")
	var committed: Dictionary = lab.identity.groom.to_dictionary()
	expect(lab.save_groom(),"Save persistent clip")
	panel.delete_button.pressed.emit()
	expect(lab.editor.document.accessories().is_empty() and lab.backend.accessory_preview.nodes.is_empty(),"Remove accessory and mesh only")
	for id: int in geometry:
		expect(lab.editor.document.points(id)==geometry[id],"Removal preserves authored curves")
	lab.undo()
	expect(lab.identity.groom.to_dictionary()==committed,"Undo accessory removal")
	lab.redo()
	expect(lab.editor.document.accessories().is_empty(),"Redo accessory removal")
	expect(lab.load_groom() and lab.identity.groom.to_dictionary()==committed,"Reload exact saved accessory")
	expect(lab.backend.accessory_preview.nodes[0].visible and panel.items.item_count==1,"Reload reconstructs visible clip")
	var id: int = record.members[0]
	var points: PackedVector3Array = lab.editor.document.points(id)
	var distorted: PackedVector3Array = points.duplicate()
	for index: int in range(2,distorted.size()):
		distorted[index] += Vector3.RIGHT*0.03*float(index-1)/float(distorted.size()-2)
	if expect(lab.editor.begin() and lab.editor.update({id:distorted}) and lab.editor.commit() and lab._refresh(),"Sculpt after attachment"):
		expect(not lab.backend.accessory_preview.fit_status[0].valid and not lab.backend.accessory_preview.nodes[0].visible,"Stale fit hidden, not destroyed")
		expect(lab.editor.document.accessories().has(0) and "Non ajusté" in panel.info.text,"Stale record and UI warning retained")
		lab.undo()
		expect(lab.identity.groom.to_dictionary()==committed and lab.backend.accessory_preview.nodes[0].visible,"Undo restores fit")
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	expect(lab.backend.accessory_preview.nodes[0].visible,"Accessory persists across workspaces")
	lab.workspace_panel.show_page(Workspace.Page.GROUPS)


func _check_layout(lab: Control) -> void:
	var panel: Control = lab.group_panel.accessory_panel
	for resolution: Vector2i in [Vector2i(1152,648),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = resolution
		lab.size = Vector2(resolution)
		await process_frame
		await process_frame
		var scroll: ScrollContainer = lab.workspace_panel.scrolls[Workspace.Page.GROUPS]
		for control: Control in [panel.items,panel.name_field,panel.kind,panel.color,panel.apply_button,panel.delete_button,panel.select_button]:
			expect(control.is_visible_in_tree() and scroll.get_global_rect().encloses(control.get_global_rect()),"Primary accessory control visible at %s: %s"%[resolution,control.name])
