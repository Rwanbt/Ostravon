extends SceneTree
## Actual rest-preview comparison at identical camera, color and thickness.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
var lab: Control
var output: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		quit(1)
		return
	root.title = "Ostravon · Groom Studio · densité volumétrique"
	root.size = Vector2i(1280,720)
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		quit(1)
		return
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	lab.preview.view("Front")
	var original: Dictionary = lab.identity.groom.to_dictionary()
	lab.fiber_toggle.button_pressed = true
	if not await _capture("legacy-4-front"):
		quit(1)
		return
	lab.volume_toggle.button_pressed = true
	if not await _capture("volume-16-front"):
		quit(1)
		return
	lab.fiber_count_menu.select(4)
	lab._toggle_fibers(true)
	if not await _capture("volume-32-front"):
		quit(1)
		return
	lab.preview.view("Left")
	if not await _capture("volume-32-profile"):
		quit(1)
		return
	if lab.identity.groom.to_dictionary()!=original:
		quit(1)
		return
	print("VOLUME REVIEW READY ",lab.backend.fiber_stats)
	if "--interactive" not in OS.get_cmdline_user_args():
		quit(0)
	else:
		root.grab_focus()


func _capture(name: String) -> bool:
	for i: int in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var ok: bool = lab.backend.fiber_node.visible and image!=null and image.save_png(output.path_join(name+".png"))==OK
	print("CAPTURE ",name," ",ok," ",lab.backend.fiber_stats)
	return ok
