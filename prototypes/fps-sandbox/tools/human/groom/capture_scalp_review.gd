extends SceneTree
const LAB: PackedScene=preload("res://labs/character_lab/scalp_review/scalp_review.tscn")
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var output: String=OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		quit(1)
		return
	root.size=Vector2i(1280,720)
	var lab: Control=LAB.instantiate()
	root.add_child(lab)
	await process_frame
	if not lab.ready_for_review:
		printerr(lab.status.text)
		quit(1)
		return
	for direction: String in ["Front","Left","Back","Top"]:
		lab.preview.view(direction)
		if not await capture(output.path_join(direction.to_lower()+".png")):
			quit(1)
			return
	for index: int in [1,2,3]:
		lab.select_morph(index)
		if not await capture(output.path_join("morph-%d.png"%index)):
			quit(1)
			return
	lab.select_morph(0)
	lab.guide_toggle.button_pressed=true
	lab.root_toggle.button_pressed=false
	lab.preview.view("Left")
	if not await capture(output.path_join("guides-before.png")):
		quit(1)
		return
	lab.comb_guides("Back")
	if not await capture(output.path_join("guides-combed.png")):
		quit(1)
		return
	quit(0)

func capture(path: String) -> bool:
	for frame: int in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image=root.get_texture().get_image()
	var ok: bool=image!=null and image.save_png(path)==OK
	print("CAPTURE ",path.get_file()," ",ok)
	return ok
