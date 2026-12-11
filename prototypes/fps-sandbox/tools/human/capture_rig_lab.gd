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
	var camera: Camera3D = lab.get("_camera")
	var menu: OptionButton = lab.get("_clip_menu")
	var pivot: Node3D = lab.get("_pivot")
	for shot: Array in [["rest",0,0.0,0.0],["idle",1,0.25,0.0],
			["walk",2,0.35,40.0],["sprint",4,0.4,65.0],["crouch",5,0.3,45.0],
			["crawl",10,0.3,65.0],["aim",14,0.5,35.0]]:
		lab.call("_select_clip",shot[1])
		lab.call("_scrub_clip",shot[2])
		pivot.rotation_degrees.y = shot[3]
		if not await _capture(output.path_join(shot[0]+".png")):
			quit(1)
			return
	var sliders: Dictionary = lab.get("_sliders")
	(sliders["height"] as HSlider).value = -0.5
	(sliders["weight"] as HSlider).value = 0.5
	lab.call("_change_style_value",0.9,"hair_density")
	lab.call("_refresh_hair")
	lab.call("_select_clip",2)
	lab.call("_scrub_clip",0.35)
	pivot.rotation_degrees.y = 40
	if not await _capture(output.path_join("short-walk.png")):
		quit(1)
		return
	(sliders["height"] as HSlider).value = 0.5
	(sliders["shoulders"] as HSlider).value = 0.5
	lab.call("_refresh_hair")
	camera.position = Vector3(0,1.15,4.2)
	camera.look_at(Vector3(0,1.15,0))
	if not await _capture(output.path_join("tall-walk.png")):
		quit(1)
		return
	print("RIG captures; menu entries ",menu.item_count)
	quit(0)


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
