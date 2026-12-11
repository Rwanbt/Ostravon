extends SceneTree

const Bun = preload("res://systems/character/groom/editing/guide_bun_style.gd")
const Tied = preload("res://systems/character/groom/editing/guide_tied_style.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const DNA = preload("res://systems/character/human_dna.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const FRACTION: float = 0.4
const TIE_RADIUS: float = 0.004
const BUN_RADIUS: float = 0.037
const SYNTHETIC_RADIUS: float = 0.0355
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


func _straight(axis: Vector3, length: float = 0.5, segments: int = 63) -> PackedVector3Array:
	var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*length/segments])
	for index: int in range(2,segments+1):
		points.append(points[-1]+axis*length/segments)
	return points


func _synthetic() -> Dictionary:
	var data: Dictionary = {"sources":{},"frames":{}}
	var rotation := Basis(Vector3(0.3,0.7,0.2).normalized(),0.71)
	var origin := Vector3(0.2,1.6,-0.1)
	for id: int in 6:
		var angle: float = TAU*float(id)/6.0
		var offset := Vector3(0.018*cos(angle),0.001*sin(angle),0.018*sin(angle))
		data.frames[id] = Transform3D(rotation,origin+rotation*offset)
		data.sources[id] = _straight(Vector3.UP)
	return {"data":data,"axis":rotation.y,"center":origin+rotation.y*(0.5/63.0+0.18)}


