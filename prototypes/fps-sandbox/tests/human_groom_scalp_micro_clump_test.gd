extends SceneTree

const Clump = preload("res://systems/character/groom/rendering/scalp_micro_clump.gd")
const Flow = preload("res://systems/character/groom/rendering/scalp_flow_expansion.gd")
const Field = preload("res://systems/character/groom/rendering/scalp_flow_field.gd")
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Anatomical = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const RADIUS: float = 0.006
var checks: int = 0
var failures: int = 0
var max_edge_error: float = 0.0
var max_turn_increase: float = 0.0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok

func _line(root: Vector3,direction: Vector3) -> PackedVector3Array:
	var points := PackedVector3Array([root,root+Vector3.UP*0.003])
	for i: int in range(2,16):
		points.append(points[-1]+direction.normalized()*0.008)
	return points

func _fixture(positions: PackedVector3Array, directions: Array[Vector3], parents: Dictionary, pins: Dictionary = {}) -> Dictionary:
	var curves: Dictionary[int,PackedVector3Array] = {}
	var widths: Dictionary = {}
	for id: int in positions.size():
		curves[id] = _line(positions[id],directions[id])
		widths[id] = 0.8
	return {"curves":curves,"parents":parents,"pin_fractions":pins,"width_scales":widths,"omitted":0,"attached":pins.size(),"omitted_reasons":{}}

func _tip_gap(curves: Dictionary,first: int,second: int) -> float:
	var a: PackedVector3Array = curves[first]
	var b: PackedVector3Array = curves[second]
	return a[-1].distance_to(b[-1])

func _verify(before: Dictionary, after: Dictionary, labels: Dictionary, radius: float, description: String) -> bool:
	if not expect(not after.is_empty() and after.curves.size()==before.curves.size(),description+" preserves emitted IDs"):
		return false
	for key: String in before:
		if key!="curves":
			expect(after[key]==before[key],description+" preserves metadata "+key)
	var changed: int = 0
	var max_disp: float = 0.0
	var max_drift: float = 0.0
	for id: int in before.curves:
		var a: PackedVector3Array = before.curves[id]
		var b: PackedVector3Array = after.curves[id]
		if not expect(a.size()==b.size() and a[0]==b[0] and a[1]==b[1],description+" exact first two points/topology"):
			continue
		if before.pin_fractions.has(id) or labels[before.parents[id]]>=Clump.PROTECTED_LABEL:
			expect(a==b,description+" attached/protected unchanged")
		changed += int(a!=b)
		var length_a: float = 0.0
		var length_b: float = 0.0
		for i: int in range(1,a.size()):
			var edge_a: Vector3 = a[i]-a[i-1]
			var edge_b: Vector3 = b[i]-b[i-1]
			var error: float = absf(edge_a.length()-edge_b.length())
			max_edge_error = maxf(max_edge_error,error)
			expect(error<=0.000002,description+" exact edge length within 2um")
			length_a += edge_a.length()
			length_b += edge_b.length()
			max_disp = maxf(max_disp,a[i].distance_to(b[i]))
			if i>1:
				var turn_a: float = (a[i-1]-a[i-2]).angle_to(edge_a)
				var turn_b: float = (b[i-1]-b[i-2]).angle_to(edge_b)
				max_turn_increase = maxf(max_turn_increase,rad_to_deg(turn_b-turn_a))
		max_drift = maxf(max_drift,absf(length_b/length_a-1.0))
	expect(changed==after.clump_changed,description+" accurate changed count")
	expect(max_disp<=minf(0.003,0.45*radius)+0.000002,description+" displacement bound")
	expect(max_drift<0.03,description+" arc drift under 3 percent")
	expect(after.clump_min_tip_ratio>=0.55,description+" fixed anchor tip floor")
	expect(after.clump_max_candidates<=27*Clump.MAX_ANCHORS_PER_CELL,description+" bounded candidate search")
	if changed>0:
		expect(after.clump_mean_separation_after_m<after.clump_mean_separation_before_m,description+" accepted attraction reduces separation")
	print("CLUMP ",description," changed=",changed," anchors=",after.clump_anchors," rejected=",after.clump_rejected," protected=",after.clump_skipped_protected," pinned=",after.clump_skipped_pins," flyaways=",after.clump_flyaways," candidate_checks=",after.clump_candidate_checks," max_candidates=",after.clump_max_candidates," mean separation mm=",after.clump_mean_separation_before_m*1000.0," -> ",after.clump_mean_separation_after_m*1000.0," max displacement mm=",max_disp*1000.0," max relative arc drift=",max_drift," min tip ratio=",after.clump_min_tip_ratio," ms=",after.clump_ms)
	return true

