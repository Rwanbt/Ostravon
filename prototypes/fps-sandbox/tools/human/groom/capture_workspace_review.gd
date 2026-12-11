extends SceneTree
## Capture the new UI after a real three-group editing workflow. Optional
## interactive mode leaves the full 96-guide lab open in isolated user data.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
var lab: Control
var output: String

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		quit(1)
		return
	root.title = "Ostravon · Groom Studio · nouvel atelier"
	root.size = Vector2i(1280,720)
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		quit(1)
		return
	if not await _capture("sculpt-1280"):
		quit(1)
		return
	lab.workspace_panel.show_page(Workspace.Page.GROUPS)
	await process_frame
	await process_frame
	lab.radius_slider.value = 25.0
	for name: String in ["Frange","Côté","Sommet"]:
		lab.group_panel.new_group()
		var excluded: Array[int] = []
		for group: Dictionary in lab.identity.groom.curves.groups().values():
			excluded.append_array(group.members)
		var point: Vector2 = _contact(excluded)
		if not point.is_finite():
			quit(1)
			return
		lab._start_stroke(point)
		lab._finish_stroke(true)
		lab.group_panel.name_field.text = name
		if not lab.group_panel.create_group():
			quit(1)
			return
	lab.group_panel.new_group()
	lab.status.text = "Exemple : trois groupes enregistrés. Peignez les guides libres pour créer un autre groupe."
	if not await _capture("groups-1280"):
		quit(1)
		return
	lab.group_panel.group_list.select(0)
	lab.group_panel.group_list.item_selected.emit(0)
	if not await _capture("group-active-1280"):
		quit(1)
		return
	lab.group_panel.new_group()
	root.size = Vector2i(1152,648)
	lab.size = Vector2(1152,648)
	await process_frame
	await process_frame
	if not await _capture("groups-1152"):
		quit(1)
		return
	for page: int in [Workspace.Page.START,Workspace.Page.RENDER,Workspace.Page.PHYSICS,Workspace.Page.BODY]:
		lab.workspace_panel.show_page(page)
		if not await _capture(Workspace.LABELS[page]+"-1152"):
			quit(1)
			return
	lab.workspace_panel.show_page(Workspace.Page.GROUPS)
	root.size = Vector2i(1280,720)
	lab.size = Vector2(1280,720)
	print("WORKSPACE READY guides=",lab.identity.groom.curves.count()," groups=",lab.identity.groom.curves.groups().size())
	if "--interactive" not in OS.get_cmdline_user_args():
		quit(0)
	else:
		root.grab_focus()

func _contact(excluded: Array[int]) -> Vector2:
	for id: int in lab.backend.posed_curves:
		if excluded.has(id):
			continue
		var points: PackedVector3Array = lab.backend.posed_curves[id]
		var point: Vector2 = lab.preview.camera.unproject_position(lab.backend.body.to_global(points[points.size()/2]))
		var hits: Dictionary = lab._hits(point)
		if not hits.has(id) or hits[id].falloff<0.7:
			continue
		var clean: bool = true
		for candidate: int in hits:
			if excluded.has(candidate):
				clean = false
				break
		if clean:
			return point
	return Vector2.INF

func _capture(name: String) -> bool:
	for i: int in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var ok: bool = image!=null and image.save_png(output.path_join(name+".png"))==OK
	print("CAPTURE ",name," ",ok)
	return ok
