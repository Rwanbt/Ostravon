extends SceneTree
## Actual editor on a reproducible anatomical-root teaching fixture.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_bun_example.gd")
var lab: Control
var output: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		quit(1)
		return
	root.title = "Ostravon · Groom Studio · chignon enroulé"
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
	if not _valid_candidate(original):
		quit(1)
		return
	if not await _capture("clockwise-preview-1280"):
		quit(1)
		return
	panel.clockwise.button_pressed = false
	panel.preview_button.pressed.emit()
	if not _valid_candidate(original):
		quit(1)
		return
	if not await _capture("counterclockwise-preview-1280"):
		quit(1)
		return
	root.size = Vector2i(1152,648)
	if not await _capture("counterclockwise-preview-1152"):
		quit(1)
		return
	root.size = Vector2i(1280,720)
	await process_frame
	await process_frame
	panel.apply_button.pressed.emit()
	if lab.tied_tool.rings.size()!=1 or lab.identity.groom.to_dictionary()==original:
		quit(1)
		return
	if not await _capture("applied-1280"):
		quit(1)
		return
	lab.undo()
	if lab.identity.groom.to_dictionary()!=original:
		quit(1)
		return
	panel.clockwise.button_pressed = true
	panel.preview_button.pressed.emit()
	if not _valid_candidate(original):
		quit(1)
		return
	print("BUN REVIEW READY preview_guides=",lab.tied_tool.preview.changes.size()," document_unchanged=",lab.identity.groom.to_dictionary()==original)
	if "--interactive" not in OS.get_cmdline_user_args():
		quit(0)
	else:
		root.grab_focus()


func _valid_candidate(original: Dictionary) -> bool:
	return lab.tied_tool.preview.changes.size()==Example.IDS.size() and lab.tied_tool.rings.size()==1 and not lab.group_panel.tied_panel.apply_button.disabled and lab.identity.groom.to_dictionary()==original


func _capture(name: String) -> bool:
	for i: int in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var ok: bool = image!=null and image.save_png(output.path_join(name+".png"))==OK
	print("CAPTURE ",name," ",ok)
	return ok
