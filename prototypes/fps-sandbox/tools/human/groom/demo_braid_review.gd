extends SceneTree
## Launch a separate demonstration without touching the user's saved groom.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_braid_example.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.title = "Ostravon · Démonstration tresse"
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		quit(1)
		return
	var example: Dictionary = Example.create(lab.backend)
	if example.is_empty():
		printerr("No qualified braid example")
		quit(1)
		return
	lab.identity.groom.curves = example.document
	lab.editor.bind(example.document)
	lab.brush.selected = example.ids
	if not lab._refresh():
		quit(1)
		return
	lab.select_tool(8)
	lab.group_panel.precision_selection.button_pressed = true
	lab.group_panel.turns.value = 3
	lab.group_panel.braid_radius.value = 6
	if not lab._braid_selection(3,0.006):
		printerr(lab.status.text)
		quit(1)
		return
	lab.status.text = "Exemple isolé · 3 guides de 32 cm · 6 croisements · couleurs de diagnostic. Annuler / Rétablir pour comparer."
	root.grab_focus()
	await process_frame
	await process_frame
	print("BRAID DEMO READY ids=",example.ids," nodes=",lab.braid_view.nodes.size()," crossings=",example.result.crossings.size())
	if "--check-demo" in OS.get_cmdline_user_args():
		quit(0 if lab.braid_view.nodes.size()==3 else 1)
		return
	var path: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if path.is_absolute_path():
		DirAccess.make_dir_recursive_absolute(path)
		for frame: int in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		var image: Image = root.get_texture().get_image()
		if image!=null:
			image.save_png(path.path_join("braid-review.png"))
