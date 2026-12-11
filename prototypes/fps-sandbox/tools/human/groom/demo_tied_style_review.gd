extends SceneTree
## The actual studio controls on isolated canonical-root teaching fixtures.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_tied_example.gd")
var lab: Control
var output: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		quit(1)
		return
	root.title = "Ostravon · Groom Studio · coiffures attachées"
	root.size = Vector2i(1280,720)
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review or not Example.install(lab):
		quit(1)
		return
	Example.open_panel(lab)
	var panel: Control = lab.group_panel.tied_panel
	var original: Dictionary = lab.identity.groom.to_dictionary()
	panel.preview_button.pressed.emit()
	if lab.tied_tool.preview.changes.size()!=9 or panel.apply_button.disabled or lab.identity.groom.to_dictionary()!=original:
		quit(1)
		return
	if not await _capture("ponytail-preview-1280"):
		quit(1)
		return
	panel.apply_button.pressed.emit()
	if lab.tied_tool.rings.size()!=1 or lab.identity.groom.to_dictionary()==original:
		quit(1)
		return
	if not await _capture("ponytail-applied-1280"):
		quit(1)
		return
	lab.undo()
	if lab.identity.groom.to_dictionary()!=original or not Example.install(lab,true):
		quit(1)
		return
	Example.open_panel(lab,true)
	original = lab.identity.groom.to_dictionary()
	panel.preview_button.pressed.emit()
	if lab.tied_tool.preview.changes.size()!=6 or lab.tied_tool.rings.size()!=2 or lab.identity.groom.to_dictionary()!=original:
		quit(1)
		return
	if not await _capture("pigtails-preview-1280"):
		quit(1)
		return
	root.size = Vector2i(1152,648)
	if not await _capture("pigtails-preview-1152"):
		quit(1)
		return
	root.size = Vector2i(1280,720)
	print("TIED REVIEW READY groups=",lab.editor.document.groups().size()," preview_guides=",lab.tied_tool.preview.changes.size()," document_unchanged=",lab.identity.groom.to_dictionary()==original)
	if "--interactive" not in OS.get_cmdline_user_args():
		quit(0)
	else:
		root.grab_focus()


func _capture(name: String) -> bool:
	for i: int in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var ok: bool = image!=null and image.save_png(output.path_join(name+".png"))==OK
	print("CAPTURE ",name," ",ok)
	return ok
