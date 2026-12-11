extends SceneTree

const Attached = preload("res://systems/character/groom/rendering/attached_follicle_expansion.gd")
const Expansion = preload("res://systems/character/groom/rendering/follicle_expansion.gd")
const Accessory = preload("res://systems/character/groom/rendering/guide_accessory_preview.gd")
const Gather = preload("res://systems/character/groom/editing/guide_gather.gd")
const Tied = preload("res://systems/character/groom/editing/guide_tied_style.gd")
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

func _line(origin: Vector3, direction: Vector3, length: float, count: int) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i: int in count:
		points.append(origin+direction*(length*i/(count-1)))
	return points

func _record(ids: Array[int], axis: Vector3, fraction: float) -> Dictionary:
	return {"name":"Fixture","kind":0,"members":ids,"fraction":fraction,"radius_m":0.004,"axis":axis,"color":Color.WHITE}

func _point_at_fraction(points: PackedVector3Array, fraction: float) -> Vector3:
	var length: float = 0.0
	for i: int in range(1,points.size()):
		length += points[i].distance_to(points[i-1])
	var target: float = length*fraction
	var travelled: float = 0.0
	for i: int in range(1,points.size()):
		var edge: float = points[i].distance_to(points[i-1])
		if travelled+edge>=target:
			return points[i-1].lerp(points[i],(target-travelled)/edge)
		travelled += edge
	return points[-1]

func _test_synthetic() -> void:
	var guides: Dictionary = {0:_line(Vector3.RIGHT*0.003,Vector3.UP,0.14,8),
		1:_line(Vector3.LEFT*0.003,Vector3.UP,0.14,8),
		2:_line(Vector3.RIGHT*0.08,Vector3.UP,0.14,8)}
	var expanded: Dictionary = {10:_line(Vector3.RIGHT*0.023,Vector3.UP,0.14,11),
		11:_line(Vector3.RIGHT*0.09,Vector3.UP,0.14,8),
		12:_line(Vector3.RIGHT*0.5,Vector3.UP,0.14,8),
		13:_line(Vector3.RIGHT*0.023,Vector3.UP,0.14,8)}
	var parents: Dictionary = {10:0,11:2,12:0,13:0}
	var records: Dictionary = {7:_record([0,1],Vector3.UP,0.45)}
	var fit: Dictionary = Accessory.fit(records[7],guides,guides,Basis.IDENTITY)
	if not expect(fit.valid,"Synthetic valid tie"):
		return
	var sources: Dictionary = {13:{0:0.5,2:0.5}}
	var saved: Dictionary = guides.duplicate(true)
	var saved_expanded: Dictionary = expanded.duplicate(true)
	var result: Dictionary = Attached.correct(expanded,guides,parents,records,{7:fit},sources)
	if not expect(result.corrected==1 and result.omitted==2 and result.curves.size()==2,"Correct, unaffected and omitted children accounted: "+str(result.omitted_reasons)):
		return
	expect(result.curves[11]==expanded[11] and not result.pin_fractions.has(11),"Unattached child byte-identical")
	expect(result.omitted_reasons[13]=="cross_accessory_blend" and not result.curves.has(12),"Mixed and unsuitable children explicitly omitted")
	expect(result.curves[10][0]==expanded[10][0] and result.curves[10][1]==expanded[10][1],"Exact root and tangent pins")
	var child_handle: Vector3 = _point_at_fraction(result.curves[10],result.pin_fractions[10][0])
	var parent_handle: Vector3 = _point_at_fraction(guides[0],result.pin_fractions[0][0])
	expect(child_handle.distance_to(parent_handle)<0.0015,"Actual child and parent arc pin proximity")
	expect(absf(result.pin_fractions[0][0]-3.0/7.0)<0.000001,"Guide pin uses sampled handle, not nominal 45%")
	expect(absf((child_handle-fit.center).dot(fit.axis))<0.000002 and (child_handle-fit.center).slide(fit.axis).length()<records[7].radius_m,"Child handle inside ring")
	expect(guides==saved and expanded==saved_expanded,"No source geometry mutation")
	expect(result==Attached.correct(expanded,guides,parents,records,{7:fit},sources),"Deterministic output")
	var empty: Dictionary = Attached.correct({},guides,{},records,{7:fit})
	expect(empty.pin_fractions.size()==2 and empty.corrected==0,"Authored pins published even without children")
	var stale: Dictionary = Attached.correct(expanded,guides,parents,records,{7:{"valid":false}},sources)
	expect(stale.corrected==0 and stale.omitted==3 and stale.curves.size()==1 and stale.pin_fractions.is_empty() and stale.invalid_guides.size()==2,"Stale attachment omits affected children only")
	expect(Attached.correct(expanded,guides,parents,{},{}).curves==expanded,"No attachment preserves expansion exactly")
	# Rigid equivariance verifies the approach uses common body space.
	var motion := Transform3D(Basis(Vector3(0.3,1,0.7).normalized(),0.55),Vector3(0.04,0.12,-0.05))
	var moved_guides: Dictionary = {}
	var moved_children: Dictionary = {}
	for id: int in guides:
		moved_guides[id] = motion*guides[id]
	for id: int in expanded:
		moved_children[id] = motion*expanded[id]
	var moved_fit: Dictionary = Accessory.fit(records[7],guides,moved_guides,motion.basis)
	var moved: Dictionary = Attached.correct(moved_children,moved_guides,parents,records,{7:moved_fit},sources)
	expect(moved.corrected==1 and moved.omitted==2,"Rigid transform keeps eligibility")
	if moved.curves.has(10):
		var max_error: float = 0.0
		for i: int in result.curves[10].size():
			max_error = maxf(max_error,moved.curves[10][i].distance_to(motion*result.curves[10][i]))
		expect(max_error<0.000002,"Rigid transform equivariance")

