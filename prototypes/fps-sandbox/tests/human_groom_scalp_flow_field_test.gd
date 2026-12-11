extends SceneTree

const Flow = preload("res://systems/character/groom/rendering/scalp_flow_field.gd")
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok


func _run() -> void:
	_synthetic()
	_anatomical()
	print("Human groom scalp flow field: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _labels(count: int, value: int = 0) -> Dictionary:
	var labels: Dictionary = {}
	for id: int in count:
		labels[id] = value
	return labels


func _up(count: int) -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize(count)
	normals.fill(Vector3.UP)
	return normals


func _l1(a: Dictionary,b: Dictionary) -> float:
	var difference: float = 0.0
	for id: int in a:
		difference += absf(a[id]-b.get(id,0.0))
	for id: int in b:
		if not a.has(id):
			difference += absf(b[id])
	return difference


func _verify(stencil: Dictionary, root: Vector3, normal: Vector3, parent: int, points: PackedVector3Array, normals: PackedVector3Array, labels: Dictionary) -> bool:
	if stencil.is_empty() or stencil.size()>6 or not stencil.has(parent):
		return false
	var sum: float = 0.0
	for id: Variant in stencil:
		if not id is int or id<0 or id>=points.size() or labels[id]!=labels[parent]:
			return false
		if root.distance_to(points[id])>=Flow.SUPPORT_M or normal.dot(normals[id])<=0.0:
			return false
		var weight: float = stencil[id]
		if not is_finite(weight) or weight<=0.0 or weight>1.0:
			return false
		sum += weight
	return absf(sum-1.0)<0.00000001


func _synthetic() -> void:
	# Two competing nearest parents and an exchange between the sixth and
	# seventh nearest roots. The latter must fade to zero at the exchange.
	var points := PackedVector3Array([
		Vector3(-0.003,0,0),Vector3(0.003,0,0),
		Vector3(0,0,0.006),Vector3(0,0,-0.006),Vector3(0,0,0.009),
		Vector3(-0.012,0,0),Vector3(0.012,0,0),
		Vector3(0,0,-0.035)])
	var normals: PackedVector3Array = _up(points.size())
	var labels: Dictionary = _labels(points.size(),-7)
	var flow := Flow.new()
	if not expect(flow.configure(points,normals,labels),"Configure synthetic field"):
		return
	for id: int in points.size():
		expect(flow.weights(points[id],normals[id],id)=={id:1.0},"Exact guide identity")
	var center: Dictionary = flow.weights(Vector3.ZERO,Vector3.UP,0)
	expect(center==flow.weights(Vector3.ZERO,Vector3.UP,1),"Same query independent of tied compatible parent")
	expect(center.size()==5 and not center.has(5) and not center.has(6),"Exchanging neighbors vanish at cutoff")
	expect(_verify(center,Vector3.ZERO,Vector3.UP,0,points,normals,labels),"Finite normalized compact stencil")
	var left: Dictionary = flow.weights(Vector3(-0.000001,0,0),Vector3.UP,0)
	var right: Dictionary = flow.weights(Vector3(0.000001,0,0),Vector3.UP,1)
	var delta: float = _l1(left,right)
	expect(delta<0.002 and left.has(5) and right.has(6),"Continuous parent and sixth-neighbor boundary")
	var far_left: Dictionary = flow.weights(Vector3(-0.0001,0,0),Vector3.UP,0)
	var far_right: Dictionary = flow.weights(Vector3(0.0001,0,0),Vector3.UP,1)
	expect(delta<_l1(far_left,far_right)*0.02,"Numerical convergence at boundary")
	print("Synthetic parent/cutoff boundary L1 at 2um=",delta," at 200um=",_l1(far_left,far_right))
	var close: Dictionary = flow.weights(points[0]+Vector3(0.000001,0,0),Vector3.UP,0)
	expect(close[0]>0.99999,"Shepard converges to exact root")
	expect(flow.weights(Vector3(0.1,0,0),Vector3.UP,0).is_empty(),"Reject outside support")
	expect(flow.weights(Vector3.ZERO,Vector3.ZERO,0).is_empty() and flow.weights(Vector3.ZERO,Vector3.DOWN,0).is_empty(),"Reject invalid or opposite parent normal")
	var original: Dictionary = flow.weights(Vector3.ZERO,Vector3.UP,0)
	labels[0]=1.5
	expect(not flow.configure(points,normals,labels) and flow.weights(Vector3.ZERO,Vector3.UP,0)==original,"Invalid config atomic")
	labels[0]=-7
	var duplicate: PackedVector3Array = points.duplicate()
	duplicate[1]=duplicate[0]
	expect(not flow.configure(duplicate,normals,labels),"Reject ambiguous exact guide locations")
	var invalid: PackedVector3Array = normals.duplicate()
	invalid[3]=Vector3.INF
	expect(not flow.configure(points,invalid,labels),"Reject nonfinite normal")
	var partition: Dictionary = labels.duplicate()
	partition[1]=99
	partition[6]=99
	normals[2]=Vector3.DOWN
	expect(flow.configure(points,normals,partition),"Partition and normal fixture")
	var separated: Dictionary = flow.weights(Vector3.ZERO,Vector3.UP,0)
	expect(_verify(separated,Vector3.ZERO,Vector3.UP,0,points,normals,partition),"Only compatible partition and hemisphere")
	expect(not separated.has(1) and not separated.has(2) and not separated.has(6),"No cross-partition or opposite-normal influence")
	var other: Dictionary = flow.weights(Vector3.ZERO,Vector3.UP,1)
	expect(other.size()==2 and other.has(1) and other.has(6),"Separate label uses its own compatible field")
	partition[0]=1234
	expect(flow.configure(points,normals,partition) and flow.weights(Vector3.ZERO,Vector3.UP,0)=={0:1.0},"Isolated label does not borrow other flow")
	# Input containers are copied; caller changes do not mutate the field.
	points[0]=Vector3.INF
	partition[0]=99
	expect(flow.weights(Vector3.ZERO,Vector3.UP,0)=={0:1.0},"Configured field independent of caller containers")
	_support_boundary()


func _support_boundary() -> void:
	var points := PackedVector3Array([Vector3.ZERO,Vector3(0.024,0,0)])
	var flow := Flow.new()
	expect(flow.configure(points,_up(2),_labels(2)),"Compact support fixture")
	var boundary: Vector3 = Vector3(-0.001,0,0)
	var outside: Dictionary = flow.weights(boundary-Vector3(0.000001,0,0),Vector3.UP,0)
	var inside: Dictionary = flow.weights(boundary+Vector3(0.000001,0,0),Vector3.UP,0)
	expect(outside=={0:1.0} and inside.has(1) and inside[1]<0.000001,"Smooth outer support cutoff")


func _anatomical() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	if not expect(appearance.bind_model(model) and appearance.apply(dna),"Anatomical model"):
		model.queue_free()
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var canonical := Roots.new()
	if not expect(canonical.load_canonical(body.mesh),"Canonical roots"):
		model.queue_free()
		return
	var fitted: Dictionary = canonical.evaluate(body)
	var points: PackedVector3Array = fitted.positions
	var normals: PackedVector3Array = fitted.normals
	var samples := Samples.new()
	if not expect(samples.configure(body.mesh,points,24576),"Actual independent surface samples"):
		model.queue_free()
		return
	var dense: Dictionary = samples.evaluate(body)
	if not expect(not dense.is_empty(),"Actual sample evaluation"):
		model.queue_free()
		return
	var labels: Dictionary = _labels(points.size())
	var flow := Flow.new()
	var start: int = Time.get_ticks_usec()
	if not expect(flow.configure(points,normals,labels),"Actual canonical flow configuration"):
		model.queue_free()
		return
	print("Scalp flow configure 768 ms=",float(Time.get_ticks_usec()-start)/1000.0)
	var roots_ok: bool = true
	for id: int in points.size():
		roots_ok = roots_ok and flow.weights(points[id],normals[id],id)=={id:1.0}
	expect(roots_ok,"All canonical roots preserve exact authored value")
	var sample_positions: PackedVector3Array = dense.positions
	var sample_normals: PackedVector3Array = dense.normals
	var parents: PackedInt32Array = dense.parents
	var stencils: Array[Dictionary] = []
	stencils.resize(sample_positions.size())
	start = Time.get_ticks_usec()
	for i: int in sample_positions.size():
		stencils[i] = flow.weights(sample_positions[i],sample_normals[i],parents[i])
	var elapsed: float = float(Time.get_ticks_usec()-start)/1000.0
	var count_sum: int = 0
	var minimum: int = 6
	var max_parent_distance: float = 0.0
	var min_alignment: float = 1.0
	var all_valid: bool = true
	var multi: int = 0
	for i: int in stencils.size():
		var stencil: Dictionary = stencils[i]
		var parent: int = parents[i]
		all_valid = all_valid and _verify(stencil,sample_positions[i],sample_normals[i],parent,points,normals,labels)
		count_sum += stencil.size()
		minimum = mini(minimum,stencil.size())
		multi += int(stencil.size()>1)
		max_parent_distance = maxf(max_parent_distance,sample_positions[i].distance_to(points[parent]))
		min_alignment = minf(min_alignment,sample_normals[i].dot(normals[parent]))
	expect(all_valid,"Every actual sample has a valid normalized compact parent-inclusive stencil")
	expect(multi>sample_positions.size()*0.99,"Not nearest-only on actual scalp")
	print("Scalp flow 24576 weights ms=",elapsed," avg neighbors=",float(count_sum)/stencils.size()," min=",minimum," multiple=",multi," max parent distance mm=",max_parent_distance*1000," min parent normal dot=",min_alignment)
	_actual_boundaries(flow,points,normals)
	for id: int in points.size():
		labels[id] = 2 if points[id].x>=0.0 else 1
	expect(flow.configure(points,normals,labels),"Actual left/right partition")
	all_valid=true
	for i: int in sample_positions.size():
		var stencil: Dictionary = flow.weights(sample_positions[i],sample_normals[i],parents[i])
		all_valid = all_valid and _verify(stencil,sample_positions[i],sample_normals[i],parents[i],points,normals,labels)
	expect(all_valid,"All actual samples retain partition and valid parents")
	model.queue_free()


func _nearest(point: Vector3, points: PackedVector3Array) -> int:
	var best: int = 0
	var distance: float = INF
	for id: int in points.size():
		var candidate: float = point.distance_squared_to(points[id])
		if candidate<distance:
			distance = candidate
			best = id
	return best


func _actual_boundaries(flow: Flow, points: PackedVector3Array, normals: PackedVector3Array) -> void:
	var tested: int = 0
	var worst: float = 0.0
	for first: int in range(0,points.size(),7):
		var second: int = -1
		var distance: float = INF
		for id: int in points.size():
			if id==first:
				continue
			var d: float = points[first].distance_squared_to(points[id])
			if d<distance:
				distance=d
				second=id
		var middle: Vector3 = (points[first]+points[second])*0.5
		var axis: Vector3 = (points[second]-points[first]).normalized()
		var normal: Vector3 = (normals[first]+normals[second]).normalized()
		var a: Vector3 = middle-axis*0.000001
		var b: Vector3 = middle+axis*0.000001
		if _nearest(a,points)!=first or _nearest(b,points)!=second:
			continue
		var left: Dictionary = flow.weights(a,normal,first)
		var right: Dictionary = flow.weights(b,normal,second)
		if left.is_empty() or right.is_empty():
			continue
		var delta: float = _l1(left,right)
		worst=maxf(worst,delta)
		tested+=1
	expect(tested>=50 and worst<0.01,"Actual compatible nearest-parent boundaries continuous at 2um")
	print("Scalp actual Voronoi boundaries=",tested," worst L1 at 2um=",worst)
