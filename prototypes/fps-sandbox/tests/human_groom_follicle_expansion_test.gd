extends SceneTree
const Expansion = preload("res://systems/character/groom/rendering/follicle_expansion.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _run() -> void:
	var expansion := Expansion.new()
	var roots := PackedVector3Array([Vector3.ZERO,Vector3(0.01,0,0),Vector3(0.02,0,0),Vector3(0.03,0,0)])
	var normals := PackedVector3Array([Vector3.UP,Vector3(0.5,0.8660254,0),Vector3.DOWN,Vector3.DOWN])
	var ids: Array[int] = [3,0]
	expect(expansion.configure(roots,normals,ids),"Valid root assignment")
	expect(expansion.parent_of(0)==0 and expansion.parent_of(3)==3,"Authored guide ownership")
	expect(expansion.parent_of(1)==0 and expansion.parent_of(2)==3,"Orientation-compatible nearest parent")
	var guides: Dictionary[int,PackedVector3Array] = {
		0:PackedVector3Array([roots[0],Vector3(0,0.01,0),Vector3(0,0.02,0.005),Vector3(0.01,0.03,0.01)]),
		3:PackedVector3Array([roots[3],Vector3(0.03,-0.01,0),Vector3(0.03,-0.02,0.005),Vector3(0.02,-0.03,0.01)])
	}
	var children: Dictionary[int,PackedVector3Array] = expansion.expand(roots,normals,guides)
	expect(children.size()==2 and not children.has(0) and not children.has(3),"Generated children exclude authored guides")
	for id: int in children:
		var parent: PackedVector3Array = guides[expansion.parent_of(id)]
		var child: PackedVector3Array = children[id]
		expect(child[0]==roots[id],"Exact child root")
		expect((child[1]-child[0]).normalized().dot(normals[id])>0.99999,"Transports outward tangent")
		for index: int in range(1,child.size()):
			expect(absf(child[index].distance_to(child[index-1])-parent[index].distance_to(parent[index-1]))<0.000001,"Exact segment length")
	expect(children==expansion.expand(roots,normals,guides),"Deterministic output")
	var moved: PackedVector3Array = roots.duplicate()
	moved[1] = Vector3(0.05,0.02,0)
	var refitted: Dictionary[int,PackedVector3Array] = expansion.expand(moved,normals,guides)
	expect(refitted[1][0]==moved[1] and expansion.parent_of(1)==0,"Stable parent across anatomy refit")
	var duplicates: Array[int] = [0,0]
	expect(not expansion.configure(roots,normals,duplicates) and expansion.parent_of(1)==0,"Invalid assignment rejected atomically")
	var subset: Dictionary[int,PackedVector3Array] = {0:guides[0]}
	expect(expansion.expand(roots,normals,subset).size()==1,"Missing parent not silently regenerated")
	_check_blending()
	_check_canonical()
	await process_frame
	print("Human groom follicle expansion: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)


func _check_blending() -> void:
	var expansion := Expansion.new()
	var roots := PackedVector3Array([Vector3.ZERO,Vector3(0.04,0,0),Vector3(0.019,0,0),Vector3(0.021,0,0),Vector3(0.02,0,0)])
	var normals := PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP])
	var ids: Array[int] = [1,0]
	var guides: Dictionary[int,PackedVector3Array] = {
		0:PackedVector3Array([roots[0],roots[0]+Vector3(0,0.004,0),roots[0]+Vector3(-0.006,0.016,0),roots[0]+Vector3(-0.012,0.028,0)]),
		1:PackedVector3Array([roots[1],roots[1]+Vector3(0,0.004,0),roots[1]+Vector3(0.004,0.012,0),roots[1]+Vector3(0.008,0.020,0),roots[1]+Vector3(0.012,0.028,0)])
	}
	var saved: Dictionary[int,PackedVector3Array] = {0:guides[0].duplicate(),1:guides[1].duplicate()}
	expect(expansion.configure(roots,normals,ids),"Analytic nearest configuration")
	var nearest: Dictionary = expansion.expand(roots,normals,guides)
	expect(expansion.configure_blend(roots,normals,ids,{0:2,1:2},{0:7,1:7}),"Compatible blend configuration")
	var blended: Dictionary = expansion.expand(roots,normals,guides)
	expect(blended.size()==3 and not blended.has(0) and not blended.has(1),"Blended children exclude authored guides")
	for id: int in blended:
		var sources: Dictionary = expansion.blend_sources(id)
		expect(sources.size()==2,"Two compatible contributing guides")
		_check_child(id,blended[id],roots,normals,guides,sources)
	var nearest_jump: float = _tip_jump(nearest,roots,normals,2,3)
	var blended_jump: float = _tip_jump(blended,roots,normals,2,3)
	expect(blended_jump<nearest_jump*0.25,"Smooth compatible boundary across nearest ownership")
	expect(expansion.parent_of(2)==0 and expansion.parent_of(3)==1,"Canonical nearest anchor retained")
	expect(expansion.parent_of(4)==0,"Equal-distance ownership uses lowest guide ID")
	expect(expansion.expand(roots,normals,guides)==blended,"Repeated interpolation deterministic")
	var reversed: Array[int] = [0,1]
	expect(expansion.configure_blend(roots,normals,reversed,{0:2,1:2},{0:7,1:7}),"Reordered configuration")
	expect(expansion.expand(roots,normals,guides)==blended,"Guide ID order independent")
	expect(guides==saved,"Authored guides remain byte-for-byte unchanged")
	var diagnostics: Dictionary = expansion.blend_sources(2)
	diagnostics.clear()
	expect(expansion.blend_sources(2).size()==2,"Source metadata returned defensively")
	print("Analytic boundary tip jump mm nearest/blend=",nearest_jump*1000.0,"/",blended_jump*1000.0)
	expect(not expansion.configure_blend(roots,normals,ids,{0:"invalid"}),"Invalid metadata rejected")
	expect(expansion.expand(roots,normals,guides)==blended,"Failed blend configuration is atomic")
	for labels: Dictionary in [{"profiles":{0:2,1:3},"groups":{}},{"profiles":{},"groups":{0:7,1:8}},{"profiles":{0:2},"groups":{}},{"profiles":{},"groups":{0:7}}]:
		expect(expansion.configure_blend(roots,normals,ids,labels.profiles,labels.groups),"Separate metadata partitions")
		var children: Dictionary = expansion.expand(roots,normals,guides)
		expect(children.size()==3 and expansion.blend_sources(2)=={0:1.0} and expansion.blend_sources(3)=={1:1.0},"No blending across profile/group/unknown boundary")
	expect(expansion.configure_blend(roots,normals,ids,{}, {0:7,1:8,2:8,3:9}),"Explicit child group assignment")
	var grouped: Dictionary = expansion.expand(roots,normals,guides)
	expect(expansion.parent_of(2)==1 and expansion.blend_sources(2)=={1:1.0} and not grouped.has(3),"Explicit child cannot cross group even if nearer")
	expect(expansion.configure_blend(roots,normals,ids),"Shape compatibility configuration")
	var opposed: Dictionary[int,PackedVector3Array] = guides.duplicate()
	opposed[0] = PackedVector3Array([roots[0],roots[0]+Vector3(0,0.004,0),roots[0]+Vector3(-0.012,0.004,0),roots[0]+Vector3(-0.024,0.004,0)])
	opposed[1] = PackedVector3Array([roots[1],roots[1]+Vector3(0,0.004,0),roots[1]+Vector3(0.012,0.004,0),roots[1]+Vector3(0.024,0.004,0)])
	expansion.expand(roots,normals,opposed)
	expect(expansion.blend_sources(2)=={0:1.0} and expansion.blend_sources(3)=={1:1.0},"Opposed tangent fields never averaged")
	var length_step: Dictionary[int,PackedVector3Array] = guides.duplicate()
	var stretched := PackedVector3Array()
	for point: Vector3 in guides[1]:
		stretched.append(roots[1]+(point-roots[1])*2.0)
	length_step[1] = stretched
	expansion.expand(roots,normals,length_step)
	expect(expansion.blend_sources(2)=={0:1.0} and expansion.blend_sources(3)=={1:1.0},"Length discontinuities never averaged")
	var changed_normals: PackedVector3Array = normals.duplicate()
	changed_normals[1] = Vector3(0.95,0.3122499,0)
	expansion.expand(roots,changed_normals,guides)
	expect(expansion.blend_sources(2)=={0:1.0},"Morph-time normal gate excludes tilted candidate")
	expect(expansion.configure_blend(roots,changed_normals,ids),"Canonical normal compatibility configuration")
	expansion.expand(roots,normals,guides)
	expect(expansion.blend_sources(2)=={0:1.0},"Canonical normal gate persists across refit")
	expect(expansion.configure_blend(roots,normals,ids),"Restore compatible configuration")
	var missing: Dictionary[int,PackedVector3Array] = {0:guides[0]}
	var omitted: Dictionary = expansion.expand(roots,normals,missing)
	expect(not omitted.has(3) and expansion.blend_sources(3).is_empty(),"Missing anchor not replaced across ownership")
	var inward: Dictionary[int,PackedVector3Array] = guides.duplicate()
	inward[0] = PackedVector3Array([roots[0],roots[0]+Vector3.DOWN*0.004,roots[0]+Vector3.DOWN*0.02,roots[0]+Vector3.DOWN*0.03])
	var invalid: Dictionary = expansion.expand(roots,normals,inward)
	expect(not invalid.has(2),"Invalid source pin cannot generate inward child")
	var added: Dictionary[int,PackedVector3Array] = guides.duplicate()
	added[2] = guides[0].duplicate()
	expect(not expansion.expand(roots,normals,added).has(2),"Unexpected authored ID still not overwritten")
	expect(expansion.configure(roots,normals,ids),"Legacy reconfiguration disables blend")
	expect(expansion.expand(roots,normals,guides)==nearest,"Legacy exact nearest restored")
	_check_contributor_cap()


