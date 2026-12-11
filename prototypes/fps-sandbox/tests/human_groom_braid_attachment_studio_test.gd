extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Gather = preload("res://systems/character/groom/editing/guide_gather.gd")
const Braid = preload("res://systems/character/groom/editing/guide_braid.gd")
const AttachmentFixture = preload("res://tests/human_groom_attachment_test.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _install(lab: Control, document: Set, ids: Array[int], name: String) -> bool:
	lab._prepare_group_edit()
	lab.identity.groom.curves = document
	lab.editor.bind(document)
	lab.brush.selected = ids.duplicate()
	if not lab._refresh():
		return false
	lab.group_panel.name_field.text = name
	return lab.group_panel.create_group()

func _test_attachment(lab: Control) -> void:
	var ids: Array[int] = AttachmentFixture._choose_roots(lab.backend.fitted)
	var document: Set = AttachmentFixture._gathered_document(lab.backend.fitted,ids)
	expect(ids.size()==2 and document.count()==2,"Real scalp attachment fixture")
	if not _install(lab,document,ids,"Attache test"):
		expect(false,"Install gathered group")
		return
	var before: Dictionary = lab.identity.groom.to_dictionary()
	var fraction: float = -1.0
	for i: int in range(25,101):
		var f: float = float(i)/100.0
		if Gather.handle_index(document.points(ids[0]),f)==AttachmentFixture.HANDLE and Gather.handle_index(document.points(ids[1]),f)==AttachmentFixture.HANDLE:
			fraction = f
			break
	expect(fraction>0.0,"Common arc fraction for authored attachment")
	expect(not lab._braid_group(1,0.005) and lab.identity.groom.to_dictionary()==before,"Two-guide group refuses braid atomically")
	lab.surface_toggle.button_pressed = true
	if not lab._start_attachment(fraction):
		expect(false,"Start attachment through lab: "+lab.status.text)
		return
	expect(lab.backend.dynamics.attachment_enabled() and not lab.is_processing(),"Manual attached diagnostic")
	expect(not lab.group_panel.attachment_step_button.disabled and lab.motion_toggle.disabled,"Static surface controls")
	for step: int in 8:
		lab._step_attachment()
		expect(lab.backend.simulating(),"Actual attached step "+str(step))
		if not lab.backend.simulating():
			print(lab.status.text)
			break
		var m: Dictionary = lab.backend.dynamics.attachment_metrics()
		expect(m.valid and m.converged and m.max_pair_distance_m<=0.0005,"Bounded joint residual")
	expect(lab.metrics_label.text.contains("Pénétration locale") and lab.metrics_label.text.contains("Inconnus"),"Independent collision diagnostics")
	expect(lab.identity.groom.to_dictionary()==before,"Simulation preserves saved document")
	lab._stop_physics()
	expect(not lab.backend.dynamics.attachment_enabled() and lab.group_panel.attachment_step_button.disabled,"Stopping releases joint")
	lab.surface_toggle.button_pressed = false

func _braid_fixture(lab: Control) -> Dictionary:
	# Three real follicle frames and synthetic straight 32cm guides aligned
	# with the crown flow. This is a geometric authoring fixture, not a haircut.
	var fitted: Dictionary = lab.backend.fitted
	var a: int = 0
	for i: int in fitted.positions.size():
		if fitted.positions[i].y>fitted.positions[a].y:
			a = i
	var nearby: Array[int] = []
	for i: int in fitted.positions.size():
		var distance: float = fitted.positions[a].distance_to(fitted.positions[i])
		if distance>=0.004 and distance<=0.025 and fitted.normals[a].dot(fitted.normals[i])>0.9:
			nearby.append(i)
	var attempts: int = 0
	for b: int in nearby:
		for c: int in nearby:
			if b>=c:
				continue
			var ids: Array[int] = [a,b,c]
			ids.sort()
			var sources: Array = []
			var frames: Array = []
			var document := Set.new()
			for id: int in ids:
				var frame: Transform3D = lab.backend.follicle_frame(id)
				var axis: Vector3 = frame.basis.inverse()*fitted.normals[a]
				var points := PackedVector3Array([Vector3.ZERO,Vector3(0,0.32/48.0,0)])
				for i: int in range(2,49):
					points.append(points[-1]+axis*(0.32/48.0))
				document.replace(id,points)
				sources.append(points)
				frames.append(frame)
			attempts += 1
			var result: Dictionary = Braid.braid(sources,frames,Vector3.ZERO,2,0.006)
			if not result.is_empty():
				print("Real-root braid fixture ids=",ids," attempts=",attempts)
				return {"document":document,"ids":ids,"result":result}
			if attempts>=100:
				return {}
	return {}

func _test_braid(lab: Control) -> void:
	var fixture: Dictionary = _braid_fixture(lab)
	expect(not fixture.is_empty(),"A reachable braid on real crown follicle frames")
	if fixture.is_empty():
		return
	var ids: Array[int] = fixture.ids
	if not _install(lab,fixture.document,ids,"Tresse test"):
		expect(false,"Install braid group")
		return
	var original: Dictionary = lab.identity.groom.to_dictionary()
	expect(lab._braid_group(2,0.006),"Braid group action")
	var changed: Dictionary = lab.identity.groom.to_dictionary()
	expect(changed!=original,"Braid persists authored curves")
	for index: int in ids.size():
		expect(lab.identity.groom.curves.points(ids[index])==fixture.result.curves[index],"UI commits verified braid geometry")
	expect(lab.save_groom(),"Braid save")
	lab.undo()
	expect(lab.identity.groom.to_dictionary()==original,"Braid undo exact")
	lab.redo()
	expect(lab.identity.groom.to_dictionary()==changed,"Braid redo exact")
	lab.undo()
	expect(lab.load_groom() and lab.identity.groom.to_dictionary()==changed,"Braid reload exact")

func _run() -> void:
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		quit(1)
		return
	_test_attachment(lab)
	_test_braid(lab)
	lab.queue_free()
	await process_frame
	print("Human groom braid attachment studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
