extends SceneTree
## Exercise the group workflow through the same buttons and viewport events
## used by a player. No synthetic group insertion.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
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

func _contact(lab: Control, forbidden: Array[int]) -> Vector2:
	for id: int in lab.backend.posed_curves:
		if forbidden.has(id):
			continue
		var points: PackedVector3Array = lab.backend.posed_curves[id]
		var point: Vector2 = lab.preview.camera.unproject_position(lab.backend.body.to_global(points[points.size()/2]))
		var hits: Dictionary = lab._hits(point)
		if not hits.has(id) or hits[id].falloff<0.7:
			continue
		var clean: bool = true
		for candidate: int in hits:
			if forbidden.has(candidate):
				clean = false
				break
		if clean:
			return point
	return Vector2.INF

func _click(lab: Control, point: Vector2) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = point*lab.preview.container.size/Vector2(lab.preview.viewport.size)
	mouse.pressed = true
	lab._view_input(mouse)
	mouse.pressed = false
	lab._view_input(mouse)

func _create_two_groups(lab: Control) -> void:
	var original: Dictionary = lab.identity.groom.to_dictionary()
	lab.workspace_panel.buttons[Workspace.Page.GROUPS].pressed.emit()
	expect(lab.tool==8 and lab.group_panel.is_visible_in_tree(),"Group workspace opens selection tool")
	await process_frame
	await process_frame
	lab.radius_slider.value = 16.0
	lab.group_panel.new_group_button.pressed.emit()
	expect(lab.group_panel.name_field.text=="Groupe 1" and lab.brush.selected.is_empty(),"New group starts empty with default name")
	var point: Vector2 = _contact(lab,[])
	expect(point.is_finite(),"First real brush contact")
	if not point.is_finite():
		return
	_click(lab,point)
	var first: Array[int] = lab.brush.selected.duplicate()
	expect(not first.is_empty() and not lab.group_panel.create_button.disabled,"First selection enables create")
	lab.group_panel.create_button.pressed.emit()
	expect(lab.identity.groom.curves.groups().size()==1,"First group created from actual mouse input")
	lab.group_panel.new_group_button.pressed.emit()
	expect(lab.brush.selected.is_empty() and lab.group_panel.name_field.text=="Groupe 2","Second group begins with independent selection")
	expect(lab.group_panel.create_button.disabled,"Empty group draft cannot create accidentally")
	expect(lab.group_panel.free_only.button_pressed and lab.brush.free_only,"New group defaults to free guides only")
	expect(lab.group_panel.group_list.item_count==1 and not lab.group_panel.management.visible,"Saved group visible; draft hides management")
	var previous_hits: Dictionary = lab._hits(point)
	expect(not previous_hits.is_empty(),"Existing group contact remains visible")
	_click(lab,point)
	expect(lab.brush.selected.is_empty(),"Brush on existing group ignores assigned guides by default")
	lab.group_panel.precision_selection.button_pressed = true
	_click(lab,point)
	expect(lab.brush.selected.is_empty(),"Precision selection respects free guide filter")
	lab.group_panel.free_only.button_pressed = false
	_click(lab,point)
	expect(lab.brush.selected.size()==1 and first.has(lab.brush.selected[0]),"Explicit filter override permits existing guide selection")
	expect(lab.group_panel.move_existing.visible and not lab.group_panel.move_existing.button_pressed,"Transfer requires separate consent")
	lab.group_panel.precision_selection.button_pressed = false
	lab.group_panel.new_group_button.pressed.emit()
	var other: Vector2 = _contact(lab,first)
	expect(other.is_finite(),"Second real brush contact on free guides")
	if not other.is_finite():
		return
	_click(lab,other)
	var second: Array[int] = lab.brush.selected.duplicate()
	expect(not second.is_empty(),"Second selection made")
	for id: int in second:
		expect(not first.has(id),"Groups are disjoint")
	lab.group_panel.create_button.pressed.emit()
	var created: Dictionary = lab.identity.groom.curves.groups()
	expect(created.size()==2,"Second group created")
	expect(lab.workspace_panel.document_summary.text.contains("2 groupe"),"Persistent group count updates")
	# Selection subtraction is transient and never edits group membership.
	lab.group_panel.selection_mode.select(1)
	_click(lab,other)
	expect(lab.brush.selected.is_empty(),"Subtract brush removes selected guides")
	expect(lab.identity.groom.curves.groups()==created,"Subtract selection preserves saved group")
	expect(lab.backend.guide_color(first[0])!=lab.backend.guide_color(second[0]),"Saved groups have distinct visual colors")
	expect(lab.group_panel.group_list.item_count==2,"Both named groups appear in the visible list")
	var swatch: Color = lab.group_panel.group_list.get_item_icon(0).get_image().get_pixel(0,0)
	var group_color: Color = lab.backend.guide_color(first[0])
	expect(absf(swatch.r-group_color.r)<0.005 and absf(swatch.g-group_color.g)<0.005 and absf(swatch.b-group_color.b)<0.005,"Group list swatch matches 3D guide")
	lab.group_panel.group_list.select(0)
	lab.group_panel.group_list.item_selected.emit(0)
	expect(lab.group_panel.active_group_id()==0 and lab.brush.selected==first,"Clicking saved group selects its exact members")
	expect(lab.group_panel.management.visible and not lab.group_panel.create_button.visible,"Management contextual to selected saved group")
	lab.group_panel.clear_selection()
	var free: int = -1
	for id: int in lab.identity.groom.curves.ids():
		if lab.identity.groom.curves.group_of(id)<0:
			free = id
			break
	expect(free>=0 and lab.backend.guide_color(free)==Color("#e0ab72"),"Ungrouped guides remain gold")
	lab.group_panel.selection_mode.select(0)
	lab.undo()
	expect(lab.identity.groom.curves.groups().size()==1,"Undo second creation")
	lab.redo()
	expect(lab.identity.groom.curves.groups()==created,"Redo second creation")
	expect(lab.save_groom(),"Save two groups")
	lab.undo()
	expect(lab.load_groom() and lab.identity.groom.curves.groups()==created,"Load two groups exact")
	expect(lab.identity.groom.to_dictionary()!=original,"Group data persisted")

