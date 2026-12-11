extends SceneTree

const Flow = preload("res://systems/character/groom/rendering/scalp_flow_expansion.gd")
const Field = preload("res://systems/character/groom/rendering/scalp_flow_field.gd")
const Strands = preload("res://systems/character/groom/rendering/scalp_strand_expansion.gd")
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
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

func _guide(root: Vector3, normal: Vector3, direction: Vector3, length: float, count: int = 16) -> PackedVector3Array:
	var points := PackedVector3Array([root,root+normal*0.003])
	for i: int in range(2,count):
		points.append(points[-1]+direction.normalized()*((length-0.003)/(count-2)))
	return points

func _length(points: PackedVector3Array) -> float:
	var length: float = 0.0
	for i: int in range(1,points.size()):
		length += points[i].distance_to(points[i-1])
	return length

func _jump(curves: Dictionary, a: int, b: int) -> float:
	var first: PackedVector3Array = curves[a]
	var second: PackedVector3Array = curves[b]
	return ((first[-1]-first[0])-(second[-1]-second[0])).length()

func _synthetic() -> void:
	var positions := PackedVector3Array([Vector3.LEFT*0.02,Vector3.RIGHT*0.02,Vector3.RIGHT*0.06,Vector3.RIGHT*0.09,Vector3.RIGHT*0.12])
	var normals := PackedVector3Array()
	normals.resize(positions.size())
	normals.fill(Vector3.UP)
	var curves: Dictionary[int,PackedVector3Array] = {
		0:_guide(positions[0],Vector3.UP,Vector3(-0.25,1,0),0.12),
		1:_guide(positions[1],Vector3.UP,Vector3(0.25,1,0),0.13),
		2:_guide(positions[2],Vector3.UP,Vector3(0.25,1,0),0.12),
		3:_guide(positions[3],Vector3.UP,Vector3(0.25,1,0),0.12),
		4:_guide(positions[4],Vector3.UP,Vector3(0,-1,0.2),0.12)}
	var sample_positions := PackedVector3Array([Vector3.LEFT*0.0001,Vector3.RIGHT*0.0001,positions[2]+Vector3.RIGHT*0.001,positions[3]+Vector3.RIGHT*0.001,positions[1]+Vector3.RIGHT*0.001,positions[4],positions[1]+Vector3.LEFT*0.001])
	var sample_normals := PackedVector3Array()
	sample_normals.resize(sample_positions.size())
	sample_normals.fill(Vector3.UP)
	var margins := PackedFloat32Array()
	margins.resize(sample_positions.size())
	margins.fill(0.03)
	var samples: Dictionary = {"positions":sample_positions,"normals":sample_normals,
		"parents":PackedInt32Array([0,1,2,3,1,4,1]),"margins":margins}
	var pins: Dictionary = {2:[0.5]}
	var weights: Dictionary = {0:{0:0.5025,1:0.4975},1:{0:0.4975,1:0.5025},
		2:{2:0.5,1:0.5},3:{3:0.5,2:0.5},4:{1:0.5,4:0.5},5:{4:0.5,1:0.5},6:{1:0.5,3:0.5}}
	var labels: Dictionary = {0:0,1:0,2:0,3:1,4:0}
	var original: Dictionary = Strands.expand(samples,positions,normals,curves,pins)
	var saved: Dictionary = curves.duplicate(true)
	var result: Dictionary = Flow.expand(samples,positions,normals,curves,pins,weights,{"labels":labels})
	if not expect(not result.is_empty() and result.blended==2 and result.blend_skipped_pins==2 and result.blend_rejected==3,"Blend, pin skips, direction and label rejections counted: "+str(result.get("blend_reasons",{}))):
		return
	var before: float = _jump(original.curves,0,1)
	var after: float = _jump(result.curves,0,1)
	expect(after<before*0.05,"Smooth weighted boundary improves relative tip jump by >95%")
	print("Synthetic tip jump mm before=",before*1000.0," after=",after*1000.0)
	for id: int in [2,3,4,5,6]:
		expect(result.curves[id]==original.curves[id],"Pin/neighbor-pin/discontinuity/label skip preserves original geometry")
	expect(result.pin_fractions==original.pin_fractions and result.width_scales==original.width_scales and result.parents==original.parents and result.omitted==original.omitted,"Base metadata preserved")
	expect(curves==saved,"Authored curves unchanged")
	for id: int in [0,1]:
		var child: PackedVector3Array = result.curves[id]
		expect(child[0]==sample_positions[id] and (child[1]-child[0]).dot(Vector3.UP)>0.0 and child.size()==original.curves[id].size(),"Exact root, outward edge and unchanged sample count")
		expect(absf(_length(child)-(weights[id][0]*0.12+weights[id][1]*0.13))<0.000002,"Weighted length retained")
	var disabled: Dictionary = Flow.expand(samples,positions,normals,curves,pins,weights,{"strength":0.0})
	expect(disabled.curves==original.curves and disabled.blended==0,"Strength zero byte-identical")
	var half: Dictionary = Flow.expand(samples,positions,normals,curves,pins,weights,{"strength":0.5,"labels":labels})
	expect(_jump(half.curves,0,1)>after and _jump(half.curves,0,1)<before,"Continuous strength control")
	var repeated: Dictionary = Flow.expand(samples,positions,normals,curves,pins,weights,{"labels":labels})
	expect(repeated.curves==result.curves and repeated.blend_reasons==result.blend_reasons,"Deterministic output")
	expect(Flow.expand(samples,positions,normals,curves,pins,weights,{"strength":NAN}).is_empty(),"Reject invalid strength")
	var invalid: Dictionary = Flow.expand(samples,positions,normals,curves,pins,{0:{0:0.5,1:0.3}})
	expect(invalid.curves==original.curves and invalid.blend_rejected==1,"Invalid stencil explicit fallback")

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
	var sampler := Samples.new()
	if not expect(sampler.configure(body.mesh,fitted.positions,4096),"4096 anatomical surface samples"):
		model.free()
		return
	var samples: Dictionary = sampler.evaluate(body)
	var curves: Dictionary[int,PackedVector3Array] = {}
	var labels: Dictionary = {}
	var positions: PackedVector3Array = fitted.positions
	var normals: PackedVector3Array = fitted.normals
	for id: int in positions.size():
		# Deliberately different, but compatible, directions on neighboring
		# canonical roots. The smooth field also varies slowly across scalp.
		var tangent: Vector3 = Vector3.RIGHT.slide(normals[id]).normalized()
		var sign_value: float = -1.0 if id%2==0 else 1.0
		var direction: Vector3 = (normals[id]+tangent*(0.23*sign_value+positions[id].x)).normalized()
		curves[id] = _guide(positions[id],normals[id],direction,0.10)
		labels[id] = 0 if positions[id].x<0.0 else 1
	var field := Field.new()
	if not expect(field.configure(positions,normals,labels),"Production stencil configured"):
		model.free()
		return
	var weights: Dictionary = {}
	var stencil_at: int = Time.get_ticks_usec()
	for id: int in samples.positions.size():
		var stencil: Dictionary = field.weights(samples.positions[id],samples.normals[id],samples.parents[id])
		if not stencil.is_empty():
			weights[id] = stencil
	var stencil_ms: float = (Time.get_ticks_usec()-stencil_at)/1000.0
	var base: Dictionary = Strands.expand(samples,positions,normals,curves,{})
	var result: Dictionary = Flow.expand(samples,positions,normals,curves,{},weights,{"labels":labels})
	if not expect(not result.is_empty() and result.blended>1000 and result.curves.size()==base.curves.size(),"Real scalp: substantial compatible interpolation without losing coverage"):
		model.free()
		return
	var bad: int = 0
	for id: int in result.curves:
		var child: PackedVector3Array = result.curves[id]
		if child[0]!=samples.positions[id] or child.size()!=base.curves[id].size() or (child[1]-child[0]).dot(samples.normals[id])<=0.0 or absf(_length(child)-_length(base.curves[id]))>0.000002:
			bad += 1
	expect(bad==0,"Canonical exact roots, length, sample count and outward tangent")
	var before: Array[float] = []
	var after: Array[float] = []
	# Bounded grid neighbor search measures cross-ownership jumps, away from
	# the intentional part and hairline shortening.
	var grid: Dictionary = {}
	for id: int in result.curves:
		if samples.margins[id]<0.018:
			continue
		var point: Vector3 = samples.positions[id]
		var cell := Vector3i((point/0.004).floor())
		for x: int in range(-1,2):
			for y: int in range(-1,2):
				for z: int in range(-1,2):
					for other: int in grid.get(cell+Vector3i(x,y,z),[]):
						var a: int = samples.parents[id]
						var b: int = samples.parents[other]
						if a==b or labels[a]!=labels[b] or point.distance_to(samples.positions[other])>0.004:
							continue
						before.append(_jump(base.curves,id,other))
						after.append(_jump(result.curves,id,other))
		if not grid.has(cell):
			grid[cell] = []
		grid[cell].append(id)
	before.sort()
	after.sort()
	if expect(before.size()>100,"Real cross-parent neighbor pairs"):
		var p50: int = before.size()/2
		var p95: int = floori(before.size()*0.95)
		expect(after[p50]<before[p50] and after[p95]<before[p95],"Real scalp reduces p50 and p95 boundary jumps")
		print("Canonical pairs=",before.size()," p50 mm ",before[p50]*1000.0," -> ",after[p50]*1000.0,
			" p95 mm ",before[p95]*1000.0," -> ",after[p95]*1000.0)
	print("Canonical 4096 emitted=",result.curves.size()," blended=",result.blended," rejected=",result.blend_rejected,
		" reasons=",result.blend_reasons," max_length_error=",result.max_blend_length_error," stencil_ms=",stencil_ms," base_ms=",result.build_ms," flow_ms=",result.flow_ms)
	model.free()

func _run() -> void:
	_synthetic()
	_canonical()
	print("Human groom scalp flow expansion: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