func _check_contributor_cap() -> void:
	var expansion := Expansion.new()
	var positions := PackedVector3Array([Vector3(-0.02,0,0),Vector3(0.02,0,0),Vector3(0,0,0.025),Vector3(0,0,-0.03),Vector3.ZERO])
	var normals := PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP])
	var ids: Array[int] = [3,2,1,0]
	var guides: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		var root_pos: Vector3 = positions[id]
		guides[id] = PackedVector3Array([root_pos,root_pos+Vector3.UP*0.004,root_pos+Vector3(0,0.015,0),root_pos+Vector3(0,0.03,0)])
	expect(expansion.configure_blend(positions,normals,ids,{}, {},2),"Two-source limit configuration")
	var children: Dictionary = expansion.expand(positions,normals,guides)
	var sources: Dictionary = expansion.blend_sources(4)
	expect(children.size()==1 and sources.size()==2 and sources.has(0) and sources.has(1),"Nearest compatible contributors respect configured cap")
	expect(absf(sources[0]-sources[1])<0.000001,"Equal canonical distances get equal weights")
	_check_child(4,children[4],positions,normals,guides,sources)
	expect(not expansion.configure_blend(positions,normals,ids,{}, {},9),"Out-of-range contributor count rejected")
	expect(expansion.expand(positions,normals,guides)==children,"Invalid contributor count leaves previous configuration")


