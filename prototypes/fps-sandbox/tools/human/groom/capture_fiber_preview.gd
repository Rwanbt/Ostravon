extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var output: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		quit(1)
		return
	root.title = "Ostravon · qualification fibres"
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		quit(1)
		return
	lab.fiber_toggle.button_pressed = true
	lab.preview.view("Front")
	if not await _capture(output.path_join("fibers-4-front.png"),lab):
		quit(1)
		return
	lab.fiber_count_menu.select(3)
	lab._toggle_fibers(true)
	lab.preview.view("Left")
	if not await _capture(output.path_join("fibers-8-profile.png"),lab):
		quit(1)
		return
	lab.fiber_width_menu.select(2)
	lab._toggle_fibers(true)
	if not await _capture(output.path_join("fibers-8-profile-visual-x4.png"),lab):
		quit(1)
		return
	lab.fiber_width_menu.select(0)
	lab.fiber_count_menu.select(2)
	lab.profile_menu.select(6)
	lab.length_slider.value = 0.08
	lab.generate_groom()
	lab._toggle_fibers(true)
	lab.preview.view("Front")
	if not await _capture(output.path_join("fibers-3c.png"),lab):
		quit(1)
		return
	quit(0)

func _capture(path: String, lab: Control) -> bool:
	for frame: int in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var ok: bool = lab.backend.fiber_node.visible and image!=null and image.save_png(path)==OK
	print("CAPTURE ",path.get_file()," ",ok," ",lab.backend.fiber_stats)
	return ok
