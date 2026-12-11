extends SceneTree

const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const Anatomical = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const PickSurface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const LENGTH: float = 0.12
var checks: int = 0
var failures: int = 0
var max_length_error: float = 0.0
var max_edge_error: float = 0.0

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition

func _verify(ids: Array[int], baseline: Dictionary, candidate: Dictionary, label: String) -> bool:
	if not expect(candidate.size()==ids.size(),label+" complete output"):
		return false
	for id: int in ids:
		if not expect(candidate.has(id) and Set.valid_curve(id,candidate[id]),label+" valid guide"):
			return false
		var before: PackedVector3Array = baseline[id]
		var points: PackedVector3Array = candidate[id]
		if not expect(points.size()==before.size(),label+" topology unchanged"):
			return false
		expect(points[0]==before[0] and points[1]==before[1],label+" exact pins")
		var length: float = 0.0
		for i: int in range(1,points.size()):
			var edge: float = points[i].distance_to(points[i-1])
			length += edge
			var error: float = absf(edge-before[i].distance_to(before[i-1]))
			max_edge_error = maxf(max_edge_error,error)
			expect(error<=0.000002,label+" edge length")
		max_length_error = maxf(max_length_error,absf(length-LENGTH))
		expect(absf(length-LENGTH)<=0.000002,label+" exact arc length")
	return true

func _direction(fitted: Dictionary, id: int, points: PackedVector3Array) -> Vector3:
	var frame: Basis = fitted.frames[id]
	return (frame*(points[mini(4,points.size()-1)]-points[1])).slide(frame.y).normalized()

func _measure_flow(fitted: Dictionary, ids: Array[int], curves: Dictionary) -> Dictionary:
	var count: int = 0
	var lateral: float = 0.0
	var horizontal_span: float = 0.0
	var safe_direction: int = 0
	var rear_count: int = 0
	var front_dirs: Dictionary[int,Vector3] = {}
	var directions: Dictionary[int,Vector3] = {}
	for id: int in ids:
		var p: Vector3 = fitted.positions[id]
		var n: Vector3 = fitted.normals[id]
		var dir: Vector3 = _direction(fitted,id,curves[id])
		directions[id] = dir
		if p.z<0.015:
			rear_count += 1
		if p.z<=0.09 or n.y<=0.25:
			continue
		count += 1
		front_dirs[id] = dir
		lateral += absf(dir.x)
		var points: PackedVector3Array = curves[id]
		horizontal_span += absf((fitted.frames[id]*(points[mini(5,points.size()-1)]-points[1])).x)
		if dir.y>=-0.15 and dir.z<0.15:
			safe_direction += 1
	var pair_count: int = 0
	var dot_sum: float = 0.0
	for a: int in ids.size():
		for b: int in range(a+1,ids.size()):
			var first: int = ids[a]
			var second: int = ids[b]
			if not front_dirs.has(first) and not front_dirs.has(second):
				continue
			if fitted.positions[first].distance_to(fitted.positions[second])>0.025 or fitted.normals[first].dot(fitted.normals[second])<0.8:
				continue
			var transported: Vector3 = Quaternion(fitted.normals[first],fitted.normals[second])*directions[first]
			dot_sum += transported.dot(directions[second])
			pair_count += 1
	return {"front_roots":count,"lateral_abs_x":lateral/maxi(1,count),"span_mm":horizontal_span/maxi(1,count)*1000.0,"away":safe_direction,"pairs":pair_count,"neighbor_dot":dot_sum/maxi(1,pair_count),"rear_roots":rear_count}

func _contacts(fitted: Dictionary, curves: Dictionary, surface: PickSurface) -> Dictionary:
	var result: Dictionary = {"samples":0,"reliable":0,"unknown_near":0,"no_nearest":0,"inward_over_2mm":0,"min_signed_m":0.0,"segments":0,"entering":0,"exiting":0,"unknown_crossings":0}
	for id: int in curves:
		var points: PackedVector3Array = Transform3D(fitted.frames[id],fitted.positions[id])*curves[id]
		for i: int in range(1,points.size()):
			for point: Vector3 in [points[i],points[i-1].lerp(points[i],0.5)]:
				result.samples += 1
				var contact: Dictionary = surface.nearest_contact(point,0.020)
				if contact.get("sign_reliable",false):
					result.reliable += 1
					result.min_signed_m = minf(result.min_signed_m,contact.signed_distance)
					result.inward_over_2mm += int(contact.signed_distance< -0.002)
				elif contact.is_empty():
					result.no_nearest += 1
				else:
					result.unknown_near += 1
			if i>1:
				result.segments += 1
				var hit: Dictionary = surface.segment_contact(points[i-1],points[i])
				if not hit.is_empty():
					if not hit.sign_reliable:
						result.unknown_crossings += 1
					elif hit.entering:
						result.entering += 1
					else:
						result.exiting += 1
	return result

