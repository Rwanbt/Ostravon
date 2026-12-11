extends SceneTree
## Actual authoring controls on an isolated canonical-root teaching fixture.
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
	root.title = "Ostravon · Groom Studio · accessoires persistants"
	root.size = Vector2i(1280,720)
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review or not Example.install(lab,true):
		quit(1)
		return
	Example.open_panel(lab,true)
	var tied: Control = lab.group_panel.tied_panel
	tied.accessory_kind.select(1)
	tied.accessory_kind.item_selected.emit(1)
	tied.accessory_color.color = Color("#d6a5ff")
	tied.accessory_color.color_changed.emit(tied.accessory_color.color)
	tied.preview_button.pressed.emit()
	if lab.tied_tool.draft_records.size()!=2 or not await _capture("draft-1280"):
		quit(1)
		return
	tied.apply_button.pressed.emit()
	if lab.editor.document.accessories().size()!=2 or not await _capture("applied-1280"):
		quit(1)
		return
	lab.group_panel.accessory_button.button_pressed = true
	var panel: Control = lab.group_panel.accessory_panel
	panel.name_field.text = "Pince cuivre"
	panel.kind.select(2)
	panel.color.color = Color("#d78b52")
	panel.apply_button.pressed.emit()
	if lab.editor.document.accessories()[0].kind!=2:
		quit(1)
		return
	# Frame the actual visible accessory pair without hiding the hairstyle.
	var fit: Dictionary = lab.backend.accessory_preview.fit_status
	var center: Vector3 = (fit[0].center+fit[1].center)*0.5
	lab.preview.view("Back")
	lab.preview.frame(lab.backend.body.to_global(center),0.25)
	if not await _capture("persistent-1280"):
		quit(1)
		return
	root.size = Vector2i(1152,648)
	if not await _capture("persistent-1152"):
		quit(1)
		return
	root.size = Vector2i(1280,720)
	print("ACCESSORY REVIEW READY accessories=",lab.editor.document.accessories().size()," fits=",fit)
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
