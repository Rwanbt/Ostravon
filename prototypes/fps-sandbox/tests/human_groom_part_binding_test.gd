extends SceneTree
## Opt-in center-part parent binding, using real neutral follicle identities
## and the same fixed bindings on the feminine review morph.
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Strands = preload("res://systems/character/groom/rendering/scalp_strand_expansion.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const COUNT: int = 12288
const NEAR_ARC_M: float = 0.046
const MIDLINE_TOLERANCE_M: float = 0.001
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	var canonical := Roots.new()
	if expect(appearance.bind_model(model) and appearance.apply_anatomy(dna) and canonical.load_canonical(appearance.body_mesh().mesh),"Actual neutral foundation"):
		var body: MeshInstance3D = appearance.body_mesh()
		var neutral: Dictionary = canonical.evaluate(body)
		var sampler := Samples.new()
		if expect(sampler.configure(body.mesh,neutral.positions,COUNT,1.0,0.5,0.5,0.0),"Native review sampling recipe"):
			_test_binding(appearance,dna,body,canonical,neutral,sampler)
	model.free()
	print("PART_BINDING_CPU checks=",checks," failures=",failures)
	print("Human groom part binding: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures==0 else 1)

func _test_binding(appearance: Appearance,dna: DNA,body: MeshInstance3D,canonical: Roots,neutral: Dictionary,sampler: Samples) -> void:
	var original: Dictionary = sampler.evaluate(body)
	var original_parents: PackedInt32Array = sampler.parents.duplicate()
	var identity: Dictionary = _identity(sampler)
	var neutral_copy: Dictionary = neutral.duplicate(true)
	if not expect(original.positions.size()==COUNT and sampler.has_method("part_parent_ids"),"Actual roots and opt-in binding API"):
		return
	var mapped: Dictionary = sampler.call("part_parent_ids",neutral)
	if not expect(mapped.get("parents") is PackedInt32Array and mapped.get("changed") is int and mapped.get("refused") is int,"Binding result contract"):
		return
	var parents: PackedInt32Array = mapped.parents
	if not expect(parents.size()==COUNT,"Every root keeps one parent"):
		return
	expect(mapped==sampler.call("part_parent_ids",neutral),"Deterministic mapping")
	expect(neutral==neutral_copy and _identity(sampler)==identity and sampler.evaluate(body)==original and sampler.parents==original_parents,"No mutation of canonical anatomy, sampler identity or original sample evaluation")
	var center: Vector3 = _bounds(neutral.positions).get_center()
	var bounds: AABB = _bounds(neutral.positions)
	var changed: int = 0
	var refused: int = 0
	var opposite: int = 0
	var extra_max: float = 0.0
	for id: int in COUNT:
		var old: int = original_parents[id]
		var parent: int = parents[id]
		if not expect(parent>=0 and parent<neutral.positions.size(),"Valid mapped parent"):
			continue
		var point: Vector3 = original.positions[id]
		var normal: Vector3 = original.normals[id]
		var side: float = 1.0 if point.x>=center.x else -1.0
		var eligible: bool = _near(point,normal,bounds) and (neutral.positions[old].x-center.x)*side<0.0
		opposite += int(eligible)
		if old==parent:
			refused += int(eligible)
			continue
		changed += 1
		var old_dist: float = point.distance_to(neutral.positions[old])
		var distance: float = point.distance_to(neutral.positions[parent])
		extra_max = maxf(extra_max,distance-old_dist)
		expect(eligible and (neutral.positions[parent].x-center.x)*side>=0.0,"Changed only wrong-side near-part parent")
		expect(neutral.normals[parent].dot(normal)>=0.85 and distance<=minf(0.012,old_dist+0.004)+0.0000001,"Bounded neutral distance and compatible normal")
	expect(changed==mapped.changed and refused==mapped.refused and changed+refused==opposite,"Exact mapping accounting")
	expect(opposite==74 and changed==62 and refused==12,"Reproduce known 12288-root fixture")
	print("PART_BINDING_MAP ",JSON.stringify({"changed":changed,"refused":refused,"opposite":opposite,"max_extra_mm":extra_max*1000.0}))
	# Mutating the returned packed array must not mutate sampler state.
	var detached_result: Dictionary = sampler.call("part_parent_ids",neutral)
	var detached: PackedInt32Array = detached_result.parents
	detached[0] = (detached[0]+1)%768
	expect(sampler.parents==original_parents and sampler.call("part_parent_ids",neutral).parents==parents,"Returned binding is independent")
	_compare("neutral",body,neutral,original,parents)
	dna.set_morph("gender",-0.7)
	dna.set_morph("head_width",-0.6)
	if not expect(appearance.apply_anatomy(dna),"Feminine review morph"):
		return
	var female: Dictionary = sampler.evaluate(body)
	var remap: Dictionary = sampler.call("part_parent_ids",neutral)
	expect(remap==mapped and _identity(sampler)==identity and sampler.parents==original_parents,"Neutral parent IDs stable after morph")
	expect(female.positions.size()==COUNT and female.parents==original_parents and female.positions!=original.positions,"Same root identities on changed anatomy")
	_compare("female",body,canonical.evaluate(body),female,parents)
	expect(sampler.evaluate(body)==female and _identity(sampler)==identity,"Expansion does not mutate fitted samples")

func _identity(sampler: Samples) -> Dictionary:
	return {"triangles":sampler.triangles.duplicate(),"weights":sampler.weights.duplicate(),"parents":sampler.parents.duplicate(),"margins":sampler.margins.duplicate()}

func _bounds(points: PackedVector3Array) -> AABB:
	var bounds := AABB(points[0],Vector3.ZERO)
	for point: Vector3 in points:
		bounds = bounds.expand(point)
	return bounds

func _near(point: Vector3,normal: Vector3,bounds: AABB) -> bool:
	var q: Vector3 = (point-bounds.get_center())/(bounds.size*0.5)
	return absf(q.x)<=0.35 and q.z>=-0.55 and q.z<=0.80 and normal.y>=0.35

func _compare(label: String,body: MeshInstance3D,fitted: Dictionary,samples: Dictionary,parents: PackedInt32Array) -> void:
	var surface := Surface.new()
	if not expect(surface.fit(body) and surface.prepare_contacts(),"Fitted rest surface "+label):
		return
	var generator: GDScript = load("res://systems/character/groom/curves/reference_long_gravity.gd")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--generator-script="):
			generator = GDScript.new()
			generator.source_code = FileAccess.get_file_as_string(arg.trim_prefix("--generator-script="))
			if not expect(generator.reload()==OK,"Load independent guide generator"):
				return
	var ids: Array[int] = []
	for id: int in fitted.positions.size():
		ids.append(id)
	var guides: Dictionary = Clearance.correct(fitted,generator.generate(fitted,ids,1.0,surface),surface)
	if not expect(guides.size()==768,"Complete corrected parent guides "+label):
		return
	var world: Dictionary[int,PackedVector3Array] = {}
	for id: int in guides:
		world[id] = Transform3D(fitted.frames[id],fitted.positions[id])*guides[id]
	var alternate: Dictionary = samples.duplicate(true)
	alternate.parents = parents.duplicate()
	expect(alternate.positions==samples.positions and alternate.normals==samples.normals and alternate.frames==samples.frames and alternate.margins==samples.margins and alternate.hairline_weights==samples.hairline_weights,"Only parent IDs differ in fitted expansion "+label)
	var options: Dictionary = {"lock_transport":1.0,"lock_spread":0.6}
	var before: Dictionary = Strands.expand(samples,fitted.positions,fitted.normals,world,{},options)
	var after: Dictionary = Strands.expand(alternate,fitted.positions,fitted.normals,world,{},options)
	if not expect(not before.is_empty() and not after.is_empty() and before.omitted==0 and after.omitted==0 and before.curves.size()==COUNT and after.curves.size()==COUNT,"All daughter strands emitted "+label):
		return
	var bounds: AABB = _bounds(fitted.positions)
	var totals: Dictionary = {"near":0,"changed":0,"near_changed":0,"before_midline":0,"after_midline":0,"before_body":0,"after_body":0,"before_inward":0,"after_inward":0,"new_midline":0,"new_body":0,"new_inward":0,"unchanged":0}
	var before_dot: float = 0.0
	var after_dot: float = 0.0
	for id: int in COUNT:
		var a: PackedVector3Array = before.curves[id]
		var b: PackedVector3Array = after.curves[id]
		var point: Vector3 = samples.positions[id]
		var normal: Vector3 = samples.normals[id]
		var changed: bool = parents[id]!=samples.parents[id]
		# Different parent quaternions can introduce floating-point roundoff.
		# The root is exact; compare the first edge at the existing tolerance.
		expect(a[0]==point and b[0]==point and a[1].distance_to(b[1])<=0.000002 and (b[1]-point).normalized().dot(normal)>=0.999,"Exact root and normal-aligned first edge")
		expect(before.parents[id]==samples.parents[id] and after.parents[id]==parents[id],"Expansion uses requested parent")
		if not changed:
			expect(a==b,"Unchanged parent yields byte-identical daughter")
			totals.unchanged += 1
		else:
			totals.changed += 1
		if not _near(point,normal,bounds) and not changed:
			continue
		var ma: Dictionary = _inspect(a,normal,bounds,surface)
		var mb: Dictionary = ma if not changed else _inspect(b,normal,bounds,surface)
		totals.new_midline += int(mb.midline and not ma.midline)
		totals.new_body += int(mb.body and not ma.body)
		totals.new_inward += int(mb.inward and not ma.inward)
		if not _near(point,normal,bounds):
			continue
		totals.near += 1
		totals.near_changed += int(changed)
		for key: String in ["midline","body","inward"]:
			totals["before_"+key] += int(ma[key])
			totals["after_"+key] += int(mb[key])
		before_dot += ma.dot
		after_dot += mb.dot
	expect(totals.changed==62 and totals.unchanged==COUNT-62,"Only mapped fibres change "+label)
	expect(totals.new_midline==0 and totals.new_body==0 and totals.new_inward==0,"No newly crossing near-root fibres "+label)
	expect(totals.after_midline<totals.before_midline,"Part crossing reduced "+label)
	expect(totals.after_body<=totals.before_body and totals.after_inward<=totals.before_inward,"No aggregate near-root body regression "+label)
	totals["before_outward_dot"] = before_dot/maxi(1,totals.near)
	totals["after_outward_dot"] = after_dot/maxi(1,totals.near)
	print("PART_BINDING_EXPANSION ",label," ",JSON.stringify(totals))

func _inspect(points: PackedVector3Array,normal: Vector3,bounds: AABB,surface: Surface) -> Dictionary:
	var origin: Vector3 = points[0]
	var center_x: float = bounds.get_center().x
	var side: float = 1.0 if origin.x>=center_x else -1.0
	var arc: float = 0.0
	var midline: bool = false
	var body: bool = false
	var inward: bool = false
	var p8: Vector3 = origin
	var p24: Vector3 = origin
	for i: int in range(1,points.size()):
		var a: Vector3 = points[i-1]
		var b: Vector3 = points[i]
		var length: float = a.distance_to(b)
		if arc<=0.008 and arc+length>=0.008:
			p8 = a.lerp(b,(0.008-arc)/length)
		if arc<=0.024 and arc+length>=0.024:
			p24 = a.lerp(b,(0.024-arc)/length)
		var end: Vector3 = b if arc+length<=NEAR_ARC_M else a.lerp(b,(NEAR_ARC_M-arc)/length)
		midline = midline or (end.x-center_x)*side< -MIDLINE_TOLERANCE_M
		if i>=2:
			body = body or not surface.segment_contact(a,end).is_empty()
			for position: Vector3 in [end,a.lerp(end,0.5)]:
				var hit: Dictionary = surface.nearest_contact(position,0.020)
				inward = inward or (hit.get("sign_reliable",false) and hit.signed_distance< -0.002)
		arc += length
		if arc>=NEAR_ARC_M:
			break
	var outward: Vector3 = (Vector3.RIGHT*side).slide(normal).normalized()
	var direction: Vector3 = (p24-p8).slide(normal).normalized()
	return {"midline":midline,"body":body,"inward":inward,"dot":direction.dot(outward)}

func expect(ok: bool,message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok
