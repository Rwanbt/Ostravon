extends SceneTree

const Bundle = preload("res://systems/character/groom/editing/guide_bundle_braid.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const DNA = preload("res://systems/character/human_dna.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const RADIUS: float = 0.006
const BUNDLES: Array = [[0,1],[2,3],[4,5]]
const DIRECTION: Vector3 = Vector3(0,-0.62,-0.78)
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


func _straight(axis: Vector3, length: float, segments: int) -> PackedVector3Array:
	var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*length/segments])
	for index: int in range(2,segments+1):
		points.append(points[-1]+axis*length/segments)
	return points


func _synthetic() -> Dictionary:
	var data: Dictionary = {"sources":{},"frames":{}}
	var rotation := Basis(Vector3(0.3,0.7,0.2).normalized(),0.71)
	for group: int in 3:
		for member: int in 2:
			var id: int = group*2+member
			var offset := Vector3((group-1)*0.008+(member-0.5)*0.002,member*0.001,member*0.0007)
			data.frames[id] = Transform3D(rotation,Vector3(0.2,1.6,-0.1)+rotation*offset)
			data.sources[id] = _straight(Vector3.UP,0.32+0.002*id,48+id)
	return data


func _run() -> void:
	var data: Dictionary = _synthetic()
	var original: Dictionary = data.duplicate(true)
	var result: Dictionary = Bundle.braid(data,BUNDLES,3,RADIUS)
	if expect(not result.is_empty(),"Six independently sampled guides, three bundles"):
		_verify(data,BUNDLES,result,3,RADIUS)
		expect(result==Bundle.braid(data,BUNDLES,3,RADIUS),"Deterministic output")
		expect(result==Bundle.braid(data,[[1,0],[3,2],[5,4]],3,RADIUS),"Member ordering does not alter output")
		expect(data==original,"Input immutable")
	var unequal: Array = [[0],[2,3],[4,5]]
	var unequal_result: Dictionary = Bundle.braid(data,unequal,2,RADIUS)
	if expect(not unequal_result.is_empty(),"Unequal bundle sizes and two turns"):
		_verify(data,unequal,unequal_result,2,RADIUS)
	_rejections(data,original)
	_anatomical()
	print("Human groom bundle braid: %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)


func _verify(data: Dictionary, bundles: Array, result: Dictionary, turns: int, radius: float) -> void:
	var lines: Dictionary = {}
	var basis := Basis(result.side,result.depth,result.axis)
	var max_error: float = 0.0
	for group: Array in bundles:
		for id: int in group:
			var local: PackedVector3Array = result.changes[id]
			var source: PackedVector3Array = data.sources[id]
			var frame: Transform3D = data.frames[id]
			expect(local.size()==source.size() and Set.valid_curve(id,local),"Document-valid topology")
			expect(local[0]==source[0] and local[1]==source[1],"Exact local pins")
			var line := PackedVector3Array()
			for index: int in range(1,local.size()):
				var error: float = absf(local[index].distance_to(local[index-1])-source[index].distance_to(source[index-1]))
				max_error = maxf(max_error,error)
				expect(error<=0.000002,"Authored edge <=2µm")
				line.append(basis.transposed()*(frame*local[index]-result.origin))
			lines[id] = line
	expect(result.changes.size()==lines.size(),"Only assigned guides change")
	expect(result.crossings==turns*2,"Bundle event count")
	var measured: Dictionary = _verify_crossings(bundles,lines,result,turns,radius)
	expect(measured.count==result.pair_crossings,"Pair crossing metrics agree")
	expect(absf(measured.gap-result.min_depth_gap_m)<0.000002,"Independent minimum depth agrees")
	expect(absf(max_error-result.max_segment_error_m)<0.000001,"Independent length metric agrees")
	print("Bundle braid: guides=",lines.size()," crossings=",measured.count," min_gap_mm=",measured.gap*1000," max_error_um=",max_error*1000000," span_m=",result.end_m-result.start_m)


func _verify_crossings(bundles: Array, lines: Dictionary, result: Dictionary, turns: int, radius: float) -> Dictionary:
	# Explicit reference permutation: 0 over 1, 2 over 0, 1 over 2,
	# 0 over 1, 2 over 0, 1 over 2, repeating.
	var phases: Array = [[0,1,0],[0,2,2],[1,2,1],[0,1,0],[0,2,2],[1,2,1]]
	var pitch: float = (result.end_m-result.start_m)/(turns*2)
	var count: int = 0
	var gap: float = INF
	for first: int in 3:
		for second: int in range(first+1,3):
			var expected: Array = []
			for index: int in turns*2:
				var phase: Array = phases[index%6]
				if phase[0]==first and phase[1]==second:
					expected.append([index,phase[2]])
			for a: int in bundles[first]:
				for b: int in bundles[second]:
					var crossings: Array[Dictionary] = _intersections(lines[a],lines[b])
					expect(crossings.size()==expected.size(),"Every cross-bundle pair has exactly its own crossings")
					count += crossings.size()
					for index: int in mini(crossings.size(),expected.size()):
						var hit: Dictionary = crossings[index]
						gap = minf(gap,absf(hit.depth))
						expect((hit.depth>0.0)==(expected[index][1]==first),"Actual over/under topology")
						expect(absf(hit.depth)>=radius*0.4,"Actual depth gap")
						expect(absf((hit.z-result.start_m)/pitch-(expected[index][0]+0.5))<=0.2,"Actual crossing phase")
	return {"count":count,"gap":gap}


# Independent geometric segment intersection, rather than the production axial
# knot sweep. The shared lead-in and tails are included.
func _intersections(a: PackedVector3Array, b: PackedVector3Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i: int in range(1,a.size()):
		var p: Vector3 = a[i-1]
		var q: Vector3 = a[i]
		for j: int in range(1,b.size()):
			var r: Vector3 = b[j-1]
			var s: Vector3 = b[j]
			var hit: Variant = Geometry2D.segment_intersects_segment(Vector2(p.x,p.z),Vector2(q.x,q.z),Vector2(r.x,r.z),Vector2(s.x,s.z))
			if hit==null:
				continue
			var z: float = hit.y
			var depth: float = lerpf(p.y,q.y,(z-p.z)/(q.z-p.z))-lerpf(r.y,s.y,(z-r.z)/(s.z-r.z))
			var duplicate: bool = false
			for old: Dictionary in result:
				if absf(old.z-z)<0.000001:
					duplicate = true
			if not duplicate:
				result.append({"z":z,"depth":depth})
	result.sort_custom(func(a_hit: Dictionary,b_hit: Dictionary) -> bool: return a_hit.z<b_hit.z)
	return result


func _rejections(data: Dictionary, original: Dictionary) -> void:
	expect(Bundle.braid(data,[[0,1],[2,3],[]],3,RADIUS).is_empty(),"Reject empty bundle")
	expect(Bundle.braid(data,[[0,1],[1,3],[4,5]],3,RADIUS).is_empty(),"Reject duplicate root")
	expect(Bundle.braid(data,[[0,1],[2,3],[4,9]],3,RADIUS).is_empty(),"Reject absent guide")
	expect(Bundle.braid(data,[[0,3],[1,2],[4,5]],3,RADIUS).is_empty(),"Reject interleaved projected bundles")
	expect(Bundle.braid(data,BUNDLES,3,NAN).is_empty(),"Reject nonfinite radius")
	expect(Bundle.braid(data,BUNDLES,9,RADIUS).is_empty(),"Reject unbounded turns")
	expect(Bundle.braid(data,BUNDLES,8,RADIUS).is_empty(),"Reject insufficient phase samples")
	var short: Dictionary = data.duplicate(true)
	short.sources[0] = _straight(Vector3.UP,0.012,12)
	expect(Bundle.braid(short,BUNDLES,3,RADIUS).is_empty(),"Reject unreachable span")
	var malformed: Dictionary = data.duplicate(true)
	malformed.sources[0][2] = Vector3(NAN,0,0)
	expect(Bundle.braid(malformed,BUNDLES,3,RADIUS).is_empty(),"Reject invalid points")
	var scaled: Dictionary = data.duplicate(true)
	scaled.frames[0] = Transform3D(Basis.IDENTITY.scaled(Vector3(1,2,1)),data.frames[0].origin)
	expect(Bundle.braid(scaled,BUNDLES,3,RADIUS).is_empty(),"Reject nonrigid frame")
	expect(data==original,"All rejections are atomic")


func _anatomical() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance: RefCounted = Appearance.new()
	var dna: RefCounted = DNA.new()
	if not expect(appearance.bind_model(model) and appearance.apply(dna),"Anatomical model"):
		model.queue_free()
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var roots := Roots.new()
	if not expect(roots.load_canonical(body.mesh),"Canonical roots"):
		model.queue_free()
		return
	var fitted: Dictionary = roots.evaluate(body)
	for member_count: int in [2,3,4]:
		var fixture: Dictionary = _fixture(fitted,member_count)
		if expect(not fixture.is_empty(),"Actual anatomical fixture with %d members per bundle"%member_count):
			print("Anatomical bundle root IDs: ",fixture.bundles)
			_verify(fixture.data,fixture.bundles,fixture.result,3,RADIUS)
	model.queue_free()


func _fixture(fitted: Dictionary, member_count: int) -> Dictionary:
	var desired: Vector3 = DIRECTION.normalized()
	var candidates: Array[int] = []
	for id: int in fitted.positions.size():
		if fitted.normals[id].dot(desired)>0.88:
			candidates.append(id)
	for center: float in [0.0,-0.01,0.01]:
		var data: Dictionary = {"sources":{},"frames":{}}
		var bundles: Array = []
		for group: int in 3:
			var target: float = center+(group-1)*0.019
			var sorted: Array[int] = candidates.duplicate()
			sorted.sort_custom(func(a: int,b: int) -> bool: return _score(fitted,a,target,desired)<_score(fitted,b,target,desired))
			var ids: Array = sorted.slice(0,member_count)
			bundles.append(ids)
			for id: int in ids:
				var frame := Transform3D(fitted.frames[id],fitted.positions[id])
				data.frames[id] = frame
				data.sources[id] = _straight(frame.basis.inverse()*desired,0.32,48)
		var result: Dictionary = Bundle.braid(data,bundles,3,RADIUS)
		if not result.is_empty():
			return {"data":data,"bundles":bundles,"result":result}
	return {}


func _score(fitted: Dictionary, id: int, target: float, desired: Vector3) -> float:
	return absf(fitted.positions[id].x-target)+(1.0-fitted.normals[id].dot(desired))*0.1
