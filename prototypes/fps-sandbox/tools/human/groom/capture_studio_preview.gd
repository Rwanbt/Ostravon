extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var output: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		quit(1)
		return
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		printerr(lab.status.text)
		quit(1)
		return
	for resolution: Vector2i in [Vector2i(1152,648),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = resolution
		lab.preview.view("Front")
		if not await capture(output.path_join("straight-%d.png"%resolution.x)):
			quit(1)
			return
	root.size = Vector2i(1280,720)
	lab.preview.view("Top")
	if not await capture(output.path_join("top.png")):
		quit(1)
		return
	lab.profile_menu.select(6)
	lab.length_slider.value = 0.12
	if not lab.generate_groom():
		quit(1)
		return
	lab.preview.view("Left")
	if not await capture(output.path_join("curly-3c.png")):
		quit(1)
		return
	var before: Dictionary = lab.identity.groom.to_dictionary()
	var contact: Vector2 = Vector2.INF
	for id: int in lab.backend.posed_curves:
		var points: PackedVector3Array = lab.backend.posed_curves[id]
		var point: Vector2 = lab.preview.camera.unproject_position(lab.backend.body.to_global(points[points.size()/2]))
		var hits: Dictionary = lab._hits(point)
		if hits.has(id) and hits[id].falloff>0.5:
			contact = point
			break
	if not contact.is_finite():
		quit(1)
		return
	lab.select_tool(1)
	lab._start_stroke(contact)
	lab._update_stroke(contact+Vector2(45,-25),Vector2(45,-25))
	lab._finish_stroke(true)
	if before==lab.identity.groom.to_dictionary():
		printerr("No sculpt result")
		quit(1)
		return
	lab.overlay.show_brush(contact+Vector2(45,-25),lab.radius_slider.value,false)
	if not await capture(output.path_join("sculpted.png")):
		quit(1)
		return
	lab.overlay.hide()
	lab.profile_menu.select(0)
	lab.length_slider.value = 0.32
	if not lab.generate_groom():
		quit(1)
		return
	lab.preview.view("Left")
	lab.sim_count.select(1)
	lab.sim_toggle.button_pressed = true
	lab.set_process(false)
	for frame: int in 60:
		lab._process(1.0/60.0)
	if not lab.backend.simulating():
		printerr("Simulation stopped: ",lab.backend.error)
		quit(1)
		return
	print("CAPTURE physical metrics ",lab.backend.dynamics.metrics(lab.backend.colliders))
	if not await capture(output.path_join("physics-4-guides.png")):
		quit(1)
		return
	quit(0)

func capture(path: String) -> bool:
	for frame: int in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var ok: bool = image!=null and image.save_png(path)==OK
	print("CAPTURE ",path.get_file()," ",ok)
	return ok