func _canonical() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(DNA.new()),"Canonical model anatomy"):
		model.free()
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var roots := Roots.new()
	if not expect(roots.load_canonical(body.mesh),"Canonical roots loaded"):
		model.free()
		return
	var fitted: Dictionary = roots.evaluate(body)
	if not expect(fitted.positions.size()==768,"768 anatomical roots"):
		model.free()
		return
	var ids: Array[int] = [323,95,613,572,62,661,150,385,546]
	var direction: Vector3 = Vector3(0,-0.62,-0.78).normalized()
	var data: Dictionary = {"sources":{},"frames":{}}
	var pins: Vector3 = Vector3.ZERO
	for id: int in ids:
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		var axis: Vector3 = frame.basis.inverse()*direction
		var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*(0.32/48.0)])
		for edge: int in range(2,49):
			points.append(points[-1]+axis*(0.32/48.0))
		data.sources[id] = points
		data.frames[id] = frame
		pins += frame*points[1]/float(ids.size())
	var center: Vector3 = Gather.centroid(data.sources,data.frames,0.45)
	var styled: Dictionary = Tied.style(data,pins.lerp(center,0.9),direction,0.45,0.004)
	if not expect(not styled.is_empty(),"Nine-guide real-root 4mm style"):
		model.free()
		return
	var guides: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		guides[id] = data.frames[id]*styled.changes[id]
	var record: Dictionary = _record(ids,direction,0.45)
	var fit: Dictionary = Accessory.fit(record,styled.changes,guides,Basis.IDENTITY)
	if not expect(fit.valid,"Canonical tie fit"):
		model.free()
		return
	_sparse_fixture(fitted,guides,ids,record,fit)
	# Include an unbound population, with an explicit compatibility partition.
	var guide_ids: Array[int] = ids.duplicate()
	var labels: Dictionary = {}
	for id: int in ids:
		labels[id] = 1
	for id: int in range(0,768,8):
		if ids.has(id):
			continue
		guide_ids.append(id)
		labels[id] = 0
		guides[id] = _line(fitted.positions[id],fitted.normals[id],0.12,16)
	var expansion := Expansion.new()
	if not expect(expansion.configure_blend(fitted.positions,fitted.normals,guide_ids,{},labels),"Partitioned blend ownership"):
		model.free()
		return
	var expanded: Dictionary = expansion.expand(fitted.positions,fitted.normals,guides)
	var parents: Dictionary = {}
	var sources: Dictionary = {}
	for id: int in expanded:
		parents[id] = expansion.parent_of(id)
		sources[id] = expansion.blend_sources(id)
	var before: Dictionary = guides.duplicate(true)
	var started: int = Time.get_ticks_usec()
	var result: Dictionary = Attached.correct(expanded,guides,parents,{7:record},{7:fit},sources)
	var elapsed_ms: float = (Time.get_ticks_usec()-started)/1000.0
	_check_canonical_result(result,expanded,guides,parents,ids,fit)
	expect(guides==before,"Canonical authored guides unchanged")
	print("Attached canonical roots=768 guides=",guides.size()," children=",expanded.size(),
		" corrected=",result.corrected," omitted=",result.omitted," length_delta=",result.max_relative_length_change,
		" handle_error_mm=",result.max_handle_error_m*1000.0," displacement_mm=",result.max_displacement_m*1000.0,
		" max_stretch=",result.max_segment_stretch," max_turn_deg=",result.max_turn_degrees,
		" pin_fraction_error=",result.max_pin_fraction_error," ms=",elapsed_ms)
	print("Omissions: ",result.omitted_reasons)
	model.free()