func _synthetic() -> void:
	var positions := PackedVector3Array([Vector3.ZERO,Vector3.RIGHT*0.002,Vector3.RIGHT*0.003,Vector3.RIGHT*0.004,Vector3.RIGHT*0.005,Vector3.RIGHT*0.0015,Vector3.RIGHT*0.0025])
	var directions: Array[Vector3] = [Vector3.UP,Vector3.UP,Vector3.UP,Vector3.DOWN,Vector3.UP,Vector3.UP,Vector3.UP]
	var parents: Dictionary = {0:0,1:0,2:1,3:0,4:2,5:2,6:0}
	var labels: Dictionary = {0:0,1:1,2:770}
	var source: Dictionary = _fixture(positions,directions,parents,{6:[0.5]})
	var saved: Dictionary = source.duplicate(true)
	var full: Dictionary = Clump.apply(source,positions,labels,1.0,RADIUS)
	if _verify(source,full,labels,RADIUS,"synthetic"):
		expect(full.clump_changed==1,"Only compatible unprotected member changes")
		expect(full.curves[0]==source.curves[0],"Fixed anchor unchanged")
		for id: int in [2,3,4,5,6]:
			expect(full.curves[id]==source.curves[id],"Cross-label, opposing, protected and pinned unchanged")
		expect(full.clump_skipped_protected==2 and full.clump_skipped_pins==1,"Exact skip metrics")
		var gap: float = _tip_gap(source.curves,0,1)
		var after: float = _tip_gap(full.curves,0,1)
		expect(after<gap*0.8 and after>=gap*0.55,"Synthetic tip attraction without collapse")
		var half: Dictionary = Clump.apply(source,positions,labels,0.5,RADIUS)
		expect(not half.is_empty() and _tip_gap(half.curves,0,1)>after and _tip_gap(half.curves,0,1)<gap,"Smooth strength")
		expect(source==saved,"No source mutation")
		var reversed: Dictionary[int,PackedVector3Array] = {}
		for id: int in range(6,-1,-1):
			reversed[id] = source.curves[id]
		var reordered: Dictionary = source.duplicate(true)
		reordered.curves = reversed
		expect(Clump.apply(reordered,positions,labels,1.0,RADIUS).curves==full.curves,"Independent of dictionary insertion order")
	var disabled: Dictionary = Clump.apply(source,positions,labels,0.0,RADIUS,1.0)
	expect(disabled.curves==source.curves and disabled.clump_changed==0,"Disabled exact even with flyaway")
	expect(Clump.apply(source,positions,labels,-0.1,RADIUS).is_empty(),"Reject invalid strength")
	expect(Clump.apply(source,positions,labels,1.0,NAN).is_empty(),"Reject nonfinite radius")
	expect(Clump.apply(source,positions,labels,1.0,0.021).is_empty(),"Reject excessive radius")
	expect(Clump.apply(source,positions,labels,1.0,RADIUS,1.1).is_empty(),"Reject invalid flyaway")
	expect(Clump.apply(source,positions,{0:0},1.0,RADIUS).is_empty(),"Reject missing labels")
	# Adversarial crowded cell: distinct labels cannot create an unbounded
	# bucket, nor can a rejected candidate silently cross a partition.
	var many := PackedVector3Array()
	var dirs: Array[Vector3] = []
	var many_parents: Dictionary = {}
	var many_labels: Dictionary = {}
	for id: int in 128:
		many.append(Vector3(0.00001*id,0,0))
		dirs.append(Vector3.UP)
		many_parents[id] = id
		many_labels[id] = id
	var crowded: Dictionary = _fixture(many,dirs,many_parents)
	var isolated: Dictionary = Clump.apply(crowded,many,many_labels,1.0,RADIUS)
	expect(not isolated.is_empty() and isolated.curves==crowded.curves and isolated.clump_anchors==Clump.MAX_ANCHORS_PER_CELL and isolated.clump_max_candidates<=Clump.MAX_ANCHORS_PER_CELL,"Crowded grid remains bounded and partition safe")

