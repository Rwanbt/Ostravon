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
	root.size = Vector2i(1280, 720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	lab.call("_select_group", 11)
	if not await _capture(output.path_join("skin-neutral.png")):
		quit(1)
		return
	for pair: Array in [["freckles", 1.0], ["wrinkles", 1.0], ["lip_tint", 1.0],
			["mole_strength", 1.0], ["scar_strength", 1.0], ["pores", 1.0],
			["subsurface", 0.0], ["subsurface", 1.0]]:
		lab.call("_reset")
		lab.call("_change_style_value", pair[1], pair[0])
		if not await _capture(output.path_join("ab-%s-%s.png" % [pair[0], str(pair[1])])):
			quit(1)
			return
	lab.call("_reset")
	lab.call("_change_style_value", 0.85, "pores")
	lab.call("_change_style_value", 0.75, "wrinkles")
	lab.call("_change_style_value", 0.8, "flush")
	lab.call("_change_style_color", Color("#aa625d"), "lip_color")
	lab.call("_change_style_value", 0.65, "lip_tint")
	lab.call("_change_style_value", 0.8, "freckles")
	lab.call("_select_group", 12)
	lab.call("_change_style_value", 0.85, "mole_strength")
	lab.call("_change_style_value", 0.8, "scar_strength")
	lab.call("_change_style_value", 0.9, "scar_length")
	if not await _capture(output.path_join("skin-custom.png")):
		quit(1)
		return
	var pivot: Node3D = lab.get("_pivot")
	pivot.rotation_degrees.y = 42.0
	if not await _capture(output.path_join("skin-profile.png")):
		quit(1)
		return
	pivot.rotation_degrees.y = 0.0
	lab.call("_change_skin", Color("#654231"))
	lab.call("_change_style_color", Color("#683b37"), "lip_color")
	lab.call("_change_style_color", Color("#39251e"), "freckle_color")
	lab.call("_change_style_color", Color("#80594c"), "scar_color")
	if not await _capture(output.path_join("skin-deep.png")):
		quit(1)
		return
	lab.call("_reset")
	if not await _capture(output.path_join("skin-reset.png")):
		quit(1)
		return
	quit(0)


func _capture(path: String) -> bool:
	for index: int in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		return false
	var result: Error = image.save_png(path)
	print("CAPTURE ", path.get_file(), " ", image.get_size(), " ", error_string(result))
	return result == OK
