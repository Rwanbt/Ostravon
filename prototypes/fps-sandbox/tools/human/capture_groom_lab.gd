extends SceneTree

const LAB: PackedScene = preload("res://labs/character_lab/character_lab.tscn")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var output: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if DisplayServer.get_name() == "headless" or not output.is_absolute_path():
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(1)
		return
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	var pivot: Node3D = lab.get("_pivot")
	for region: int in [13,14,15]:
		lab.call("_reset")
		lab.call("_select_group",region)
		var menu: OptionButton = lab.get("_groom_menu")
		for index: int in range(1,menu.item_count):
			lab.call("_reset")
			lab.call("_select_groom",index)
			pivot.rotation_degrees.y = 25.0
			for frame: int in range(5):
				await process_frame
			await RenderingServer.frame_post_draw
			var path: String = output.path_join("%d-%02d.png" % [region,index])
			var capture: Image = root.get_texture().get_image()
			if capture == null or capture.is_empty() or capture.save_png(path)!=OK:
				quit(1)
				return
			print("CAPTURE ",region," ",menu.get_item_text(index))
	quit(0)
