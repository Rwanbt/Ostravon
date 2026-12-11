extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/character_lab.tscn")
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var output: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if DisplayServer.get_name()=="headless" or not output.is_absolute_path():
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	lab.call("_select_group",13)
	var dna: RefCounted = lab.get("_dna")
	var pivot: Node3D = lab.get("_pivot")
	for key: String in {"hair_density":1.0,"hair_length":0.14,"side_length":0.8,"hair_volume":0.55,"hair_curl":0.65}:
		dna.hair.set_value(key,{"hair_density":1.0,"hair_length":0.14,"side_length":0.8,"hair_volume":0.55,"hair_curl":0.65}[key])
	lab.call("_refresh")
	pivot.rotation_degrees.y=20.0
	for kind: int in 10:
		lab.call("_change_texture",kind,"hair_type")
		lab.call("_refresh_hair")
		if not await _capture(output.path_join("type-%02d.png"%kind)):
			quit(1)
			return
	dna.hair.set_value("hair_type",0)
	dna.hair.set_value("hair_length",0.20)
	dna.hair.set_value("hair_face_drape",1.0)
	dna.hair.set_value("hair_gravity",1.7)
	dna.hair.set_value("hair_weight",1.4)
	dna.hair.set_value("hair_stiffness",0.1)
	lab.call("_refresh")
	pivot.rotation_degrees.y=0
	if not await _capture(output.path_join("front-drape.png")):
		quit(1)
		return
	lab.call("_change_style_value",0.85,"hair_drape_split")
	lab.call("_refresh_hair")
	if not await _capture(output.path_join("split-drape.png")):
		quit(1)
		return
	lab.call("_change_style_value",0.0,"hair_face_drape")
	lab.call("_refresh_hair")
	if not await _capture(output.path_join("no-drape.png")):
		quit(1)
		return
	var toggle: CheckButton = lab.get("_sculpt_toggle")
	toggle.button_pressed=true
	lab.call("_change_sculpt_axis",0.085,0)
	lab.call("_change_sculpt_axis",-0.045,1)
	lab.call("_change_sculpt_axis",0.080,2)
	lab.call("_refresh_hair")
	if not await _capture(output.path_join("sculpt.png")):
		quit(1)
		return
	lab.call("_reset_sculpt_guide")
	lab.call("_select_sculpt_mode",1)
	var hair: RefCounted=lab.get("_appearance").get("_hair")
	var data: Dictionary=hair.pick_data[0]
	var node: MeshInstance3D=hair._nodes[0]
	var camera: Camera3D=lab.get("_camera")
	var target: Vector2=camera.unproject_position(node.to_global(data["points"][2]))
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	click.position=target
	lab.call("_sculpt_input",click)
	var drag:=InputEventMouseMotion.new()
	drag.button_mask=MOUSE_BUTTON_MASK_LEFT
	drag.relative=Vector2(70,-38)
	lab.call("_sculpt_input",drag)
	click.pressed=false
	lab.call("_sculpt_input",click)
	if not await _capture(output.path_join("brush.png")):
		quit(1)
		return
	quit(0)
func _capture(path: String) -> bool:
	for frame: int in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var ok: bool = img!=null and not img.is_empty() and img.save_png(path)==OK
	print("CAPTURE ",path.get_file()," ",ok)
	return ok