func _check_child(id: int, points: PackedVector3Array, roots: PackedVector3Array, normals: PackedVector3Array, guides: Dictionary, sources: Dictionary) -> void:
	var target: float = 0.0
	var sum: float = 0.0
	for source: int in sources:
		target += _length(guides[source])*sources[source]
		sum += sources[source]
	expect(absf(sum-1.0)<0.000001,"Normalized contributor weights")
	expect(points[0]==roots[id],"Exact fitted child root")
	expect((points[1]-points[0]).dot(normals[id])>0.0,"Positive outward pin")
	expect(absf(_length(points)-target)<=maxf(Expansion.ARC_LENGTH_ABS_TOL,target*Expansion.ARC_LENGTH_REL_TOL),"Explicit weighted length bound")


static func _length(points: PackedVector3Array) -> float:
	var result: float = 0.0
	for i: int in range(1,points.size()):
		result += points[i].distance_to(points[i-1])
	return result


static func _tip_jump(curves: Dictionary, roots: PackedVector3Array, normals: PackedVector3Array, a: int, b: int) -> float:
	var tip_a: Vector3 = curves[a][-1]-roots[a]
	var tip_b: Vector3 = curves[b][-1]-roots[b]
	return tip_a.distance_to(Quaternion(normals[b],normals[a])*tip_b)


