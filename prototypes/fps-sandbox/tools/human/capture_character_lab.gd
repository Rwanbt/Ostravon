extends SceneTree

const LAB: PackedScene = preload("res://labs/character_lab/character_lab.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var output: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if DisplayServer.get_name() == "headless" or not output.is_absolute_path():
		push_error("A real renderer and an absolute capture directory are required")
		quit(1)
		return
	var result: Error = DirAccess.make_dir_recursive_absolute(output)
	if result != OK:
		push_error(error_string(result))
		quit(1)
		return
	root.size = Vector2i(1280, 720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	if not await _capture(output.path_join("neutral.png")):
		quit(1)
		return
	lab.call("_select_group", 3)
	if not await _capture(output.path_join("face-neutral.png")):
		quit(1)
		return
	var sliders: Dictionary = lab.get("_sliders")
	for parameter: String in ["gender", "weight", "muscle", "nose_width", "chin_width"]:
		(sliders[parameter] as HSlider).value = 0.6
	(sliders["eye_spacing_l"] as HSlider).value = 0.3
	(sliders["eye_size_l"] as HSlider).value = 0.4
	(sliders["upper_lip_volume"] as HSlider).value = 0.4
	(sliders["jaw_width"] as HSlider).value = 0.4
	(sliders["cheek_bone_l"] as HSlider).value = 0.3
	lab.call("_select_group", 9)
	lab.call("_change_style_color", Color("#486c97"), "iris_l")
	lab.call("_change_style_color", Color("#986b3e"), "iris_r")
	lab.call("_change_style_value", 1.12, "iris_scale_l")
	if not await _capture(output.path_join("face-customized.png")):
		quit(1)
		return
	var pivot: Node3D = lab.get("_pivot")
	pivot.rotation_degrees.y = 70.0
	if not await _capture(output.path_join("face-profile.png")):
		quit(1)
		return
	pivot.rotation_degrees.y = 0.0
	lab.call("_select_group", 0)
	if not await _capture(output.path_join("combined.png")):
		quit(1)
		return
	quit(0)


func _capture(path: String) -> bool:
	for index: int in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		push_error("No rendered image")
		return false
	var result: Error = image.save_png(path)
	print("CAPTURE ", path.get_file(), " ", image.get_size(), " ", error_string(result))
	return result == OK
