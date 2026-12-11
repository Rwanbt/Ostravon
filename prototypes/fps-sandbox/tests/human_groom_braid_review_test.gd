extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_braid_example.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _run() -> void:
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	var example: Dictionary = Example.create(lab.backend) if lab.ready_for_review else {}
	if example.is_empty():
		printerr("No qualified example")
		quit(1)
		return
	lab.identity.groom.curves = example.document
	lab.editor.bind(example.document)
	lab.brush.selected.clear()
	expect(lab._refresh(),"Install example")
	lab.group_panel.precision_selection.button_pressed = true
	expect(lab.tool==8,"Precision selects the selection tool")
	var original: Dictionary = lab.identity.groom.to_dictionary()
	lab.braid_view.ids.assign(example.ids)
	lab.braid_view.update(lab.backend)
	lab.braid_view.frame_selection(lab.backend,lab.preview)
	await process_frame
	await process_frame
	var contact: Vector2 = Vector2.INF
	for id: int in example.ids:
		var points: PackedVector3Array = lab.backend.posed_curves[id]
		var point: Vector2 = lab.preview.camera.unproject_position(lab.backend.body.to_global(points[points.size()/2]))
		var hits: Dictionary = lab._hits(point)
		if hits.has(id):
			contact = point
			break
	expect(contact.is_finite(),"Visible strand contact")
	if contact.is_finite():
		lab._start_stroke(contact)
		expect(lab.brush.selected.size()==1,"Single click selects only one guide")
		lab._start_stroke(contact)
		expect(lab.brush.selected.is_empty(),"Second click toggles guide off")
	expect(lab.identity.groom.to_dictionary()==original,"Selection does not alter saved groom")
	lab.brush.selected.assign(example.ids)
	expect(lab._braid_selection(3,0.006),"Direct braid without creating a group")
	var braided: Dictionary = lab.identity.groom.to_dictionary()
	expect(braided!=original and lab.identity.groom.curves.groups().is_empty(),"Changes actual curves only")
	expect(lab.braid_view.nodes.size()==3 and lab.braid_view.ids.size()==3,"Three actual colored meshes")
	for node: MeshInstance3D in lab.braid_view.nodes:
		expect(node.mesh.get_surface_count()==1 and node.visible,"Renderable strand")
	lab.undo()
	expect(lab.identity.groom.to_dictionary()==original and lab.braid_view.nodes.size()==3,"Undo updates inspection")
	lab.redo()
	expect(lab.identity.groom.to_dictionary()==braided and lab.braid_view.nodes.size()==3,"Redo updates inspection")
	lab.group_panel.clear_selection()
	expect(lab.braid_view.nodes.is_empty(),"Clear selection removes overlay")
	lab.brush.selected.assign(example.ids)
	lab._inspect_braid()
	expect(lab.braid_view.nodes.size()==3,"Inspect again")
	lab.sim_count.select(0)
	lab.sim_toggle.button_pressed = true
	expect(lab.braid_view.nodes.is_empty(),"No stale inspection during simulation")
	lab._stop_physics()
	lab.queue_free()
	await process_frame
	print("Human groom braid review: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
