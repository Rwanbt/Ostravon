extends SceneTree

const Transport = preload("res://systems/character/groom/rendering/scalp_drape_transport.gd")
const Generator = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
var checks: int = 0
var failures: int = 0
var maximum_edge_error: float = 0.0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_synthetic()
	_actual()
	print("DRAPE_TRANSPORT_CPU checks=",checks," failures=",failures," max_edge_error_um=",maximum_edge_error*1000000.0)
	print("Drape transport: %d passed, %d failed" % [checks-failures, failures])
	quit(0 if failures==0 else 1)

func _old(points: PackedVector3Array,parent_normal: Vector3,root: Vector3,normal: Vector3,scale: float) -> PackedVector3Array:
	var rotation := Quaternion(parent_normal,normal)
	var generated := PackedVector3Array([root])
	for i: int in range(1,points.size()):
		generated.append(root+rotation*(points[i]-points[0])*scale)
	return generated

func _synthetic() -> void:
	var points := PackedVector3Array([Vector3(0,1.6,0),Vector3(0,1.603,0)])
	for i: int in range(2,60):
		var angle: float = lerpf(0.0,PI*0.88,smoothstep(0.0,0.2,float(i)/59.0))
		points.append(points[-1]+Vector3(sin(angle),cos(angle),0)*0.0045)
	var before: PackedVector3Array = points.duplicate()
	var root := Vector3(0.01,1.60,0.006)
	var normal: Vector3 = Vector3.UP.rotated(Vector3.FORWARD,0.7)
	for scale: float in [0.55,1.0,1.25]:
		var old: PackedVector3Array = _old(points,Vector3.UP,root,normal,scale)
		var zero: PackedVector3Array = Transport.transport(points,Vector3.UP,root,normal,scale,0.0)
		expect(old==zero,"Strength zero byte-identical to rigid")
		var result: PackedVector3Array = Transport.transport(points,Vector3.UP,root,normal,scale)
		if _verify(points,old,result,root,normal,scale):
			var reference_tip: Vector3 = root+(points[-1]-points[0])*scale
			var rigid_error: float = old[-1].distance_to(reference_tip)
			var corrected_error: float = result[-1].distance_to(reference_tip)
			expect(corrected_error<rigid_error*0.4,"Bounded proximal rotation removes distal fan-out")
			print("DRAPE_SYNTHETIC scale=",scale," rigid_tip_mm=",rigid_error*1000.0," corrected_tip_mm=",corrected_error*1000.0)
			var half: PackedVector3Array = Transport.transport(points,Vector3.UP,root,normal,scale,0.5)
			var expected: Vector3 = Quaternion.IDENTITY.slerp(Quaternion(Vector3.UP,normal),0.5)*(points[-1]-points[-2])*scale
			expect((half[-1]-half[-2]).distance_to(expected)<0.000002 and half[1]==old[1],"Intermediate strength and fixed root edge")
		expect(Transport.transport(points,Vector3.UP,root,Vector3.UP,scale)==_old(points,Vector3.UP,root,Vector3.UP,scale),"Identity fast path")
	expect(points==before,"Source unchanged")
	expect(Transport.transport(points,Vector3.UP,root,normal,1.0)==Transport.transport(points,Vector3.UP,root,normal,1.0),"Deterministic")
	for scale: float in [0.0,-0.5,INF,NAN,4.1]:
		expect(Transport.transport(points,Vector3.UP,root,normal,scale).is_empty(),"Reject invalid scale")
	for strength: float in [-0.1,1.1,NAN,INF]:
		expect(Transport.transport(points,Vector3.UP,root,normal,1.0,strength).is_empty(),"Reject invalid strength")
	expect(Transport.transport(points,Vector3.ZERO,root,normal,1.0).is_empty() and Transport.transport(points,Vector3.UP,root,Vector3.DOWN,1.0).is_empty(),"Reject invalid or incompatible normals")
	var bad: PackedVector3Array = points.duplicate()
	bad[5] = bad[4]
	expect(Transport.transport(bad,Vector3.UP,root,normal,1.0).is_empty(),"Reject duplicate edge")
	bad[5] = Vector3(NAN,0,0)
	expect(Transport.transport(bad,Vector3.UP,root,normal,1.0).is_empty(),"Reject nonfinite edge")

func _verify(points: PackedVector3Array,old: PackedVector3Array,result: PackedVector3Array,root: Vector3,normal: Vector3,scale: float) -> bool:
	if not expect(result.size()==points.size(),"Complete output"):
		return false
	expect(result[0]==root and result[1]==old[1] and (result[1]-root).dot(normal)>0.0,"Exact transported root and first edge")
	var arc: float = 0.0
	for i: int in range(1,points.size()):
		var edge: Vector3 = points[i]-points[i-1]
		var distance: float = edge.length()*scale
		var generated: Vector3 = result[i]-result[i-1]
		var error: float = absf(generated.length()-distance)
		maximum_edge_error = maxf(maximum_edge_error,error)
		expect(error<0.000002 and result[i].is_finite(),"Finite edge length preserved")
		if i>1 and arc+distance*0.5>=Transport.FADE_END_M:
			expect(generated.distance_to(edge*scale)<0.000002,"Distal world direction retained")
		arc += distance
	return true

func _actual() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	dna.set_morph("head_width",0.6)
	dna.set_morph("head_height",-0.45)
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(dna),"Actual fitted model"):
		model.free()
		return
	var roots := Roots.new()
	var body: MeshInstance3D = appearance.body_mesh()
	if not expect(roots.load_canonical(body.mesh),"Canonical roots"):
		model.free()
		return
	var fitted: Dictionary = roots.evaluate(body)
	var ids: Array[int] = []
	for id: int in range(0,fitted.positions.size(),24):
		ids.append(id)
	var local: Dictionary = Generator.generate(fitted,ids,0.28,2)
	if not expect(local.size()==ids.size(),"Actual wavy 28cm guides"):
		model.free()
		return
	var tested: int = 0
	var old_sum: float = 0.0
	var new_sum: float = 0.0
	for id: int in ids:
		var parent_normal: Vector3 = fitted.normals[id]
		var nearest: int = -1
		var best: float = INF
		for j: int in fitted.positions.size():
			var dot: float = parent_normal.dot(fitted.normals[j])
			if dot<0.45 or dot>0.95:
				continue
			var distance: float = fitted.positions[id].distance_to(fitted.positions[j])
			if distance<best:
				best = distance
				nearest = j
		if nearest<0 or best>0.035:
			continue
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		var points: PackedVector3Array = frame*local[id]
		var child_root: Vector3 = fitted.positions[nearest]
		var child_normal: Vector3 = fitted.normals[nearest]
		var old: PackedVector3Array = _old(points,parent_normal,child_root,child_normal,1.0)
		var result: PackedVector3Array = Transport.transport(points,parent_normal,child_root,child_normal,1.0)
		if _verify(points,old,result,child_root,child_normal,1.0):
			var reference: Vector3 = child_root+(points[-1]-points[0])
			old_sum += old[-1].distance_to(reference)
			new_sum += result[-1].distance_to(reference)
			tested += 1
	expect(tested>=16 and new_sum<old_sum*0.5,"Actual neighboring wavy guides reduce distal deviation")
	print("DRAPE_ACTUAL guides=",tested," rigid_mean_tip_mm=",old_sum/maxi(1,tested)*1000.0," transported_mean_tip_mm=",new_sum/maxi(1,tested)*1000.0)
	model.free()

func expect(ok: bool,message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok
