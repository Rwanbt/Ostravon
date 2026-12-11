extends SceneTree

const MODEL: PackedScene=preload("res://assets/characters/human/human_foundation.glb")
const DNA=preload("res://systems/character/human_dna.gd")
const Appearance=preload("res://systems/character/human_appearance.gd")
const Roots=preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Mask=preload("res://systems/character/groom/anatomy/scalp_mask.gd")
const Legacy=preload("res://systems/character/groom/legacy/hair_roots.gd")
const LAB: PackedScene=preload("res://labs/character_lab/scalp_review/scalp_review.tscn")
var checks: int=0
var failures: int=0
func _initialize() -> void:
	_run.call_deferred()
func expect(ok: bool,message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",message)
func _run() -> void:
	var model: Node3D=MODEL.instantiate()
	root.add_child(model)
	var appearance: RefCounted=Appearance.new()
	var dna: RefCounted=DNA.new()
	if not appearance.bind_model(model) or not appearance.apply(dna):
		printerr("Cannot bind human")
		quit(1)
		return
	var body: MeshInstance3D=appearance.body_mesh()
	var roots:=Roots.new()
	if not roots.load_canonical(body.mesh):
		printerr("Cannot load canonical table")
		quit(1)
		return
	var neutral: Dictionary=roots.evaluate(body)
	expect(neutral.positions.size()==768,"768 persistent follicle IDs")
	var regenerated:=Roots.new()
	expect(regenerated.build(body.mesh,768),"Reproduce sampling")
	expect(roots.triangles==regenerated.triangles and roots.weights==regenerated.weights,"Deterministic table")
	var legacy: RefCounted=Legacy.shared()
	var old_outside: int=0
	for i: int in Legacy.COUNTS[0]:
		if Mask.signed_margin(legacy.base_positions[i])<0.0:
			old_outside+=1
	var min_margin: float=INF
	var front_min: float=INF
	for point: Vector3 in neutral.positions:
		min_margin=minf(min_margin,Mask.signed_margin(point))
		expect(Mask.signed_margin(point)>=0.0,"Root inside candidate mask")
		if absf(point.x)<0.035 and point.z>0.10:
			front_min=minf(front_min,point.y)
	expect(front_min>1.60 and front_min<INF,"Conservative central frontal boundary")
	print("Scalp comparison: legacy outside candidate mask=",old_outside,"/",Legacy.COUNTS[0],"; new outside=0/768; minimum central front y=",front_min," margin=",min_margin)
	var arrays: Array=body.mesh.surface_get_arrays(0)
	var vertex_normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	for i: int in roots.weights.size():
		var w: Vector3=roots.weights[i]
		var normal: Vector3=(vertex_normals[roots.triangles[i*3]]*w.x+vertex_normals[roots.triangles[i*3+1]]*w.y+vertex_normals[roots.triangles[i*3+2]]*w.z).normalized()
		expect(neutral.normals[i].dot(normal)>0.0,"Outward facing root normal")
	var wire: Dictionary=roots.to_dictionary()
	var parsed:=Roots.new()
	expect(parsed.read_dictionary(JSON.parse_string(JSON.stringify(wire,"",true,true)),body.mesh),"Exact topology and table round trip")
	var malformed: Dictionary=wire.duplicate(true)
	malformed.mesh_sha256="bad"
	expect(not parsed.read_dictionary(malformed,body.mesh),"Reject incompatible body topology")
	malformed=wire.duplicate(true)
	malformed.roots[0][0]=-1
	expect(not parsed.read_dictionary(malformed,body.mesh),"Reject invalid vertex")
	malformed=wire.duplicate(true)
	malformed.roots[0][3]=NAN
	expect(not parsed.read_dictionary(malformed,body.mesh),"Reject nonfinite weight")
	malformed=wire.duplicate(true)
	malformed.roots[1]=malformed.roots[0].duplicate()
	expect(not parsed.read_dictionary(malformed,body.mesh),"Reject duplicate root")
	for morphs: Dictionary in [{"height":-0.8,"head_width":0.6},{"height":0.8,"head_height":-0.45,"weight":0.45},{"gender":-0.7,"head_width":-0.6}]:
		dna=DNA.new()
		for key: String in morphs:
			expect(dna.set_morph(key,morphs[key]),"Valid fixture morph")
		expect(appearance.apply_anatomy(dna),"Fit canonical body")
		var fitted: Dictionary=roots.evaluate(body)
		expect(not fitted.is_empty() and fitted.positions!=neutral.positions,"Anatomical roots follow morphs")
		for i: int in roots.weights.size():
			expect(fitted.positions[i].is_finite() and is_equal_approx(fitted.normals[i].length(),1.0),"Finite morph root")
		expect(roots.triangles==regenerated.triangles and roots.weights==regenerated.weights,"Stable IDs after morphology")
	model.queue_free()
	var lab: Control=LAB.instantiate()
	root.add_child(lab)
	await process_frame
	expect(lab.ready_for_review and lab.markers.multimesh.instance_count==768,"Review scene starts")
	lab.preview.view("Top")
	expect(lab.preview.pitch>1.5,"Review accessible from above")
	lab.queue_free()
	await process_frame
	print("Human groom scalp: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
