extends SceneTree
const Fiber = preload("res://systems/character/groom/rendering/fiber_preview_mesh.gd")
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _test_mesh() -> void:
	var points := PackedVector3Array([Vector3.ZERO,Vector3(0,0.01,0),Vector3(0,0.02,0),Vector3(0,0.03,0)])
	var curves: Dictionary[int,PackedVector3Array] = {0:points}
	var built: Dictionary = Fiber.build(curves,4,0.00004)
	expect(built.get("fibers",0)==4 and built.vertices==48 and built.triangles==72,"Expected indexed tube topology")
	if built.is_empty():
		return
	var arrays: Array = built.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	expect(tangents.size()==vertices.size()*4,"Tangents per vertex")
	for i: int in vertices.size():
		var normal: Vector3 = normals[i]
		var tangent := Vector3(tangents[4*i],tangents[4*i+1],tangents[4*i+2])
		expect(vertices[i].is_finite() and absf(normal.length()-1.0)<0.001 and absf(normal.dot(tangent))<0.001,"Finite orthonormal frame")
	for i: int in range(0,indices.size(),3):
		var a: int = indices[i]
		var b: int = indices[i+1]
		var c: int = indices[i+2]
		var clockwise_normal: Vector3 = (vertices[c]-vertices[a]).cross(vertices[b]-vertices[a]).normalized()
		expect(clockwise_normal.dot(normals[a]+normals[b]+normals[c])>0.0,"Outward clockwise faces")
	var again: Dictionary = Fiber.build(curves,4,0.00004)
	expect(again.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==vertices,"Deterministic geometry")
	expect(curves[0]==points,"Source curves unchanged")
	expect(Fiber.build(curves,0,0.00004).is_empty() and Fiber.build(curves,9,0.00004).is_empty() and Fiber.build(curves,4,NAN).is_empty(),"Reject invalid budgets and radius")
	var oversized: Dictionary[int,PackedVector3Array] = {}
	var long := PackedVector3Array()
	for i: int in 64:
		long.append(Vector3(0,0.001*i,0))
	for id: int in 768:
		oversized[id] = long
	expect(Fiber.build(oversized,8,0.00004).is_empty(),"Vertex cap is explicit")
	var invalid: Dictionary[int,PackedVector3Array] = {0:PackedVector3Array([Vector3.ZERO,Vector3.INF,Vector3.UP,Vector3.DOWN])}
	var rejected: Dictionary = Fiber.build(invalid,1,0.00004)
	expect(rejected.get("skipped_roots",0)==1 and rejected.get("fibers",-1)==0,"Invalid root counted, not emitted")

func _run() -> void:
	_test_mesh()
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		quit(1)
		return
	var original: Dictionary = lab.identity.groom.to_dictionary()
	lab.fiber_toggle.button_pressed = true
	expect(lab.backend.fiber_node.visible and lab.backend.fiber_stats.fibers==3072,"Real scalp, four fibers per follicle")
	print("Fiber scalp stats ",lab.backend.fiber_stats)
	expect(lab.identity.groom.to_dictionary()==original,"Render preview not persisted")
	expect(lab.backend.fiber_material.anisotropy_enabled and lab.backend.fiber_material.anisotropy>0.0,"Actual lit anisotropy material")
	var initial_mesh: Mesh = lab.backend.fiber_node.mesh
	var selection: Array[int] = [0]
	lab.backend.set_selection(selection)
	expect(lab.backend.fiber_node.mesh==initial_mesh,"Selection does not rebuild fiber geometry")
	lab.fiber_color_picker.color = Color("#654321")
	lab.backend.set_fiber_color(lab.fiber_color_picker.color)
	expect(lab.backend.fiber_material.albedo_color.is_equal_approx(Color("#654321")) and lab.backend.fiber_node.mesh==initial_mesh,"Color updates material only")
	lab.backend.suspend_blend_preview(true)
	expect(not lab.backend.fiber_node.visible,"Render hidden during stroke")
	lab.backend.suspend_blend_preview(false)
	expect(lab.backend.fiber_node.visible,"Render returns on release")
	lab.sim_count.select(0)
	lab.sim_toggle.button_pressed = true
	expect(lab.backend.simulating() and not lab.backend.fiber_node.visible,"No false simulated fiber preview")
	lab.sim_toggle.button_pressed = false
	expect(lab.backend.fiber_node.visible,"Rest fiber preview returns")
	lab.fiber_toggle.button_pressed = false
	expect(not lab.backend.fiber_node.visible and lab.backend.posed_curves.size()==96,"Guide preview preserved")
	lab.queue_free()
	await process_frame
	print("Human groom fiber preview: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