func _sparse_fixture(fitted: Dictionary, guides: Dictionary[int,PackedVector3Array], ids: Array[int], record: Dictionary, fit: Dictionary) -> void:
	var expansion := Expansion.new()
	if not expect(expansion.configure(fitted.positions,fitted.normals,ids),"Sparse canonical nearest expansion"):
		return
	var expanded: Dictionary = expansion.expand(fitted.positions,fitted.normals,guides)
	var parents: Dictionary = {}
	for id: int in expanded:
		parents[id] = expansion.parent_of(id)
	var started: int = Time.get_ticks_usec()
	var result: Dictionary = Attached.correct(expanded,guides,parents,{7:record},{7:fit})
	var elapsed_ms: float = (Time.get_ticks_usec()-started)/1000.0
	var reasons: Dictionary = {}
	for reason: String in result.omitted_reasons.values():
		reasons[reason] = reasons.get(reason,0)+1
	expect(result.corrected>0 and result.omitted>0 and result.corrected+result.omitted==expanded.size(),"Sparse all-attached coverage and explicit rejection")
	expect(result.curves.size()==result.corrected and result.pin_fractions.size()==ids.size()+result.corrected,"No detached fallback in sparse fixture")
	var bad: int = 0
	for id: int in result.curves:
		var child: PackedVector3Array = result.curves[id]
		var handle: Vector3 = _point_at_fraction(child,result.pin_fractions[id][0])
		if child[0]!=expanded[id][0] or child[1]!=expanded[id][1] or (handle-fit.center).slide(fit.axis).length()>0.004002 or absf((handle-fit.center).dot(fit.axis))>0.000002:
			bad += 1
	expect(bad==0,"Sparse surviving children preserve roots and fit ring")
	print("Sparse roots=768 guides=",guides.size()," expanded=",expanded.size()," corrected=",result.corrected,
		" omitted=",result.omitted," reasons=",reasons," max_length_change=",result.max_relative_length_change,
		" max_handle_error_mm=",result.max_handle_error_m*1000.0," max_pin_fraction_error=",result.max_pin_fraction_error,
		" ms=",elapsed_ms)

func _check_canonical_result(result: Dictionary, expanded: Dictionary, guides: Dictionary, parents: Dictionary, ids: Array[int], fit: Dictionary) -> void:
	var attached_count: int = 0
	var bad: int = 0
	var unaffected: int = 0
	for id: int in expanded:
		var parent: int = parents[id]
		if not ids.has(parent):
			unaffected += 1
			if not result.curves.has(id) or result.curves[id]!=expanded[id]:
				bad += 1
			continue
		attached_count += 1
		if not result.curves.has(id):
			if not result.omitted_reasons.has(id):
				bad += 1
			continue
		var child: PackedVector3Array = result.curves[id]
		var handle: Vector3 = _point_at_fraction(child,result.pin_fractions[id][0])
		var parent_handle: Vector3 = _point_at_fraction(guides[parent],result.pin_fractions[parent][0])
		if child[0]!=expanded[id][0] or child[1]!=expanded[id][1] or handle.distance_to(parent_handle)>0.0015:
			bad += 1
		if (handle-fit.center).slide(fit.axis).length()>0.004002 or absf((handle-fit.center).dot(fit.axis))>0.000002:
			bad += 1
	expect(result.corrected>0 and result.corrected+result.omitted==attached_count and unaffected>0,"Canonical attached and free children accounted")
	expect(bad==0 and result.pin_fractions.size()==ids.size()+result.corrected,"Canonical root and pin invariants")
	expect(result.max_relative_length_change<=Attached.MAX_RELATIVE_LENGTH_CHANGE and result.max_segment_stretch<=Attached.MAX_SEGMENT_STRETCH,"Canonical deformation bounded")

func _run() -> void:
	_test_synthetic()
	_canonical()
	print("Human groom attached expansion: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
