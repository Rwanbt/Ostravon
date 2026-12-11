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
	lab.call("_select_group",13)
	if not await _capture(output.path_join("bald.png")):
		quit(1)
		return
	_set_groom(lab, {"hair_density":1.0, "hair_length":0.052, "hair_volume":0.48,
		"side_length":0.35,"hair_sweep":0.55})
	if not await _capture(output.path_join("short.png")):
		quit(1)
		return
	var pivot: Node3D = lab.get("_pivot")
	pivot.rotation_degrees.y = 70
	if not await _capture(output.path_join("short-profile.png")):
		quit(1)
		return
	pivot.rotation_degrees.y = 0
	_set_groom(lab, {"hair_length":0.15,"hair_curl":0.65,"hair_volume":0.5,
		"side_length":0.9,"hair_sweep":-0.35})
	lab.call("_change_style_color",Color("#a26b36"),"hair_color")
	lab.call("_change_style_color",Color("#c19861"),"hair_tip_color")
	if not await _capture(output.path_join("curly.png")):
		quit(1)
		return
	_set_groom(lab, {"hair_length":0.24,"hair_curl":0.05,"hair_volume":0.16,
		"side_length":0.95,"hair_sweep":0.1})
	if not await _capture(output.path_join("long.png")):
		quit(1)
		return
	lab.call("_select_group",14)
	_set_groom(lab, {"hair_density":0.0,"beard_density":0.95,"beard_length":0.032,
		"moustache_density":0.95,"moustache_length":0.017})
	if not await _capture(output.path_join("beard.png")):
		quit(1)
		return
	pivot.rotation_degrees.y = 42
	if not await _capture(output.path_join("beard-profile.png")):
		quit(1)
		return
	pivot.rotation_degrees.y = 0
	_set_groom(lab, {"hair_density":0.9,"hair_length":0.045,"hairline":0.6,
		"temple_recession":0.55,"hair_grey":0.4,"beard_grey":0.45})
	var sliders: Dictionary = lab.get("_sliders")
	(sliders["head_width"] as HSlider).value = 0.6
	(sliders["head_height"] as HSlider).value = -0.3
	(sliders["chin_width"] as HSlider).value = 0.45
	lab.call("_refresh_hair")
	if not await _capture(output.path_join("morphed.png")):
		quit(1)
		return
	lab.call("_reset")
	lab.call("_select_group",13)
	if not await _capture(output.path_join("reset.png")):
		quit(1)
		return
	quit(0)


func _set_groom(lab: Control, values: Dictionary) -> void:
	for key: String in values:
		lab.call("_change_style_value",values[key],key)
	lab.call("_refresh_hair")
	var appearance: RefCounted = lab.get("_appearance")
	var hair: RefCounted = appearance.get("_hair")
	print("HAIR ",hair.stats," build_us=",hair.last_build_usec)


func _capture(path: String) -> bool:
	for index: int in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		return false
	var result: Error = image.save_png(path)
	print("CAPTURE ",path.get_file()," ",image.get_size()," ",error_string(result))
	return result == OK
