extends SceneTree

const Style = preload("res://systems/character/groom/editing/guide_tied_style.gd")
const Gather = preload("res://systems/character/groom/editing/guide_gather.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const DNA = preload("res://systems/character/human_dna.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const FRACTION: float = 0.45
const RADIUS: float = 0.004
const DIRECTION: Vector3 = Vector3(0,-0.62,-0.78)
const IDS: Array[int] = [323,95,613,572,62,661,150,385,546]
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
	for id: int in 6:
		var angle: float = TAU*float(id)/6.0
		var offset := Vector3(0.018*cos(angle),0.001*sin(angle),0.018*sin(angle))
		data.frames[id] = Transform3D(rotation,Vector3(0.2,1.6,-0.1)+rotation*offset)
		data.sources[id] = _straight(Vector3.UP,0.32+0.001*id,48+id)
	return {"data":data,"axis":rotation.y,"center":Vector3(0.2,1.6,-0.1)+rotation.y*0.137}


func _run() -> void:
	var fixture: Dictionary = _synthetic()
	var data: Dictionary = fixture.data
	var original: Dictionary = data.duplicate(true)
	var result: Dictionary = Style.style(data,fixture.center,fixture.axis,FRACTION,RADIUS)
	if expect(not result.is_empty(),"Transformed synthetic six-guide ponytail"):
		_verify(data,result,fixture.center,fixture.axis,FRACTION,RADIUS)
		expect(result==Style.style(data,fixture.center,fixture.axis,FRACTION,RADIUS),"Deterministic output")
		var reversed: Dictionary = {"sources":{},"frames":{}}
		for id: int in range(5,-1,-1):
			reversed.sources[id] = data.sources[id]
			reversed.frames[id] = data.frames[id]
		expect(result==Style.style(reversed,fixture.center,fixture.axis,FRACTION,RADIUS),"Insertion order independent")
	_nonuniform(fixture)
	_rejections(fixture,original)
	_anatomical()
	print("Human groom tied style: %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)


func _verify(data: Dictionary, result: Dictionary, target: Vector3, direction: Vector3, fraction: float, radius: float) -> void:
	var axis: Vector3 = direction.normalized()
	var positions := PackedVector3Array()
	var max_error: float = 0.0
	var max_attach: float = 0.0
	var max_turn: float = 0.0
	var center := Vector3.ZERO
	expect(result.changes.size()==data.sources.size() and result.handles.size()==data.sources.size(),"Complete atomic result")
	expect(result.center==target and result.axis.is_equal_approx(axis) and result.radius_m==radius,"Result geometry metadata")
	for id: int in data.sources:
		var local: PackedVector3Array = result.changes[id]
		var source: PackedVector3Array = data.sources[id]
		var frame: Transform3D = data.frames[id]
		var handle: int = result.handles[id]
		expect(handle==Gather.handle_index(source,fraction),"Arc-length attachment handle")
		expect(local.size()==source.size() and Set.valid_curve(id,local),"Valid curve topology")
		expect(local[0]==source[0] and local[1]==source[1],"Exact root pins")
		var previous: Vector3 = (local[1]-local[0]).normalized()
		for index: int in range(1,local.size()):
			var edge: Vector3 = local[index]-local[index-1]
			var error: float = absf(edge.length()-source[index].distance_to(source[index-1]))
			max_error = maxf(max_error,error)
			expect(error<=0.000002,"Authored edge <=2µm")
			var turn: float = previous.angle_to(edge.normalized())
			max_turn = maxf(max_turn,turn)
			expect(turn<=deg_to_rad(55.01),"Bounded edge curvature")
			previous = edge.normalized()
		var actual: Vector3 = frame*local[handle]
		positions.append(actual)
		center += actual
		var delta: Vector3 = actual-target
		var planar: Vector3 = delta.slide(axis)
		var residual: float = delta.distance_to(planar.normalized()*radius)
		max_attach = maxf(max_attach,residual)
		expect(residual<=0.000002,"Actual finite-radius ring attachment")
		expect((frame.basis*previous).dot(axis)>0.99999,"Actual last edge aligns with requested axis")
	var minimum_gap: float = INF
	for first: int in positions.size():
		for second: int in range(first+1,positions.size()):
			minimum_gap = minf(minimum_gap,positions[first].distance_to(positions[second]))
	expect(minimum_gap>=2.0*radius*sin(PI/positions.size())-0.000004,"No collapsed handles")
	expect((center/positions.size()).distance_to(target)<=0.000002,"Actual handle centroid")
	expect(absf(max_error-result.max_segment_error_m)<0.000001,"Independent length metric")
	expect(max_attach<=result.max_attach_error_m+0.000001,"Independent attachment residual bounded")
	print("Tied style: guides=",positions.size()," min_gap_mm=",minimum_gap*1000," attach_error_um=",max_attach*1000000," max_error_um=",max_error*1000000," max_turn_deg=",rad_to_deg(max_turn))


func _rejections(fixture: Dictionary, original: Dictionary) -> void:
	var data: Dictionary = fixture.data
	var center: Vector3 = fixture.center
	var axis: Vector3 = fixture.axis
	expect(Style.style(data,center,axis,FRACTION,RADIUS,1).is_empty(),"Unsupported bun rejects")
	expect(Style.style(data,Vector3.INF,axis,FRACTION,RADIUS).is_empty(),"Reject nonfinite center")
	expect(Style.style(data,center,Vector3.ZERO,FRACTION,RADIUS).is_empty(),"Reject zero axis")
	expect(Style.style(data,center,axis,NAN,RADIUS).is_empty(),"Reject nonfinite fraction")
	expect(Style.style(data,center,axis,0.1,RADIUS).is_empty(),"Reject fraction outside contract")
	expect(Style.style(data,center,axis,FRACTION,0.0).is_empty(),"Reject collapsed radius")
	expect(Style.style(data,center+axis,axis,FRACTION,RADIUS).is_empty(),"Reject unreachable distant attachment")
	expect(Style.style(data,center-axis*0.13,axis,FRACTION,RADIUS).is_empty(),"Reject excessive slack and curvature")
	var bad: Dictionary = data.duplicate(true)
	bad.frames.erase(0)
	expect(Style.style(bad,center,axis,FRACTION,RADIUS).is_empty(),"Reject missing frame")
	bad = data.duplicate(true)
	bad.frames[0] = Transform3D(Basis.IDENTITY.scaled(Vector3(1,2,1)),data.frames[0].origin)
	expect(Style.style(bad,center,axis,FRACTION,RADIUS).is_empty(),"Reject nonrigid frame")
	bad = data.duplicate(true)
	bad.sources[0][2] = Vector3(NAN,0,0)
	expect(Style.style(bad,center,axis,FRACTION,RADIUS).is_empty(),"Reject malformed source")
	bad = data.duplicate(true)
	for id: int in range(6,25):
		bad.sources[id] = data.sources[0]
		bad.frames[id] = data.frames[0]
	expect(Style.style(bad,center,axis,FRACTION,RADIUS).is_empty(),"Reject guide count above cap")
	expect(data==original,"Input immutable including rejected operations")


func _nonuniform(fixture: Dictionary) -> void:
	var data: Dictionary = fixture.data.duplicate(true)
	for id: int in data.sources:
		var source := PackedVector3Array([Vector3.ZERO])
		for index: int in 48:
			# Equal total length, deliberately asymmetric sampling density.
			var length: float = 0.003 if index<24 else 0.010333333333333
			source.append(source[-1]+Vector3.UP*length)
		data.sources[id] = source
	var result: Dictionary = Style.style(data,fixture.center,fixture.axis,FRACTION,RADIUS)
	if expect(not result.is_empty(),"Nonuniform edge lengths"):
		expect(result.handles[0]!=roundi(48*FRACTION),"Handle follows arc length rather than vertex count")
		_verify(data,result,fixture.center,fixture.axis,FRACTION,RADIUS)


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
	var desired: Vector3 = DIRECTION.normalized()
	var data: Dictionary = {"sources":{},"frames":{}}
	var pin_center := Vector3.ZERO
	for id: int in IDS:
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		data.frames[id] = frame
		data.sources[id] = _straight(frame.basis.inverse()*desired,0.32,48)
		pin_center += frame*data.sources[id][1]/IDS.size()
	var target: Vector3 = pin_center+desired*0.128
	var result: Dictionary = Style.style(data,target,desired,FRACTION,RADIUS)
	if expect(not result.is_empty(),"Actual anatomical nine-guide ponytail"):
		print("Anatomical IDs=",IDS," target=",target," direction=",desired," fraction=",FRACTION," radius=",RADIUS)
		_verify(data,result,target,desired,FRACTION,RADIUS)
	_pigtails(data,desired)
	model.queue_free()


func _pigtails(data: Dictionary, axis: Vector3) -> void:
	var centers := PackedVector3Array()
	var changes: Dictionary = {}
	for ids: Array in [[323,95,613],[150,385,546]]:
		var group: Dictionary = {"sources":{},"frames":{}}
		var pin_center := Vector3.ZERO
		for id: int in ids:
			group.sources[id] = data.sources[id]
			group.frames[id] = data.frames[id]
			pin_center += group.frames[id]*group.sources[id][1]/ids.size()
		var target: Vector3 = pin_center+axis*0.128
		var result: Dictionary = Style.style(group,target,axis,FRACTION,RADIUS)
		if not expect(not result.is_empty(),"Independent anatomical pigtail group"):
			return
		_verify(group,result,target,axis,FRACTION,RADIUS)
		centers.append(result.center)
		for id: int in result.changes:
			expect(not changes.has(id),"Disjoint pigtail guides")
			changes[id] = result.changes[id]
		print("Pigtail IDs=",ids," target=",target)
	expect(centers[0].distance_to(centers[1])>2.0*RADIUS,"Separate pigtail attachment rings")
	expect(changes.size()==6,"Both pigtail operations complete independently")
