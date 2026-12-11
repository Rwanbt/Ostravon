extends SceneTree
## Isolated review of the actual editor; candidates go through normal UI.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_bundle_example.gd")
var lab: Control
var output: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		quit(1)
		return
	root.title = "Ostravon · Groom Studio · tresse de trois mèches"
	root.size = Vector2i(1280,720)
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review or not Example.install(lab):
		quit(1)
		return
	Example.open_panel(lab)
	var panel: Control = lab.group_panel.bundle_panel
	var original: Dictionary = lab.identity.groom.to_dictionary()
	panel.preview_button.pressed.emit()
	if lab.bundle_preview.changes.size()!=12 or panel.apply_button.disabled or lab.identity.groom.to_dictionary()!=original:
		printerr("Bundle preview rejected or unexpectedly committed")
		quit(1)
		return
	if not await _capture("preview-1280"):
		quit(1)
		return
	root.size = Vector2i(1152,648)
	await process_frame
	await process_frame
	if not await _capture("preview-1152"):
		quit(1)
		return
	root.size = Vector2i(1280,720)
	await process_frame
	await process_frame
	panel.apply_button.pressed.emit()
	if lab.bundle_preview.nodes.size()!=3 or lab.identity.groom.to_dictionary()==original:
		printerr("Bundle apply rejected")
		quit(1)
		return
	if not await _capture("applied-1280"):
		quit(1)
		return
	lab.undo()
	if lab.identity.groom.to_dictionary()!=original:
		quit(1)
		return
	panel.preview_button.pressed.emit()
	if lab.bundle_preview.changes.size()!=12:
		quit(1)
		return
	print("BUNDLE REVIEW READY guides=",lab.identity.groom.curves.count()," groups=",lab.identity.groom.curves.groups().size()," preview_guides=",lab.bundle_preview.changes.size()," document_unchanged=",lab.identity.groom.to_dictionary()==original)
	if "--interactive" not in OS.get_cmdline_user_args():
		quit(0)
	else:
		root.grab_focus()


func _capture(name: String) -> bool:
	for i: int in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var ok: bool = image!=null and image.save_png(output.path_join(name+".png"))==OK
	print("CAPTURE ",name," ",ok)
	return ok