func _run() -> void:
	var fixture: Dictionary = _synthetic()
	var data: Dictionary = fixture.data
	var original: Dictionary = data.duplicate(true)
	var result: Dictionary = Bun.style(data,fixture.center,fixture.axis,FRACTION,TIE_RADIUS,SYNTHETIC_RADIUS,1.0,true)
	if expect(not result.is_empty(),"Transformed synthetic six-guide bun"):
		_verify(data,result,fixture.center,fixture.axis,1.0,true)
		var radius: float = result.bun_radius_m
		expect(radius==SYNTHETIC_RADIUS,"Fixed requested radius")
		expect(result==Bun.style(data,fixture.center,fixture.axis,FRACTION,TIE_RADIUS,radius),"Deterministic output")
		var reverse: Dictionary = Bun.style(data,fixture.center,fixture.axis,FRACTION,TIE_RADIUS,radius,1.0,false)
		if expect(not reverse.is_empty(),"Counterclockwise coil"):
			_verify(data,reverse,fixture.center,fixture.axis,1.0,false)
		_rejections(fixture,radius)
	_fractional(fixture)
	expect(data==original,"Input unchanged")
	_anatomical()
	print("Human groom bun style: %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)


func _fractional(fixture: Dictionary) -> void:
	# Noninteger winding is measured independently rather than rounded to
	# an integer number of turns.
	var data: Dictionary = fixture.data
	var result: Dictionary = Bun.style(data,fixture.center,fixture.axis,FRACTION,TIE_RADIUS,0.059,0.5,true)
	if expect(not result.is_empty(),"Half-turn coil"):
		_verify(data,result,fixture.center,fixture.axis,0.5,true)
	# A more closely gathered root ring permits a tighter transition.
	var aligned: Dictionary = data.duplicate(true)
	var rotation: Basis = data.frames[0].basis
	var origin := Vector3(0.2,1.6,-0.1)
	var center: Vector3 = origin+fixture.axis*(0.5*25.0/63.0)
	for id: int in aligned.sources:
		var angle: float = TAU*float(id)/aligned.sources.size()
		var offset := Vector3(TIE_RADIUS*cos(angle),0,TIE_RADIUS*sin(angle))
		aligned.frames[id] = Transform3D(rotation,origin+rotation*offset)
	for radius: float in [0.0295,0.03,0.0305,0.031,0.0315,0.032]:
		result = Bun.style(aligned,center,fixture.axis,FRACTION,TIE_RADIUS,radius,1.25,false)
		if not result.is_empty():
			print("fractional viable ",radius)
			_verify(aligned,result,center,fixture.axis,1.25,false)
			break
	expect(not result.is_empty(),"One-and-quarter-turn coil")


func _verify(data: Dictionary, result: Dictionary, target: Vector3, direction: Vector3, turns: float, clockwise: bool) -> void:
	var axis: Vector3 = direction.normalized()
	var radius: float = result.bun_radius_m
	var tied: Dictionary = Tied.style(data,target,axis,FRACTION,TIE_RADIUS)
	expect(result.handles==tied.handles and result.changes.size()==data.sources.size(),"Preserved complete tie")
	expect(result.center==target and result.axis.is_equal_approx(axis) and result.clockwise==clockwise and result.requested_turns==turns,"Geometry metadata")
	var metrics: Dictionary = {"min_winding":INF,"max_winding":0.0,"max_error":0.0,"max_turn":0.0,"max_height":0.0}
	for id: int in data.sources:
		_verify_guide(data.sources[id],data.frames[id],result.changes[id],tied.changes[id],result.handles[id],result.coil_start_indices[id],target,axis,radius,turns,clockwise,metrics)
	expect(absf(metrics.max_error-result.max_segment_error_m)<0.000001,"Independent length metric")
	expect(absf(metrics.min_winding-result.winding_turns_min)<0.00001 and absf(metrics.max_winding-result.winding_turns_max)<0.00001,"Independent winding metrics")
	expect(absf(metrics.max_height-result.max_height_m)<0.000002,"Independent height metric")
	print("Bun style: guides=",data.sources.size()," radius=",radius," winding=",metrics.min_winding,"..",metrics.max_winding," max_height_m=",metrics.max_height," max_error_um=",metrics.max_error*1000000," max_turn_deg=",rad_to_deg(metrics.max_turn))


func _verify_guide(source: PackedVector3Array, frame: Transform3D, local: PackedVector3Array, tied: PackedVector3Array, handle: int, coil_start: int, center: Vector3, axis: Vector3, radius: float, turns: float, clockwise: bool, metrics: Dictionary) -> void:
	expect(local.size()==source.size() and Set.valid_curve(0,local),"Valid curve topology")
	expect(local.slice(0,handle+1)==tied.slice(0,handle+1),"Entire gathered approach is unchanged")
	expect(local[0]==source[0] and local[1]==source[1],"Exact root pins")
	var previous: Vector3 = (local[1]-local[0]).normalized()
	for index: int in range(1,local.size()):
		var edge: Vector3 = local[index]-local[index-1]
		var error: float = absf(edge.length()-source[index].distance_to(source[index-1]))
		metrics.max_error = maxf(metrics.max_error,error)
		expect(error<=0.000002,"Exact authored edge")
		var bend: float = previous.angle_to(edge.normalized())
		metrics.max_turn = maxf(metrics.max_turn,bend)
		expect(bend<=deg_to_rad(55.01),"Bounded edge curvature")
		previous = edge.normalized()
	# Independent polar-coordinate unwrap in a fixed orthogonal basis.
	var side: Vector3 = Vector3.RIGHT.slide(axis).normalized()
	if absf(axis.dot(Vector3.RIGHT))>0.9:
		side = Vector3.UP.slide(axis).normalized()
	var depth: Vector3 = axis.cross(side)
	var last_angle: float = 0.0
	var winding: float = 0.0
	var full_samples: int = 0
	for index: int in range(handle,local.size()):
		var delta: Vector3 = frame*local[index]-center
		var angle: float = atan2(delta.dot(depth),delta.dot(side))
		if index>handle:
			var change: float = wrapf(angle-last_angle,-PI,PI)*(-1.0 if clockwise else 1.0)
			expect(change>=-0.0001 and change<TAU/9.0,"Actual monotonic angular travel")
			winding += change/TAU
		last_angle = angle
		if index>=coil_start:
			expect(absf(delta.slide(axis).length()-radius)<=0.000008,"Actual coil cylinder radius")
			full_samples += 1
		metrics.max_height = maxf(metrics.max_height,delta.dot(axis))
	expect(coil_start>handle and full_samples>=floori(turns*10),"Actual resolved coil samples")
	expect(absf(winding-0.25-turns)<=0.015,"Actual full winding beyond radial transition")
	metrics.min_winding = minf(metrics.min_winding,winding-0.25)
	metrics.max_winding = maxf(metrics.max_winding,winding-0.25)


func _rejections(fixture: Dictionary, radius: float) -> void:
	var data: Dictionary = fixture.data
	var center: Vector3 = fixture.center
	var axis: Vector3 = fixture.axis
	expect(Bun.style(data,center,axis,FRACTION,TIE_RADIUS,NAN).is_empty(),"Reject nonfinite coil radius")
	expect(Bun.style(data,center,axis,FRACTION,TIE_RADIUS,0.006).is_empty(),"Reject too-small coil")
	expect(Bun.style(data,center,axis,FRACTION,TIE_RADIUS,radius,3.0).is_empty(),"Reject out-of-range winding")
	expect(Bun.style(data,center,axis,FRACTION,TIE_RADIUS,radius,2.0).is_empty(),"Reject insufficient tail length")
	expect(Bun.style(data,center,axis,FRACTION,TIE_RADIUS,0.02).is_empty(),"Reject excessive length for compact winding")
	expect(Bun.style(data,center+axis,axis,FRACTION,TIE_RADIUS,radius).is_empty(),"Reject unreachable tie")
	var coarse: Dictionary = data.duplicate(true)
	for id: int in coarse.sources:
		coarse.sources[id] = _straight(Vector3.UP,0.5,12)
	expect(Bun.style(coarse,center,axis,FRACTION,TIE_RADIUS,radius).is_empty(),"Reject unresolved winding")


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
		data.sources[id] = _straight(frame.basis.inverse()*desired)
		pin_center += frame*data.sources[id][1]/IDS.size()
	var target: Vector3 = pin_center+desired*0.18
	var result: Dictionary = Bun.style(data,target,desired,FRACTION,TIE_RADIUS,BUN_RADIUS,1.0,true)
	if expect(not result.is_empty(),"Actual anatomical nine-guide bun"):
		print("Anatomical IDs=",IDS," target=",target," direction=",desired," fraction=",FRACTION," tie radius=",TIE_RADIUS," bun radius=",result.bun_radius_m)
		_verify(data,result,target,desired,1.0,true)
		expect(result.max_height_m<BUN_RADIUS,"Actual anatomical compact profile")
		var reverse: Dictionary = Bun.style(data,target,desired,FRACTION,TIE_RADIUS,result.bun_radius_m,1.0,false)
		if expect(not reverse.is_empty(),"Actual anatomical counterclockwise bun"):
			_verify(data,reverse,target,desired,1.0,false)
	model.queue_free()