func _visible_in_group_page(lab: Control, control: Control) -> bool:
	var scroll: ScrollContainer = lab.workspace_panel.scrolls[Workspace.Page.GROUPS]
	return control.is_visible_in_tree() and scroll.get_global_rect().encloses(control.get_global_rect())


func _check_group_layout(lab: Control) -> void:
	lab.workspace_panel.show_page(Workspace.Page.GROUPS)
	lab.group_panel.new_group()
	for resolution: Vector2i in [Vector2i(1152,648),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = resolution
		lab.size = Vector2(resolution)
		await process_frame
		await process_frame
		for control: Control in [lab.group_panel.new_group_button,lab.group_panel.group_list,lab.group_panel.name_field,lab.group_panel.create_button,lab.group_panel.selection_mode,lab.group_panel.free_only,lab.group_panel.precision_selection]:
			expect(_visible_in_group_page(lab,control),"Draft primary control visible at %s: %s"%[resolution,control.name])
		lab.group_panel.group_list.select(0)
		lab.group_panel.group_list.item_selected.emit(0)
		await process_frame
		await process_frame
		for control: Control in [lab.group_panel.add_button,lab.group_panel.remove_button,lab.group_panel.rename_button,lab.group_panel.delete_button,lab.group_panel.selection_mode,lab.group_panel.free_only]:
			expect(_visible_in_group_page(lab,control),"Active group primary control visible at %s: %s"%[resolution,control.name])
		lab.group_panel.new_group()
		await process_frame
		await process_frame


func _check_pages(lab: Control) -> void:
	var original: Dictionary = lab.identity.groom.to_dictionary()
	for resolution: Vector2i in [Vector2i(1152,648),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = resolution
		lab.size = Vector2(resolution)
		for index: int in Workspace.LABELS.size():
			lab.workspace_panel.buttons[index].pressed.emit()
			await process_frame
			await process_frame
			expect(lab.workspace_panel.active==index,"Workspace switch")
			for i: int in Workspace.LABELS.size():
				expect(lab.workspace_panel.scrolls[i].is_visible_in_tree()==(i==index),"Only active page visible")
			expect(lab.preview.container.size.x>=600 and lab.preview.container.size.y>=400,"Usable 3D view at %s / %s"%[resolution,Workspace.LABELS[index]])
		print("Workspace layout ",resolution," viewport=",lab.preview.container.size)
	expect(lab.identity.groom.to_dictionary()==original,"Tab navigation preserves document")
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	var point: Vector2 = _contact(lab,[])
	if point.is_finite():
		_click(lab,point)
	expect(not lab.brush.active and lab.identity.groom.to_dictionary()==original,"Render workspace cannot accidentally sculpt")
	lab.workspace_panel.show_page(Workspace.Page.SCULPT)
	expect(lab.tool!=8,"Return to previous sculpt tool")

func _run() -> void:
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		quit(1)
		return
	await _create_two_groups(lab)
	await _check_group_layout(lab)
	await _check_pages(lab)
	lab.queue_free()
	await process_frame
	print("Human groom workspace: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
