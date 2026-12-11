extends SceneTree

const Braid = preload("res://systems/character/groom/editing/guide_braid.gd")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const RADIUS: float = 0.006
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

func _straight(length: float, segments: int) -> PackedVector3Array:
	var result := PackedVector3Array()
	for i: int in segments+1:
		result.append(Vector3.UP*length*float(i)/segments)
	return result

func _run() -> void:
	var sources: Array = [_straight(0.32,48),_straight(0.32,48),_straight(0.32,48)]
	var frames: Array = [Transform3D(Basis.IDENTITY,Vector3(-RADIUS,1.5,0)),Transform3D(Basis.IDENTITY,Vector3(0,1.5,0)),Transform3D(Basis.IDENTITY,Vector3(RADIUS,1.5,0))]
	var original: Array = sources.duplicate(true)
	var result: Dictionary = Braid.braid(sources,frames,Vector3.UP,2,RADIUS)
	if expect(not result.is_empty(),"Feasible four-crossing braid"):
		_verify(result,sources,frames,2,RADIUS,[0,2,1,0])
		expect(result==Braid.braid(sources,frames,Vector3.UP,2,RADIUS),"Deterministic result")
		expect(result==Braid.braid(sources,frames,Vector3.ZERO,2,RADIUS),"Derive the same axis from parallel tips")
		expect(sources==original,"Input source arrays immutable")
		var explicit: Dictionary = Braid.braid(sources,frames,Vector3.UP,2,RADIUS,0.22)
		if expect(not explicit.is_empty(),"Explicit axial length"):
			expect(absf(explicit.end_m-explicit.start_m-0.22)<0.000001,"Requested braid span")
			_verify(explicit,sources,frames,2,RADIUS,[0,2,1,0])
		var longer: Dictionary = Braid.braid(sources,frames,Vector3.UP,3,RADIUS)
		if expect(not longer.is_empty(),"Six-crossing cycle"):
			_verify(longer,sources,frames,3,RADIUS,[0,2,1,0,2,1])
	_check_transformed()
	_check_rejections(sources,frames)
	print("Human groom braid: %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)

func _verify(result: Dictionary, sources: Array, frames: Array, turns: int, radius: float, expected_over: Array) -> void:
	for id: int in 3:
		var actual: PackedVector3Array = result.curves[id]
		var source: PackedVector3Array = sources[id]
		expect(actual.size()==source.size() and Set.valid_curve(0,actual),"Preserve topology and document validity")
		expect(actual[0]==source[0] and actual[1]==source[1],"Both pins exact")
		for index: int in range(1,actual.size()):
			expect(absf(actual[index].distance_to(actual[index-1])-source[index].distance_to(source[index-1]))<=0.000002,"Authored segment length <=2µm")
	var independent: Array[Dictionary] = _independent_crossings(result,frames)
	expect(independent.size()==turns*2,"Independent projected polyline crossing count")
	expect(result.crossings.size()==independent.size(),"Reported crossing count agrees")
	var pitch: float = (result.end_m-result.start_m)/(turns*2)
	for index: int in mini(independent.size(),expected_over.size()):
		var crossing: Dictionary = independent[index]
		expect(crossing.over==expected_over[index],"Actual alternating over-strand sequence")
		expect(crossing.gap_m>=radius*0.4,"Actual depth separation")
		expect(absf((crossing.z_m-result.start_m)/pitch-(index+0.5))<=0.2,"Actual crossing phase")
		expect(crossing.first==result.crossings[index].first and crossing.second==result.crossings[index].second and crossing.over==result.crossings[index].over and absf(crossing.z_m-result.crossings[index].z_m)<0.000002 and absf(crossing.gap_m-result.crossings[index].gap_m)<0.000002,"Crossing metrics agree with independent line intersection")
	print("Braid turns=",turns," span_m=",result.end_m-result.start_m," max_segment_error_um=",result.max_segment_error_m*1000000.0," measured_crossings=",independent)

## Independent projected segment intersection oracle; excludes only the
## pinned edge, so lead-in and tail crossings also count. No reference phases.
func _independent_crossings(result: Dictionary, frames: Array) -> Array[Dictionary]:
	var lines: Array[PackedVector3Array] = []
	var basis := Basis(result.side,result.depth,result.axis)
	for id: int in 3:
		var line := PackedVector3Array()
		for index: int in range(1,result.curves[id].size()):
			line.append(basis.transposed()*(frames[id]*result.curves[id][index]-result.origin))
		lines.append(line)
	var crossings: Array[Dictionary] = []
	for first: int in 3:
		for second: int in range(first+1,3):
			for i: int in range(1,lines[first].size()):
				var a: Vector3 = lines[first][i-1]
				var b: Vector3 = lines[first][i]
				for j: int in range(1,lines[second].size()):
					var c: Vector3 = lines[second][j-1]
					var d: Vector3 = lines[second][j]
					var hit: Variant = Geometry2D.segment_intersects_segment(Vector2(a.x,a.z),Vector2(b.x,b.z),Vector2(c.x,c.z),Vector2(d.x,d.z))
					if hit==null:
						continue
					var z: float = hit.y
					var depth: float = lerpf(a.y,b.y,(z-a.z)/(b.z-a.z))-lerpf(c.y,d.y,(z-c.z)/(d.z-c.z))
					var duplicate: bool = false
					for old: Dictionary in crossings:
						if old.first==first and old.second==second and absf(old.z_m-z)<0.000001:
							duplicate = true
							break
					if not duplicate:
						crossings.append({"first":first,"second":second,"over":first if depth>0.0 else second,"z_m":z,"gap_m":absf(depth)})
	crossings.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.z_m<b.z_m)
	return crossings

func _check_transformed() -> void:
	var basis := Basis(Vector3(0.3,0.7,0.2).normalized(),0.71)
	var origin := Vector3(0.2,1.6,-0.1)
	# Different lengths and sample counts, distinct staggered follicles,
	# and a non-world-aligned authoring frame.
	var sources: Array = [_straight(0.32,52),_straight(0.30,48),_straight(0.34,57)]
	var frames: Array = [Transform3D(basis,origin+basis*Vector3(-0.009,0.001,0.002)),Transform3D(basis,origin),Transform3D(basis,origin+basis*Vector3(0.010,-0.002,-0.001))]
	var result: Dictionary = Braid.braid(sources,frames,basis.y,2,RADIUS,0.23)
	if expect(not result.is_empty(),"Nonaligned frames and unequal original segment lengths"):
		_verify(result,sources,frames,2,RADIUS,[0,2,1,0])

func _check_rejections(sources: Array, frames: Array) -> void:
	var original: Array = sources.duplicate(true)
	expect(Braid.braid(sources.slice(0,2),frames,Vector3.UP).is_empty(),"Reject not exactly three guides")
	expect(Braid.braid(sources,frames,Vector3.DOWN).is_empty(),"Reject incompatible reverse axis")
	expect(Braid.braid(sources,frames,Vector3.UP,0,RADIUS).is_empty(),"Reject invalid turn count")
	expect(Braid.braid(sources,frames,Vector3.UP,2,NAN).is_empty(),"Reject invalid radius")
	expect(Braid.braid(sources,frames,Vector3.UP,2,RADIUS,1.0).is_empty(),"Reject impossible requested span")
	expect(Braid.braid(sources,frames,Vector3.UP,8,RADIUS).is_empty(),"Reject undersampled many crossings")
	var short: Array = [_straight(0.03,12),_straight(0.03,12),_straight(0.03,12)]
	expect(Braid.braid(short,frames,Vector3.UP,2,RADIUS).is_empty(),"Reject too short")
	var coarse: Array = [_straight(0.32,6),_straight(0.32,6),_straight(0.32,6)]
	expect(Braid.braid(coarse,frames,Vector3.UP,2,RADIUS).is_empty(),"Reject undersampled curves")
	var curly: Array = sources.duplicate()
	curly[1] = NaturalTexture.generate(0.12,9,Vector3.UP,18)
	expect(Braid.braid(curly,frames,Vector3.UP,2,RADIUS).is_empty(),"Reject strongly curled guide")
	var coincident: Array = frames.duplicate()
	coincident[1] = frames[0]
	expect(Braid.braid(sources,coincident,Vector3.UP,2,RADIUS).is_empty(),"Reject coincident roots")
	var distant: Array = frames.duplicate()
	distant[2] = Transform3D(Basis.IDENTITY,Vector3(0.2,1.5,0))
	expect(Braid.braid(sources,distant,Vector3.UP,2,RADIUS).is_empty(),"Reject roots too far apart")
	var scaled: Array = frames.duplicate()
	scaled[0] = Transform3D(Basis.IDENTITY.scaled(Vector3(1,2,1)),frames[0].origin)
	expect(Braid.braid(sources,scaled,Vector3.UP,2,RADIUS).is_empty(),"Reject nonrigid follicle frame")
	expect(sources==original,"Rejected operations leave all sources untouched")