func _check_canonical() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	if not appearance.bind_model(model) or not appearance.apply(dna):
		expect(false,"Canonical model setup")
		model.queue_free()
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var root_set := Roots.new()
	if not root_set.load_canonical(body.mesh):
		expect(false,"Canonical root table setup")
		model.queue_free()
		return
	var neutral: Dictionary = root_set.evaluate(body)
	var ids: Array[int] = []
	var profiles: Dictionary = {}
	var groups: Dictionary = {}
	for id: int in range(0,neutral.positions.size(),16):
		ids.append(id)
		profiles[id] = 2
		groups[id] = 5
	var nearest := Expansion.new()
	var blend := Expansion.new()
	expect(nearest.configure(neutral.positions,neutral.normals,ids),"Canonical nearest ownership")
	var started: int = Time.get_ticks_usec()
	expect(blend.configure_blend(neutral.positions,neutral.normals,ids,profiles,groups),"Canonical multi-guide ownership")
	print("Canonical configure blend ms=",(Time.get_ticks_usec()-started)/1000.0," guide count=",ids.size())
	var parents: PackedInt32Array = blend._parents.duplicate()
	var split_groups: Dictionary = {}
	var split_profiles: Dictionary = {}
	for id: int in neutral.positions.size():
		split_groups[id] = 5 if neutral.positions[id].x<0.0 else 6
		if ids.has(id):
			split_profiles[id] = 2 if split_groups[id]==5 else 3
	var parted := Expansion.new()
	expect(parted.configure_blend(neutral.positions,neutral.normals,ids,split_profiles,split_groups),"Explicit canonical midline part configuration")
	var split_parents: PackedInt32Array = parted._parents.duplicate()
	var pairs: Array[Vector2i] = []
	for a: int in neutral.positions.size():
		if ids.has(a) or nearest.parent_of(a)<0:
			continue
		for b: int in range(a+1,neutral.positions.size()):
			if ids.has(b) or nearest.parent_of(b)<0 or nearest.parent_of(a)==nearest.parent_of(b):
				continue
			if neutral.positions[a].distance_to(neutral.positions[b])<=0.012 and neutral.normals[a].dot(neutral.normals[b])>=0.9:
				pairs.append(Vector2i(a,b))
	expect(not pairs.is_empty(),"Neighbor pairs across nearest ownership boundary")
	for morphs: Dictionary in [{},{"height":-0.8,"head_width":0.6},{"height":0.8,"head_height":-0.45,"weight":0.45},{"gender":-0.7,"head_width":-0.6}]:
		dna = DNA.new()
		for key: String in morphs:
			expect(dna.set_morph(key,morphs[key]),"Valid fixture morph")
		expect(appearance.apply_anatomy(dna),"Apply morphology")
		var fitted: Dictionary = root_set.evaluate(body)
		var guides: Dictionary[int,PackedVector3Array] = {}
		for id: int in ids:
			var root_pos: Vector3 = fitted.positions[id]
			var normal: Vector3 = fitted.normals[id]
			var length: float = 0.038+neutral.positions[id].x*0.10
			var direction: Vector3 = (normal+Vector3(0.12+neutral.positions[id].x*2.0,0.0,0.20)).normalized()
			var points := PackedVector3Array([root_pos,root_pos+normal*0.003])
			var segments: int = 4+(id/16)%4
			for i: int in range(2,segments+1):
				points.append(points[-1]+direction*((length-0.003)/float(segments-1)))
			guides[id] = points
		var saved: Dictionary[int,PackedVector3Array] = {}
		for id: int in guides:
			saved[id] = guides[id].duplicate()
		started = Time.get_ticks_usec()
		var nearest_children: Dictionary = nearest.expand(fitted.positions,fitted.normals,guides)
		var nearest_ms: float = (Time.get_ticks_usec()-started)/1000.0
		started = Time.get_ticks_usec()
		var blend_children: Dictionary = blend.expand(fitted.positions,fitted.normals,guides)
		var blend_ms: float = (Time.get_ticks_usec()-started)/1000.0
		var mixed: int = 0
		var max_error: float = 0.0
		var min_pin: float = INF
		var mismatches: int = 0
		for id: int in blend_children:
			var sources: Dictionary = blend.blend_sources(id)
			if sources.size()>1:
				mixed += 1
			var target: float = 0.0
			var sum: float = 0.0
			for parent: int in sources:
				target += _length(guides[parent])*sources[parent]
				sum += sources[parent]
			var child: PackedVector3Array = blend_children[id]
			var error: float = absf(_length(child)-target)
			max_error = maxf(max_error,error)
			var pin: float = (child[1]-child[0]).dot(fitted.normals[id])
			min_pin = minf(min_pin,pin)
			if guides.has(id) or child[0]!=fitted.positions[id] or pin<=0.0 or absf(sum-1.0)>0.000001 or error>maxf(Expansion.ARC_LENGTH_ABS_TOL,target*Expansion.ARC_LENGTH_REL_TOL):
				mismatches += 1
		expect(blend_children.size()==nearest_children.size(),"No coverage loss vs nearest on valid smooth fixture")
		expect(mismatches==0 and mixed>blend_children.size()*0.5,"Canonical mixed coverage, weighted length, root, outward pin")
		expect(guides==saved and blend._parents==parents,"Morph expansion preserves guides and neutral ownership")
		var nearest_jumps: Array[float] = []
		var blend_jumps: Array[float] = []
		var improvements: int = 0
		for pair: Vector2i in pairs:
			if not nearest_children.has(pair.x) or not nearest_children.has(pair.y) or not blend_children.has(pair.x) or not blend_children.has(pair.y):
				continue
			var a: float = _tip_jump(nearest_children,fitted.positions,fitted.normals,pair.x,pair.y)
			var b: float = _tip_jump(blend_children,fitted.positions,fitted.normals,pair.x,pair.y)
			nearest_jumps.append(a*1000.0)
			blend_jumps.append(b*1000.0)
			if b<a:
				improvements += 1
		var before: Vector2 = _percentiles(nearest_jumps)
		var after: Vector2 = _percentiles(blend_jumps)
		expect(after.x<before.x and after.y<before.y,"Smooth canonical fixture reduces boundary tip jump p50/p95")
		expect(blend.expand(fitted.positions,fitted.normals,guides)==blend_children,"Deterministic canonical morph output")
		print("Canonical blend ",morphs," children=",blend_children.size()," mixed=",mixed," max_length_error_mm=",max_error*1000.0," min_pin_mm=",min_pin*1000.0," boundary_pairs=",nearest_jumps.size()," improved=",improvements," nearest_jump_mm p50/p95=",before," blend_jump_mm=",after," nearest_ms=",nearest_ms," blend_ms=",blend_ms)
		var parted_children: Dictionary = parted.expand(fitted.positions,fitted.normals,guides)
		var across: int = 0
		var invalid: int = 0
		var mixed_parted: int = 0
		for id: int in parted_children:
			var sources: Dictionary = parted.blend_sources(id)
			var child: PackedVector3Array = parted_children[id]
			var target: float = 0.0
			var weight_sum: float = 0.0
			if sources.size()>1:
				mixed_parted += 1
			for parent: int in sources:
				if split_groups[parent]!=split_groups[id] or split_profiles[parent]!=split_profiles[parted.parent_of(id)]:
					across += 1
				target += _length(guides[parent])*sources[parent]
				weight_sum += sources[parent]
			if guides.has(id) or child[0]!=fitted.positions[id] or (child[1]-child[0]).dot(fitted.normals[id])<=0.0 or absf(weight_sum-1.0)>0.000001 or absf(_length(child)-target)>maxf(Expansion.ARC_LENGTH_ABS_TOL,target*Expansion.ARC_LENGTH_REL_TOL):
				invalid += 1
		expect(across==0 and invalid==0 and mixed_parted>0,"Explicit real root part never mixes other group/profile")
		expect(parted._parents==split_parents and guides==saved,"Part ownership and authored shapes preserved across morphology")
		print("Canonical explicit part ",morphs," children=",parted_children.size()," mixed=",mixed_parted," across=",across," invalid=",invalid)
	model.queue_free()


static func _percentiles(values: Array[float]) -> Vector2:
	if values.is_empty():
		return Vector2.INF
	values.sort()
	return Vector2(values[values.size()/2],values[floori(values.size()*0.95)])
