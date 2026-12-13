extends SceneTree

const Transport = preload("res://systems/character/groom/rendering/scalp_lock_transport.gd")
const Drape = preload("res://systems/character/groom/rendering/scalp_drape_transport.gd")
const Curly = preload("res://systems/character/groom/curves/reference_curly.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const SAMPLE_COUNT: int = 4096
var checks: int = 0
var failures: int = 0
var maximum_edge_error: float = 0.0
var maximum_arc_error: float = 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_synthetic()
	_straight_spread()
	_actual()
	print("LOCK_TRANSPORT_CPU checks=",checks," failures=",failures," max_edge_error_um=",maximum_edge_error*1000000.0," max_relative_arc_error=",maximum_arc_error)
	print("Human groom lock transport: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures==0 else 1)


func _helix() -> PackedVector3Array:
	var origin := Vector3(0,1.6,0)
	var points := PackedVector3Array([origin,origin+Vector3.UP*0.0025])
	for i: int in range(2,64):
		var t: float = float(i-1)/62.0
		var angle: float = TAU*3.4*t
		var radius: float = 0.008*smoothstep(0.0,0.12,t)*(1.0-0.4*smoothstep(0.8,1.0,t))
		points.append(origin+Vector3(radius*cos(angle),0.0025+0.110*t,radius*sin(angle)))
	return points


func _rigid(points: PackedVector3Array,parent_normal: Vector3,child_root: Vector3,child_normal: Vector3,scale: float) -> PackedVector3Array:
	var rotation := Quaternion(parent_normal,child_normal)
	var result := PackedVector3Array([child_root])
	for i: int in range(1,points.size()):
		result.append(child_root+rotation*(points[i]-points[0])*scale)
	return result


func _synthetic() -> void:
	var points: PackedVector3Array = _helix()
	var before: PackedVector3Array = points.duplicate()
	for offset: Vector3 in [Vector3(0.007,0.0,-0.004),Vector3(-0.006,0.001,0.008),Vector3(0.004,-0.001,0.002)]:
		var child_root: Vector3 = points[0]+offset
		var child_normal: Vector3 = (Vector3.UP+offset*55.0).normalized()
		for scale: float in [0.55,1.0,1.25]:
			var rigid: PackedVector3Array = _rigid(points,Vector3.UP,child_root,child_normal,scale)
			var drape: PackedVector3Array = Drape.transport(points,Vector3.UP,child_root,child_normal,scale)
			var half: PackedVector3Array = Transport.transport(points,Vector3.UP,child_root,child_normal,scale,0.5)
			var full: PackedVector3Array = Transport.transport(points,Vector3.UP,child_root,child_normal,scale,1.0)
			expect(Transport.transport(points,Vector3.UP,child_root,child_normal,scale,0.0)==rigid,"Exact rigid mode at zero strength")
			expect(Transport.transport(points,Vector3.UP,points[0],Vector3.UP,scale,1.0)==_rigid(points,Vector3.UP,points[0],Vector3.UP,scale),"Identity path")
			if not expect(_verify(points,rigid,half,child_normal,scale) and _verify(points,rigid,full,child_normal,scale),"Synthetic root and scaled edge preservation"):
				continue
			var old_error: float = _distal_error(points,rigid,scale)
			var drape_error: float = _distal_error(points,drape,scale)
			var half_error: float = _distal_error(points,half,scale)
			var new_error: float = _distal_error(points,full,scale)
			expect(new_error<0.002 and new_error<drape_error*0.3 and half_error>new_error and half_error<old_error,"Converges to indexed helical phase with strength")
			expect(_distal_alignment(points,full)>0.98,"Distal tangent phase remains aligned")
			expect(full==Transport.transport(points,Vector3.UP,child_root,child_normal,scale,1.0),"Deterministic")
			print("LOCK_SYNTHETIC scale=",scale," rigid_mm=",old_error*1000.0," drape_mm=",drape_error*1000.0," half_mm=",half_error*1000.0," full_mm=",new_error*1000.0)
	expect(points==before,"Source unchanged")
	_invalid(points)


func _straight_spread() -> void:
	# A dry straight lock: short root exit and a long vertical free span.
	# Residual spread must preserve the span's direction independently
	# of the root normal rotation.
	var origin := Vector3(0,1.6,0)
	var points := PackedVector3Array([origin,origin+Vector3.RIGHT*0.0025])
	for i: int in range(2,54):
		points.append(origin+Vector3(0.0025+0.006*smoothstep(0.0,1.0,float(i-1)/5.0),-0.007*(i-1),0))
	var child_root: Vector3 = origin+Vector3(0.004,0.0,0.006)
	var child_normal: Vector3 = Vector3(1,0.2,0.25).normalized()
	var rigid: PackedVector3Array = _rigid(points,Vector3.RIGHT,child_root,child_normal,1.0)
	var a: PackedVector3Array = Transport.transport(points,Vector3.RIGHT,child_root,child_normal,1.0,1.0)
	var b: PackedVector3Array = Transport.transport(points,Vector3.RIGHT,child_root,child_normal,1.0,1.0,1.0)
	if not expect(_verify(points,rigid,a,child_normal,1.0) and _verify(points,rigid,b,child_normal,1.0),"Independent spread keeps every segment length and first edge"):
		return
	expect((b[-1]-points[-1]).length()>(a[-1]-points[-1]).length()*2.0,"Independent spread retains distal follicle offsets")
	var alignment: float = 1.0
	for i: int in range(20,b.size()):
		alignment = minf(alignment,(b[i]-b[i-1]).normalized().dot(Vector3.DOWN))
	expect(alignment>0.999,"Full rotation fade still preserves vertical free spans")
	expect(a==Transport.transport(points,Vector3.RIGHT,child_root,child_normal,1.0,1.0,0.0),"Zero spread preserves exact legacy result")
	expect(b==Transport.transport(points,Vector3.RIGHT,child_root,child_normal,1.0,1.0,1.0),"Independent spread deterministic")
	for invalid: float in [-0.1,1.1,NAN,INF]:
		expect(Transport.transport(points,Vector3.RIGHT,child_root,child_normal,1.0,1.0,invalid).is_empty(),"Reject invalid spread")
	print("STRAIGHT_SPREAD distal_base_mm=",a[-1].distance_to(points[-1])*1000.0," distal_spread_mm=",b[-1].distance_to(points[-1])*1000.0," min_vertical_dot=",alignment)


func _invalid(points: PackedVector3Array) -> void:
	for scale: float in [0.0,-0.1,INF,NAN,4.1]:
		expect(Transport.transport(points,Vector3.UP,points[0],Vector3.UP,scale,1.0).is_empty(),"Reject invalid scale")
	for strength: float in [-0.1,1.1,NAN,INF]:
		expect(Transport.transport(points,Vector3.UP,points[0],Vector3.UP,1.0,strength).is_empty(),"Reject invalid strength")
	expect(Transport.transport(points,Vector3.ZERO,points[0],Vector3.UP,1.0,1.0).is_empty(),"Reject invalid normal")
	expect(Transport.transport(points,Vector3.UP,points[0],Vector3.DOWN,1.0,1.0).is_empty(),"Reject incompatible normal")
	expect(Transport.transport(points,Vector3.UP,Vector3(INF,0,0),Vector3.UP,1.0,1.0).is_empty(),"Reject invalid root")
	var bad: PackedVector3Array = points.duplicate()
	bad[4] = bad[3]
	expect(Transport.transport(bad,Vector3.UP,points[0],Vector3.UP,1.0,1.0).is_empty(),"Reject repeated knot")
	bad[4] = Vector3(NAN,0,0)
	expect(Transport.transport(bad,Vector3.UP,points[0],Vector3.UP,1.0,1.0).is_empty(),"Reject nonfinite knot")
	bad = points.duplicate()
	bad.append(points[-1]+Vector3.UP*0.002)
	expect(Transport.transport(bad,Vector3.UP,points[0],Vector3.UP,1.0,1.0).is_empty(),"Reject above 64 knots")


func _verify(points: PackedVector3Array,rigid: PackedVector3Array,output: PackedVector3Array,normal: Vector3,scale: float) -> bool:
	if output.size()!=points.size() or output[0]!=rigid[0] or output[1]!=rigid[1] or (output[1]-output[0]).dot(normal)<=0.0:
		return false
	var source_arc: float = 0.0
	var result_arc: float = 0.0
	for i: int in range(1,points.size()):
		var expected: float = points[i].distance_to(points[i-1])*scale
		var actual: float = output[i].distance_to(output[i-1])
		var error: float = absf(actual-expected)
		maximum_edge_error = maxf(maximum_edge_error,error)
		if not output[i].is_finite() or error>0.000002:
			return false
		source_arc += expected
		result_arc += actual
	var relative_error: float = absf(result_arc-source_arc)/source_arc
	maximum_arc_error = maxf(maximum_arc_error,relative_error)
	return relative_error<=0.001


func _distal_error(points: PackedVector3Array,output: PackedVector3Array,scale: float) -> float:
	var sum: float = 0.0
	var first: int = int(points.size()*0.65)
	for i: int in range(first,points.size()):
		var reference: Vector3 = points[0]+(points[i]-points[0])*scale
		sum += output[i].distance_squared_to(reference)
	return sqrt(sum/float(points.size()-first))


func _distal_alignment(points: PackedVector3Array,output: PackedVector3Array) -> float:
	var sum: float = 0.0
	var first: int = int(points.size()*0.65)
	for i: int in range(first,points.size()):
		sum += (points[i]-points[i-1]).normalized().dot((output[i]-output[i-1]).normalized())
	return sum/float(points.size()-first)


func _actual() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(dna),"Actual neutral model"):
		model.free()
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var canonical := Roots.new()
	if not expect(canonical.load_canonical(body.mesh),"Actual canonical roots"):
		model.free()
		return
	var neutral: Dictionary = canonical.evaluate(body)
	var sampler := Samples.new()
	if not expect(sampler.configure(body.mesh,neutral.positions,SAMPLE_COUNT),"Real dense sample binding"):
		model.free()
		return
	_actual_case(body,neutral,sampler,"neutral")
	dna.set_morph("gender",-0.7)
	dna.set_morph("head_width",-0.6)
	if expect(appearance.apply_anatomy(dna),"Feminine review morphology"):
		_actual_case(body,canonical.evaluate(body),sampler,"feminine")
	model.free()


func _actual_case(body: MeshInstance3D,fitted: Dictionary,sampler: Samples,label: String) -> void:
	var ids: Array[int] = []
	for id: int in fitted.positions.size():
		ids.append(id)
	var local: Dictionary = Curly.generate(fitted,ids)
	var surface := Surface.new()
	if not expect(local.size()==ids.size() and surface.fit(body) and surface.prepare_contacts(),"Actual groom and surface "+label):
		return
	var corrected: Dictionary = Clearance.correct(fitted,local,surface)
	if not expect(corrected.size()==ids.size(),"All corrected parent ringlets "+label):
		return
	var world: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		world[id] = Transform3D(fitted.frames[id],fitted.positions[id])*corrected[id]
	var samples: Dictionary = sampler.evaluate(body)
	if not expect(samples.positions.size()==SAMPLE_COUNT,"Dense real follicles "+label):
		return
	_measure_samples(fitted,world,samples,label)


func _measure_samples(fitted: Dictionary,world: Dictionary,samples: Dictionary,label: String) -> void:
	var full_errors: Array[float] = []
	var rigid_sum: float = 0.0
	var drape_sum: float = 0.0
	var full_sum: float = 0.0
	var alignment_sum: float = 0.0
	var invalid: int = 0
	var clock: int = Time.get_ticks_usec()
	for i: int in samples.positions.size():
		var id: int = samples.parents[i]
		var points: PackedVector3Array = world[id]
		var child_root: Vector3 = samples.positions[i]
		var child_normal: Vector3 = samples.normals[i]
		var scale: float = 0.55 if i%7==0 else 1.0
		var rigid: PackedVector3Array = _rigid(points,fitted.normals[id],child_root,child_normal,scale)
		var drape: PackedVector3Array = Drape.transport(points,fitted.normals[id],child_root,child_normal,scale)
		var full: PackedVector3Array = Transport.transport(points,fitted.normals[id],child_root,child_normal,scale,1.0)
		if not _verify(points,rigid,full,child_normal,scale) or drape.size()!=points.size():
			invalid += 1
			continue
		var error: float = _distal_error(points,full,scale)
		full_errors.append(error)
		full_sum += error
		rigid_sum += _distal_error(points,rigid,scale)
		drape_sum += _distal_error(points,drape,scale)
		alignment_sum += _distal_alignment(points,full)
	var count: int = full_errors.size()
	if not expect(invalid==0 and count==SAMPLE_COUNT,"No invalid or omitted dense daughter "+label):
		return
	full_errors.sort()
	var p95: float = full_errors[int(count*0.95)]
	var mean: float = full_sum/count
	var alignment: float = alignment_sum/count
	expect(mean<0.0015 and full_sum<drape_sum*0.35 and p95<0.003,"Actual ringlet distal coherence "+label)
	expect(alignment>0.97,"Actual phase alignment "+label)
	print("LOCK_ACTUAL ",label," count=",count," rigid_mm=",rigid_sum/count*1000.0," drape_mm=",drape_sum/count*1000.0," full_mm=",mean*1000.0," p95_mm=",p95*1000.0," max_mm=",full_errors[-1]*1000.0," alignment=",alignment," elapsed_ms=",(Time.get_ticks_usec()-clock)/1000.0)


func expect(condition: bool,message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition
