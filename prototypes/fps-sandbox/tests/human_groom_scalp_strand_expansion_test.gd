extends SceneTree

const Strands = preload("res://systems/character/groom/rendering/scalp_strand_expansion.gd")
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Tied = preload("res://systems/character/groom/editing/guide_tied_style.gd")
const Gather = preload("res://systems/character/groom/editing/guide_gather.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition

func _line(root: Vector3, normal: Vector3, length: float, count: int) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i: int in count:
		points.append(root+normal*(length*i/(count-1)))
	return points

func _arc(points: PackedVector3Array) -> PackedFloat64Array:
	var result := PackedFloat64Array([0.0])
	for i: int in range(1,points.size()):
		result.append(result[-1]+points[i].distance_to(points[i-1]))
	return result

func _sample(points: PackedVector3Array, fraction: float) -> Vector3:
	var arc: PackedFloat64Array = _arc(points)
	var distance: float = arc[-1]*fraction
	for i: int in range(1,points.size()):
		if arc[i]>=distance:
			return points[i-1].lerp(points[i],(distance-arc[i-1])/(arc[i]-arc[i-1]))
	return points[-1]

func _synthetic() -> void:
	var positions := PackedVector3Array([Vector3.ZERO,Vector3.RIGHT*0.03,Vector3.LEFT*0.03])
	var normals := PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP])
	var curves: Dictionary[int,PackedVector3Array] = {
		0:_line(positions[0],Vector3.UP,0.12,12),
		1:_line(positions[1],Vector3.UP,0.16,64)}
	var sample_normals := PackedVector3Array([Vector3(0.1,1,0).normalized(),Vector3.UP,Vector3.UP,Vector3.UP,Vector3.DOWN,Vector3.UP])
	var sample_positions := PackedVector3Array([Vector3.RIGHT*0.002,Vector3.RIGHT*0.003,Vector3(0.032,0,0.001),Vector3.LEFT*0.03,Vector3.RIGHT*0.001,Vector3(0.032,0,-0.001)])
	var samples: Dictionary = {"positions":sample_positions,"normals":sample_normals,
		"parents":PackedInt32Array([0,0,1,2,0,1]),"margins":PackedFloat32Array([0.025,0.0,0.0,0.01,0.01,0.03])}
	var pins: Dictionary = {1:[0.415,0.715]}
	var saved: Dictionary = curves.duplicate(true)
	var result: Dictionary = Strands.expand(samples,positions,normals,curves,pins)
	if not expect(not result.is_empty() and result.curves.size()==4 and result.omitted==2 and result.attached==2,"Four emitted, two explicit omissions: "+str(result.get("omitted_reasons",{}))):
		return
	expect(result.parents=={0:0,1:0,2:1,5:1},"Stable sample IDs and parent partition")
	expect(result.omitted_reasons.get("missing_or_invalid_parent",0)==1 and result.omitted_reasons.get("sample_invalid",0)==1,"Distinct omission reasons")
	expect(result.curves[0][0]==sample_positions[0] and (result.curves[0][1]-result.curves[0][0]).normalized().dot(sample_normals[0])>0.99999,"Exact anatomical root and minimal normal rotation")
	var full_length: float = _arc(result.curves[0])[-1]
	var short_length: float = _arc(result.curves[1])[-1]
	expect(absf(full_length-0.12)<0.000002 and short_length<full_length*0.8 and short_length>full_length*0.5,"Hairline shortening only near boundary")
	expect(result.width_scales[1]<0.7 and result.width_scales[0]==1.0 and result.width_scales[2]<0.7,"Fine boundary width")
	expect(result.curves[2].size()==64 and result.pin_fractions[2].size()==2,"Two exact pins retained within 64-point cap")
	expect(result.hairline_shortened==1 and not result.pin_fractions.has(1),"Attached strand not intentionally shortened")
	for id: int in [2,5]:
		for i: int in pins[1].size():
			expect(_sample(result.curves[id],result.pin_fractions[id][i]).distance_to(_sample(curves[1],pins[1][i]))<0.000002,"Output actual arc pin matches parent sample")
		expect(result.curves[id][0]==sample_positions[id],"Attached root exact")
		expect(absf(_arc(result.curves[id])[-1]-0.16)<0.01,"Attached length bounded independently of hairline")
	expect(curves==saved,"Authored curves unchanged")
	var again: Dictionary = Strands.expand(samples,positions,normals,curves,pins)
	expect(result.curves==again.curves and result.pin_fractions==again.pin_fractions and result.width_scales==again.width_scales,"Deterministic geometry and metadata")
	expect(Strands.expand(samples,positions,normals,curves,pins,{"hairline_min_length_scale":NAN}).is_empty(),"Reject invalid settings")
	var bad_pins: Dictionary = {1:[0.001]}
	var bad: Dictionary = Strands.expand(samples,positions,normals,curves,bad_pins)
	expect(bad.omitted==4 and not bad.curves.has(2) and not bad.curves.has(5),"Impossible attachment not rendered detached")
	var excessive := PackedVector3Array()
	excessive.resize(Strands.MAX_STRANDS+1)
	var oversized: Dictionary = samples.duplicate()
	oversized.positions = excessive
	expect(Strands.expand(oversized,positions,normals,curves,pins).is_empty(),"Oversized batch rejected")

func _canonical() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(DNA.new()),"Canonical model anatomy"):
		model.free()
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var canonical := Roots.new()
	if not expect(canonical.load_canonical(body.mesh),"Canonical roots loaded"):
		model.free()
		return
	var fitted: Dictionary = canonical.evaluate(body)
	var curves: Dictionary[int,PackedVector3Array] = {}
	for id: int in fitted.positions.size():
		curves[id] = _line(fitted.positions[id],fitted.normals[id],0.10,16)
	var pins: Dictionary = _tied_fixture(fitted,curves)
	if not expect(pins.size()==9,"Nine real follicle attachment guides"):
		model.free()
		return
	var sampler := Samples.new()
	var count: int = 24576 if "--max" in OS.get_cmdline_user_args() else 4096
	if not expect(sampler.configure(body.mesh,fitted.positions,count),"Real anatomical sampler configured"):
		model.free()
		return
	var samples: Dictionary = sampler.evaluate(body)
	if not expect(samples.positions.size()==count,"Real anatomical sample count"):
		model.free()
		return
	var saved: Dictionary = curves.duplicate(true)
	var result: Dictionary = Strands.expand(samples,fitted.positions,fitted.normals,curves,pins)
	if not expect(not result.is_empty() and result.curves.size()+result.omitted==count and result.attached>0,"Canonical emitted + omitted count, attached population"):
		model.free()
		return
	var bad: int = 0
	var attached_count: int = 0
	var roots_seen: Dictionary = {}
	for id: int in result.curves:
		var child: PackedVector3Array = result.curves[id]
		var parent: int = samples.parents[id]
		if child[0]!=samples.positions[id] or roots_seen.has(child[0]) or child.size()>64 or (child[1]-child[0]).dot(samples.normals[id])<=0.0 or result.parents[id]!=parent:
			bad += 1
		roots_seen[child[0]] = true
		if pins.has(parent):
			attached_count += 1
			if not result.pin_fractions.has(id) or _sample(child,result.pin_fractions[id][0]).distance_to(_sample(curves[parent],pins[parent][0]))>0.000002:
				bad += 1
		elif result.pin_fractions.has(id):
			bad += 1
	expect(bad==0 and attached_count==result.attached and curves==saved,"Exact roots, unique strands, parent partition, attachment residuals and no source mutation")
	expect(result.hairline_shortened>0 and result.max_pin_error_m<=0.000002,"Canonical fine hairline and exact pin target")
	print("SCALP STRANDS samples=",count," emitted=",result.curves.size()," attached=",result.attached,
		" omitted=",result.omitted," reasons=",result.omitted_reasons," shortened=",result.hairline_shortened,
		" max_pin_error_m=",result.max_pin_error_m," max_length_change=",result.max_relative_length_change,
		" max_attached_length_change=",result.max_attached_length_change,
		" max_pin_fraction_error=",result.max_pin_fraction_error," ms=",result.build_ms)
	model.free()

func _tied_fixture(fitted: Dictionary, curves: Dictionary[int,PackedVector3Array]) -> Dictionary:
	var ids: Array[int] = [323,95,613,572,62,661,150,385,546]
	var direction: Vector3 = Vector3(0,-0.62,-0.78).normalized()
	var data: Dictionary = {"sources":{},"frames":{}}
	var center_pins: Vector3 = Vector3.ZERO
	for id: int in ids:
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		var local_direction: Vector3 = frame.basis.inverse()*direction
		var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*(0.32/48.0)])
		for i: int in range(2,49):
			points.append(points[-1]+local_direction*(0.32/48.0))
		data.sources[id] = points
		data.frames[id] = frame
		center_pins += frame*points[1]/float(ids.size())
	var center: Vector3 = Gather.centroid(data.sources,data.frames,0.45)
	var tied: Dictionary = Tied.style(data,center_pins.lerp(center,0.9),direction,0.45,0.004)
	if tied.is_empty():
		return {}
	var pins: Dictionary = {}
	for id: int in ids:
		curves[id] = data.frames[id]*tied.changes[id]
		var arc: PackedFloat64Array = _arc(curves[id])
		var fraction: Array[float] = [arc[tied.handles[id]]/arc[-1]]
		pins[id] = fraction
	return pins

func _run() -> void:
	_synthetic()
	_canonical()
	print("Human groom scalp strand expansion: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