func _canonical() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(DNA.new()),"Canonical real body"):
		model.free()
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var canonical := Roots.new()
	if not expect(canonical.load_canonical(body.mesh),"Canonical roots"):
		model.free()
		return
	var fitted: Dictionary = canonical.evaluate(body)
	var ids: Array[int] = []
	var labels: Dictionary = {}
	for id: int in fitted.positions.size():
		ids.append(id)
		labels[id] = 0 if fitted.positions[id].x<0.0 else 1
	# Reserve a real sculpted/group partition and a real pinned parent.
	labels[0] = 768
	var pins: Dictionary = {1:[0.5]}
	var local: Dictionary = Anatomical.generate(fitted,ids,0.12,0,{"hairline_flow":0.5})
	var surface := Surface.new()
	if not expect(local.size()==ids.size() and surface.fit(body) and surface.prepare_contacts(),"Anatomical guide fixture"):
		model.free()
		return
	var corrected: Dictionary = Clearance.correct(fitted,local,surface)
	if not expect(corrected.size()==ids.size(),"Actual corrected guide geometry"):
		model.free()
		return
	var curves: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		curves[id] = Transform3D(fitted.frames[id],fitted.positions[id])*corrected[id]
	var field := Field.new()
	if not expect(field.configure(fitted.positions,fitted.normals,labels),"Real canonical flow partitions"):
		model.free()
		return
	for count: int in [3072,12288]:
		var sampler := Samples.new()
		if not expect(sampler.configure(body.mesh,fitted.positions,count),"Real independent root sampling"):
			continue
		var samples: Dictionary = sampler.evaluate(body)
		var weights: Dictionary = {}
		for id: int in count:
			var stencil: Dictionary = field.weights(samples.positions[id],samples.normals[id],samples.parents[id])
			if stencil.size()>1:
				weights[id] = stencil
		var expanded: Dictionary = Flow.expand(samples,fitted.positions,fitted.normals,curves,pins,weights,{"strength":0.5,"labels":labels})
		if not expect(not expanded.is_empty() and expanded.curves.size()>count*0.95 and expanded.blended>0,"Real flow-expanded strands"):
			continue
		var saved: Dictionary = expanded.duplicate(true)
		var clumped: Dictionary = Clump.apply(expanded,samples.positions,labels,0.75,RADIUS,0.0)
		if not _verify(expanded,clumped,labels,RADIUS,str(count)+" real"):
			continue
		expect(clumped.clump_changed>count*0.15,"Substantial real compatible clumping")
		expect(clumped.clump_skipped_protected>0 and clumped.clump_skipped_pins>0,"Actual protected and attached children present")
		expect(expanded==saved,"Real source immutable")
		var flyaway: Dictionary = Clump.apply(expanded,samples.positions,labels,0.75,RADIUS,0.8)
		if _verify(expanded,flyaway,labels,RADIUS,str(count)+" real flyaway"):
			expect(flyaway.clump_flyaways>0 and flyaway.curves!=clumped.curves,"Flyaway produces sparse relaxation")
			expect(flyaway.clump_anchors==clumped.clump_anchors,"Flyaway leaves anchor topology unchanged")
			var repeated: Dictionary = Clump.apply(expanded,samples.positions,labels,0.75,RADIUS,0.8)
			expect(repeated.curves==flyaway.curves,"Deterministic real flyaway")
		var zero: Dictionary = Clump.apply(expanded,samples.positions,labels,0.0,RADIUS)
		expect(zero.curves==expanded.curves,"Real disabled byte-identical")
	model.free()

func _run() -> void:
	_synthetic()
	_canonical()
	print("Max edge error um=",max_edge_error*1000000.0," max adjacent turn increase deg=",max_turn_increase)
	print("Human groom scalp micro clump: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
