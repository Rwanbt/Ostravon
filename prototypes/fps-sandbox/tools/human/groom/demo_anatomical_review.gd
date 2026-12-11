extends SceneTree
## Controlled A/B: same authored curves, count, material, width and camera.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
var lab: Control
var output: String
var manifest: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if DisplayServer.get_name()=="headless" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		quit(1)
		return
	root.title = "Ostravon · Groom Studio · implantation anatomique"
	root.size = Vector2i(1600,1000)
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		quit(1)
		return
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	lab.volume_toggle.button_pressed = true
	lab.fiber_count_menu.select(4)
	lab.fiber_width_menu.select(0)
	lab.fiber_toggle.button_pressed = true
	lab.hair_panel.enabled.button_pressed = true
	lab.backend.set_fiber_color(Color("#654321"))
	var original: Dictionary = lab.identity.groom.to_dictionary()
	for independent: bool in [false,true]:
		lab.anatomical_toggle.button_pressed = independent
		for view: String in ["Front","Left","Back"]:
			lab.preview.view(view)
			lab.frame_head()
			if not await _capture(("surface" if independent else "bundled")+"-"+view.to_lower(),original):
				quit(1)
				return
	var file := FileAccess.open(output.path_join("anatomical-review.json"),FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"captures":manifest},"\t"))
	file.close()
	print("ANATOMICAL REVIEW READY ",lab.backend.fiber_stats)
	if "--interactive" not in OS.get_cmdline_user_args():
		quit(0)
	else:
		root.grab_focus()


func _capture(name: String, original: Dictionary) -> bool:
	for i: int in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = lab.preview.viewport.get_texture().get_image()
	if not lab.backend.fiber_node.visible or lab.identity.groom.to_dictionary()!=original or image==null or image.save_png(output.path_join(name+".png"))!=OK:
		return false
	manifest.append({"file":name+".png","stats":lab.backend.fiber_stats.duplicate(true),"camera":str(lab.preview.camera.global_transform),"dimensions":[image.get_width(),image.get_height()]})
	print("CAPTURE ",name," ",lab.backend.fiber_stats)
	return true
