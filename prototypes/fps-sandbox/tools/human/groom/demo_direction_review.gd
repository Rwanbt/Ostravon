extends SceneTree
## Controlled reference vs authored directions; all candidates start with
## the same document. No writes to the user save path.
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
	root.title = "Ostravon · Groom Studio · direction capillaire"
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
	lab.fiber_count_menu.select(2)
	lab.fiber_width_menu.select(0)
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = true
	lab.fiber_toggle.button_pressed = true
	lab.hair_panel.enabled.button_pressed = true
	lab.backend.set_fiber_color(Color("#654321"))
	lab.workspace_panel.show_page(Workspace.Page.SCULPT)
	lab.direction_tool.open()
	await process_frame
	await process_frame
	var original: Dictionary = lab.identity.groom.to_dictionary()
	var top: int = 0
	for id: int in lab.backend.fitted.positions.size():
		if lab.backend.fitted.positions[id].y>lab.backend.fitted.positions[top].y:
			top = id
	for view: String in ["Top","Front","Left"]:
		if not await _capture("reference",view,0):
			quit(1)
			return
	var tool: Control = lab.direction_tool
	for item: Dictionary in [
		{"name":"direction","mode":0,"angle":35.0,"clockwise":true},
		{"name":"part","mode":1,"angle":35.0,"clockwise":true},
		{"name":"whorl-cw","mode":2,"angle":35.0,"clockwise":true},
		{"name":"whorl-ccw","mode":2,"angle":35.0,"clockwise":false}
	]:
		tool.center_id = top
		tool.mode.select(item.mode)
		tool.mode.item_selected.emit(item.mode)
		tool.radius.value = 75.0
		tool.angle.value = item.angle
		tool.width.value = 5.0
		tool.clockwise.button_pressed = item.clockwise
		if not tool.build_preview() or lab.identity.groom.to_dictionary()!=original:
			printerr("Candidate rejected: ",item.name," ",tool.info.text)
			quit(1)
			return
		var changed: int = tool.changes.size()
		if item.mode==1:
			lab.preview.view("Top")
			lab.frame_head()
			for i: int in 8:
				await process_frame
			await RenderingServer.frame_post_draw
			var ui: Image = root.get_texture().get_image()
			if ui==null or ui.save_png(output.path_join("part-editor.png"))!=OK:
				quit(1)
				return
		if not tool.apply():
			quit(1)
			return
		for view: String in (["Top","Front","Left"] if item.name!="whorl-ccw" else ["Top"]):
			if not await _capture(item.name,view,changed):
				quit(1)
				return
		lab.undo()
		if lab.identity.groom.to_dictionary()!=original:
			quit(1)
			return
	var file := FileAccess.open(output.path_join("direction-review.json"),FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"captures":manifest},"	"))
	file.close()
	print("DIRECTION REVIEW READY ",manifest.size()," comparisons")
	quit(0)

func _capture(name: String, view: String, changed: int) -> bool:
	lab.preview.view(view)
	lab.frame_head()
	for i: int in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var filename: String = name+"-"+view.to_lower()+".png"
	var image: Image = lab.preview.viewport.get_texture().get_image()
	if not lab.backend.fiber_node.visible or image==null or image.save_png(output.path_join(filename))!=OK:
		return false
	manifest.append({"file":filename,"changed_guides":changed,"stats":lab.backend.fiber_stats.duplicate(true),"camera":str(lab.preview.camera.global_transform),"dimensions":[image.get_width(),image.get_height()]})
	print("CAPTURE ",filename," changed=",changed," fibers=",lab.backend.fiber_stats.get("fibers",0))
	return true