func _fixture(fitted: Dictionary, ids: Array[int], surface: PickSurface, profile: int) -> void:
	var label: String = "Profile %d"%profile
	var baseline: Dictionary = Anatomical.generate(fitted,ids,LENGTH,profile)
	if not expect(baseline.size()==ids.size(),label+" baseline"):
		return
	expect(baseline==Anatomical.generate(fitted,ids,LENGTH,profile,{"hairline_flow":0.0}),label+" disabled mode exact")
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(baseline))
	print("BASELINE HASH ",profile," ",ctx.finish().hex_encode())
	var candidate: Dictionary = Anatomical.generate(fitted,ids,LENGTH,profile,{"hairline_flow":1.0})
	if not _verify(ids,baseline,candidate,label+" raw"):
		return
	var corrected: Dictionary = Clearance.correct(fitted,candidate,surface)
	if not _verify(ids,candidate,corrected,label+" corrected"):
		for id: int in ids:
			if Clearance.correct(fitted,{id:candidate[id]},surface).is_empty():
				print("REFUSED ROOT ",id)
		return
	var after: Dictionary = _contacts(fitted,corrected,surface)
	print("HAIRLINE CONTACT ",label," ",JSON.stringify(after))
	expect(after.inward_over_2mm==0 and after.entering==0 and after.exiting==0 and after.unknown_crossings==0,label+" real rest contact gate")
	expect(after.reliable>0,label+" reliable sample evidence")
	var subset: Array[int] = [ids[17],ids[0],ids[9]]
	var separate: Dictionary = Anatomical.generate(fitted,subset,LENGTH,profile,{"hairline_flow":1.0})
	for id: int in subset:
		expect(separate.get(id)==candidate[id],label+" exact nested subset")
	if profile!=0:
		return
	var baseline_corrected: Dictionary = Clearance.correct(fitted,baseline,surface)
	if not expect(baseline_corrected.size()==ids.size(),"Baseline corrected"):
		return
	var before: Dictionary = _measure_flow(fitted,ids,baseline_corrected)
	var half: Dictionary = _measure_flow(fitted,ids,Anatomical.generate(fitted,ids,LENGTH,profile,{"hairline_flow":0.5}))
	var full: Dictionary = _measure_flow(fitted,ids,corrected)
	print("HAIRLINE FLOW BEFORE ",JSON.stringify(before)," HALF_RAW ",JSON.stringify(half)," AFTER ",JSON.stringify(full))
	expect(full.front_roots>=10 and full.lateral_abs_x>before.lateral_abs_x+0.12,"Front lateral alignment increases")
	expect(full.span_mm>before.span_mm+2.0,"Front projected horizontal span increases")
	expect(full.away==full.front_roots,"All sampled frontal proximal directions remain away from face")
	expect(full.pairs>=10 and full.neighbor_dot>0.8,"Compatible frontal neighbor direction remains coherent")
	expect(half.lateral_abs_x>before.lateral_abs_x and half.lateral_abs_x<full.lateral_abs_x,"Intermediate strength gives intermediate lateral alignment")
	var rear_exact: int = 0
	var rear_count: int = 0
	for id: int in ids:
		if fitted.positions[id].z<0.015:
			rear_count += 1
			rear_exact += int(candidate[id]==baseline[id])
	print("HAIRLINE REAR EXACT ",rear_exact,"/",rear_count)
	expect(rear_exact==rear_count,"Rear guides unchanged")

func _morph(ids: Array[int]) -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	if not expect(appearance.bind_model(model) and dna.set_morph("head_width",0.6) and dna.set_morph("head_height",-0.45) and appearance.apply_anatomy(dna),"Morphed body fixture"):
		model.free()
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var roots := Roots.new()
	if not expect(roots.load_canonical(body.mesh),"Morph canonical root table"):
		model.free()
		return
	var fitted: Dictionary = roots.evaluate(body)
	var source: Dictionary = Anatomical.generate(fitted,ids,LENGTH,0)
	var candidate: Dictionary = Anatomical.generate(fitted,ids,LENGTH,0,{"hairline_flow":1.0})
	if expect(source.size()==ids.size(),"Morph baseline") and _verify(ids,source,candidate,"Morph"):
		var before: Dictionary = _measure_flow(fitted,ids,source)
		var after: Dictionary = _measure_flow(fitted,ids,candidate)
		print("HAIRLINE MORPH ",JSON.stringify(before)," → ",JSON.stringify(after))
		expect(after.lateral_abs_x>before.lateral_abs_x+0.10,"Morphed frontal field improves")
		expect(after.away==after.front_roots,"Morphed frontal direction remains away from face")
	model.free()

func _run() -> void:
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not expect(lab.ready_for_review and lab.pick_surface.prepare_contacts(),"Canonical studio surface"):
		quit(1)
		return
	var fitted: Dictionary = lab.backend.fitted
	var ids: Array[int] = Distribution.select(lab.backend.canonical_neutral_positions(),192)
	_fixture(fitted,ids,lab.pick_surface,0)
	_fixture(fitted,ids,lab.pick_surface,4)
	expect(Anatomical.generate(fitted,ids,LENGTH,0,{"hairline_flow":-0.1}).is_empty(),"Reject negative flow")
	expect(Anatomical.generate(fitted,ids,LENGTH,0,{"hairline_flow":1.1}).is_empty(),"Reject excessive flow")
	expect(Anatomical.generate(fitted,ids,LENGTH,0,{"hairline_flow":NAN}).is_empty(),"Reject nonfinite flow")
	expect(Anatomical.generate(fitted,ids,0.189,9,{"hairline_flow":1.0}).is_empty(),"Preserve curl resolution refusal")
	_morph(ids)
	print("Max length error um=",max_length_error*1000000.0," max edge error um=",max_edge_error*1000000.0)
	lab.queue_free()
	await process_frame
	print("Human groom hairline flow: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
