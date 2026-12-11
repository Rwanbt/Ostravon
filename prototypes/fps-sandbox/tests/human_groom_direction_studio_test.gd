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

func _click(lab: Control, point: Vector2) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = point*lab.preview.container.size/Vector2(lab.preview.viewport.size)
	mouse.pressed = true
	lab._view_input(mouse)
	mouse.pressed = false
	lab._view_input(mouse)

func _run() -> void:
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not expect(lab.ready_for_review,"Studio ready"):
		quit(1)
		return
	var tool: Control = lab.direction_tool
	tool.open()
	lab.preview.view("Top")
	lab.frame_head()
	await process_frame
	tool.place_button.pressed.emit()
	var top: int = 0
	for id: int in lab.backend.fitted.positions.size():
		if lab.backend.fitted.positions[id].y>lab.backend.fitted.positions[top].y:
			top = id
	var frame: Transform3D = lab.backend.follicle_frame(top)
	_click(lab,lab.preview.camera.unproject_position(lab.backend.body.to_global(frame.origin)))
	if not expect(tool.center_id>=0 and not tool.armed,"Real viewport scalp placement"):
		quit(1)
		return
	tool.radius.value = 75
	tool.angle.value = 35
	tool.mode.select(1)
	tool.mode.item_selected.emit(1)
	var before: Dictionary = lab.identity.groom.to_dictionary()
	if not expect(tool.build_preview(),"Part preview"):
		printerr(tool.info.text)
		quit(1)
		return
	expect(lab.identity.groom.to_dictionary()==before,"Preview non-destructive")
	var eligible: Array = tool.changes.keys()
	var protected: int = eligible[0]
	var attached: Array = [eligible[1],eligible[2]] if eligible.size()>=3 else []
	tool.cancel()
	var document: RefCounted = lab.editor.document
	expect(document.replace_groups({0:{"name":"Protected","members":[protected]}}),"Set protected group")
	if attached.size()==2:
		var record: Dictionary = {"name":"Independent link","kind":0,"members":attached,"fraction":0.5,"radius_m":0.004,"axis":Vector3.UP,"color":Color.WHITE}
		expect(document.replace_batch({}, {}, null, {0:record}),"Set independent accessory")
	lab._refresh()
	before = lab.identity.groom.to_dictionary()
	if not expect(tool.build_preview(),"Preview with protected members"):
		quit(1)
		return
	expect(not tool.changes.has(protected),"Protected group excluded")
	for id: int in attached:
		expect(not tool.changes.has(id),"Accessory member excluded without group")
	var candidate: Dictionary = tool.changes.duplicate(true)
	var max_error: float = 0.0
	for id: int in candidate:
		var original: PackedVector3Array = document.points(id)
		var changed: PackedVector3Array = candidate[id]
		expect(original[0]==changed[0] and original[1]==changed[1],"Pins exact")
		for i: int in range(1,original.size()):
			max_error = maxf(max_error,absf(original[i].distance_to(original[i-1])-changed[i].distance_to(changed[i-1])))
	expect(max_error<=0.000002,"Every segment conserved")
	expect(tool.apply(),"Apply candidate")
	for id: int in candidate:
		expect(document.points(id)==candidate[id],"Exact candidate applied")
	var after: Dictionary = lab.identity.groom.to_dictionary()
	expect(before!=after,"Actual geometry changed")
	expect(lab.identity.groom.curves.groups().size()==1,"Group preserved")
	lab.undo()
	expect(lab.identity.groom.to_dictionary()==before,"Undo exact")
	lab.redo()
	expect(lab.identity.groom.to_dictionary()==after,"Redo exact")
	expect(lab.save_groom(),"Save direction")
	lab.undo()
	expect(lab.load_groom() and lab.identity.groom.to_dictionary()==after,"Load exact")
	tool.center_id = top
	tool.mode.select(2)
	tool.mode.item_selected.emit(2)
	expect(tool.build_preview(),"Whorl preview")
	tool.clockwise.button_pressed = false
	expect(tool.changes.is_empty() and tool.apply_button.disabled,"Settings invalidate candidate")
	expect(tool.build_preview(),"Opposite whorl preview")
	var snapshot: Dictionary = lab.identity.groom.to_dictionary()
	lab.editor.document.replace_groups({})
	expect(not tool.apply(),"Stale document rejected")
	expect(lab.identity.groom.to_dictionary()!=snapshot,"External edit retained")
	lab._refresh()
	tool.close()
	tool.open()
	for resolution: Vector2i in [Vector2i(1152,648),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = resolution
		lab.size = Vector2(resolution)
		await process_frame
		await process_frame
		var scroll: ScrollContainer = lab.workspace_panel.scrolls[Workspace.Page.SCULPT]
		for control: Control in [tool.mode,tool.place_button,tool.angle,tool.radius,tool.strength,tool.clockwise,tool.preview_button,tool.apply_button,tool.close_button]:
			expect(control.is_visible_in_tree() and scroll.get_global_rect().encloses(control.get_global_rect()),"Primary controls at %s: %s"%[resolution,control.name])
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	expect(not tool.visible and tool.changes.is_empty(),"Workspace change closes tool")
	print("DIRECTION STUDIO changed=",candidate.size()," max segment error um=",max_error*1000000.0," protected=",tool.protected_count)
	lab.queue_free()
	await process_frame
	print("Human groom direction studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
