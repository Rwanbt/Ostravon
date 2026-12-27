extends SceneTree

const Generator = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const LENGTH_TOLERANCE: float = 0.000002
var checks: int = 0
var failures: int = 0
var max_length_error: float = 0.0

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition

func _verify(curves: Dictionary, ids: Array[int], length: float, label: String) -> bool:
	if not expect(curves.size()==ids.size(),label+" complete atomic output"):
		return false
	for id: int in ids:
		if not expect(curves.has(id) and Set.valid_curve(id,curves[id]),label+" valid guide"):
			return false
		var points: PackedVector3Array = curves[id]
		expect(points[0]==Vector3.ZERO and points[1].x==0.0 and points[1].z==0.0 and points[1].y>0.0,label+" exact outward follicle edge")
		var actual: float = 0.0
		for index: int in range(1,points.size()):
			actual += points[index].distance_to(points[index-1])
		var error: float = absf(actual-length)
		max_length_error = maxf(max_length_error,error)
		expect(error<=LENGTH_TOLERANCE,label+" rest length within 2um")
	return true

func _nearest(point: Vector3, fitted: Dictionary) -> Vector2:
	var distance_squared: float = INF
	var gap: float = INF
	for id: int in fitted.positions.size():
		var delta: Vector3 = point-fitted.positions[id]
		var candidate: float = delta.length_squared()
		if candidate<distance_squared:
			distance_squared = candidate
			gap = delta.dot(fitted.normals[id])
	return Vector2(sqrt(distance_squared),gap)

func _proximal_direction(points: PackedVector3Array, frame: Basis) -> Vector3:
	return (frame*(points[mini(4,points.size()-1)]-points[1])).slide(frame.y).normalized()

func _measure(fitted: Dictionary, ids: Array[int], curves: Dictionary) -> void:
	var front_count: int = 0
	var front_away: int = 0
	var basal_samples: int = 0
	var near_scalp: int = 0
	var inward: int = 0
	var min_gap: float = INF
	var gap_sum: float = 0.0
	var directions: Dictionary[int,Vector3] = {}
	for id: int in ids:
		var points: PackedVector3Array = curves[id]
		var frame: Basis = fitted.frames[id]
		var origin: Vector3 = fitted.positions[id]
		var direction: Vector3 = _proximal_direction(points,frame)
		directions[id] = direction
		if origin.z>0.09 and fitted.normals[id].y>0.25:
			front_count += 1
			if direction.z<0.05 and direction.y>=-0.15:
				front_away += 1
		var arc: float = 0.0
		for index: int in range(1,points.size()):
			arc += points[index].distance_to(points[index-1])
			if arc>0.04:
				break
			var nearest: Vector2 = _nearest(origin+frame*points[index],fitted)
			basal_samples += 1
			if nearest.x<0.022 and nearest.y<0.015:
				near_scalp += 1
			if nearest.y< -0.002 and nearest.x<0.02:
				inward += 1
			min_gap = minf(min_gap,nearest.y)
			gap_sum += nearest.y
	var pair_count: int = 0
	var agreement: float = 0.0
	var aligned: int = 0
	for a: int in ids.size():
		for b: int in range(a+1,ids.size()):
			var first: int = ids[a]
			var second: int = ids[b]
			if fitted.positions[first].distance_to(fitted.positions[second])>0.025 or fitted.normals[first].dot(fitted.normals[second])<0.8:
				continue
			var transported: Vector3 = Quaternion(fitted.normals[first],fitted.normals[second])*directions[first]
			var dot: float = transported.dot(directions[second])
			pair_count += 1
			agreement += dot
			if dot>0.7:
				aligned += 1
	print("Basal proxy samples=",basal_samples," near=",near_scalp," inward=",inward," min_gap_mm=",min_gap*1000.0," mean_gap_mm=",gap_sum/basal_samples*1000.0)
	print("Front away=",front_away,"/",front_count," proximal neighbor pairs=",pair_count," aligned=",aligned," mean_dot=",agreement/maxi(1,pair_count))
	expect(front_count>=5 and front_away>=front_count*0.9,"Frontal proximal flow avoids face")
	expect(near_scalp>=basal_samples*0.8,"Proximal 40mm remain close to sampled scalp")
	expect(inward<=basal_samples*0.03,"Few inward nearest-root plane proxy samples")
	expect(pair_count>=30 and agreement/pair_count>0.75 and aligned>=pair_count*0.75,"Nearby compatible roots have coherent flow")

func _profiles(fitted: Dictionary, ids: Array[int]) -> void:
	var subset: Array[int] = []
	for index: int in range(0,ids.size(),8):
		subset.append(ids[index])
	var prior: Dictionary = {}
	for profile: int in NaturalTexture.NAMES.size():
		var curves: Dictionary = Generator.generate(fitted,subset,0.12,profile)
		if _verify(curves,subset,0.12,"Profile "+str(profile)):
			expect(curves!=prior,"Distinct natural profile "+str(profile))
			prior = curves
	expect(Generator.generate(fitted,subset,0.4,9).is_empty(),"Reject under-resolved 4C")
	_verify(Generator.generate(fitted,subset,0.188,9),subset,0.188,"4C near resolution boundary")
	expect(Generator.generate(fitted,subset,0.189,9).is_empty(),"Reject 4C if short root edge would exceed sampling interval")
	_verify(Generator.generate(fitted,subset,0.001,0),subset,0.001,"Minimum length")
	_verify(Generator.generate(fitted,subset,1.0,0),subset,1.0,"Maximum straight length")
	var crown: int = 0
	for id: int in fitted.positions.size():
		if fitted.positions[id].y>fitted.positions[crown].y:
			crown = id
	var one: Array[int] = [crown]
	var a: Dictionary = Generator.generate(fitted,one,0.12,4,{"seed":7})
	var b: Dictionary = Generator.generate(fitted,one,0.12,4,{"seed":8})
	expect(not a.is_empty() and not b.is_empty() and a!=b,"Seed changes curl phase")
	expect(a==Generator.generate(fitted,one,0.12,4,{"seed":7}),"Seed deterministic")
	expect(Generator.generate(fitted,one,0.12,0,{"sweep":-0.8})!=Generator.generate(fitted,one,0.12,0,{"sweep":0.8}),"Sweep controls direction")
	expect(Generator.generate(fitted,one,0.12,0,{"crown_swirl":-0.8})!=Generator.generate(fitted,one,0.12,0,{"crown_swirl":0.8}),"Crown swirl controls direction")

func _invalid(fitted: Dictionary, ids: Array[int]) -> void:
	var invalid_ids: Array[int] = [ids[0],Roots.CANONICAL_COUNT]
	expect(Generator.generate(fitted,invalid_ids,0.12,0).is_empty(),"Reject invalid root atomically")
	var duplicate_ids: Array[int] = [ids[0],ids[0]]
	expect(Generator.generate(fitted,duplicate_ids,0.12,0).is_empty(),"Reject duplicate root")
	expect(Generator.generate(fitted,ids,NAN,0).is_empty() and Generator.generate(fitted,ids,0.12,10).is_empty(),"Reject invalid length/profile")
	expect(Generator.generate(fitted,ids,0.12,0,{"clearance_m":NAN}).is_empty(),"Reject nonfinite option")
	expect(Generator.generate(fitted,ids,0.12,0,{"front_lift_m":0.021}).is_empty(),"Reject excessive frontal lift")
	var malformed: Dictionary = fitted.duplicate(true)
	malformed.frames[0] = Basis.IDENTITY.scaled(Vector3(2,1,1))
	expect(Generator.generate(malformed,ids,0.12,0).is_empty(),"Reject malformed frame")

func _full_density(fitted: Dictionary, sparse: Dictionary) -> void:
	var ids: Array[int] = []
	for id: int in Roots.CANONICAL_COUNT:
		ids.append(id)
	var started: int = Time.get_ticks_usec()
	_short_cuts(fitted,ids)
	var curves: Dictionary = Generator.generate(fitted,ids,0.12,0)
	print("Generate 768 straight guides ms=",float(Time.get_ticks_usec()-started)/1000.0)
	if not _verify(curves,ids,0.12,"Full canonical density"):
		return
	for id: int in sparse:
		expect(curves[id]==sparse[id],"Full density preserves sparse guide exactly")
	# All frontal roots, not only the sparse review stride.
	var front_count: int = 0
	var front_away: int = 0
	for id: int in ids:
		if fitted.positions[id].z>0.09 and fitted.normals[id].y>0.25:
			front_count += 1
			var direction: Vector3 = _proximal_direction(curves[id],fitted.frames[id])
			if direction.z<0.05 and direction.y>=-0.15:
				front_away += 1
	print("Full density frontal away=",front_away,"/",front_count)
	expect(front_count>=30 and front_away>=front_count*0.9,"Dense frontal direction")
	_front_lift(fitted,curves)

func _front_lift(fitted: Dictionary, lifted: Dictionary) -> void:
	var ids: Array[int] = []
	for id: int in Roots.CANONICAL_COUNT:
		if fitted.positions[id].z>0.105 and fitted.normals[id].y>0.35:
			ids.append(id)
	var flat: Dictionary = Generator.generate(fitted,ids,0.12,0,{"front_lift_m":0.0})
	if not _verify(flat,ids,0.12,"Front lift disabled"):
		return
	var base_gap: float = 0.0
	var lift_gap: float = 0.0
	var height_delta: float = 0.0
	var samples: int = 0
	for id: int in ids:
		var before: PackedVector3Array = flat[id]
		var after: PackedVector3Array = lifted[id]
		var frame: Basis = fitted.frames[id]
		var origin: Vector3 = fitted.positions[id]
		var arc: float = 0.0
		for index: int in range(1,before.size()):
			arc += before[index].distance_to(before[index-1])
			if arc<0.015 or arc>0.040:
				continue
			var first: Vector3 = origin+frame*before[index]
			var second: Vector3 = origin+frame*after[index]
			base_gap += _nearest(first,fitted).y
			lift_gap += _nearest(second,fitted).y
			height_delta += second.y-first.y
			samples += 1
	if not expect(samples>100,"Frontal lift A/B sample count"):
		return
	print("Frontal lift A/B: roots=",ids.size()," samples=",samples," base_gap_mm=",base_gap/samples*1000.0," lift_gap_mm=",lift_gap/samples*1000.0," world_height_delta_mm=",height_delta/samples*1000.0)
	expect(lift_gap/samples>base_gap/samples+0.002,"Frontal lift increases local scalp stand-off")
	expect(height_delta/samples>0.001,"Frontal lift raises frontal silhouette")

func _morph(appearance: Appearance, canonical: Roots, body: MeshInstance3D, ids: Array[int]) -> void:
	var dna := DNA.new()
	if not expect(dna.set_morph("head_width",0.6) and dna.set_morph("head_height",-0.45) and appearance.apply_anatomy(dna),"Apply head morphology"):
		return
	var fitted: Dictionary = canonical.evaluate(body)
	var curves: Dictionary = Generator.generate(fitted,ids,0.12,0)
	if _verify(curves,ids,0.12,"Morphed scalp"):
		_measure(fitted,ids,curves)

func _short_cuts(fitted: Dictionary, ids: Array[int]) -> void:
	const Cuts = preload("res://systems/character/groom/curves/humanoit_short_cuts.gd")
	var subset: Array[int] = [ids[5],ids[0]]
	for cut in Cuts.NAMES.size():
		var length: float = Cuts.LENGTHS[cut]
		var curves := Cuts.generate(fitted,ids,cut,length)
		var sample := Cuts.generate(fitted,subset,cut,length)
		var document := Set.new()
		if not expect(curves.size()==ids.size() and document.replace_batch(curves),"Short cut has valid rooted curves"):
			continue
		for id in subset:
			expect(sample.get(id)==curves[id],"Short cut independent of generation order")
		var restored := Set.new()
		expect(restored.decode(document.encode()) and restored.to_dictionary()==document.to_dictionary(),"Short cut survives save and reload")
	expect(Cuts.generate(fitted,ids,0,NAN).is_empty(),"Reject invalid short cut length")

func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(DNA.new()),"Canonical model anatomy"):
		model.free()
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var canonical := Roots.new()
	if not expect(canonical.load_canonical(body.mesh),"Load canonical roots"):
		model.free()
		quit(1)
		return
	var fitted: Dictionary = canonical.evaluate(body)
	var ids: Array[int] = []
	for id: int in range(0,Roots.CANONICAL_COUNT,8):
		ids.append(id)
	var started: int = Time.get_ticks_usec()
	var curves: Dictionary = Generator.generate(fitted,ids,0.12,0)
	print("Generate 96 straight guides ms=",float(Time.get_ticks_usec()-started)/1000.0)
	if _verify(curves,ids,0.12,"Canonical straight"):
		_measure(fitted,ids,curves)
		var subset: Array[int] = [ids[4],ids[0],ids[17]]
		var separate: Dictionary = Generator.generate(fitted,subset,0.12,0)
		expect(separate.size()==subset.size(),"Generate subset")
		for id: int in subset:
			expect(separate.get(id)==curves[id],"Subset/order independent root")
		_profiles(fitted,ids)
		_invalid(fitted,ids)
		_full_density(fitted,curves)
		_morph(appearance,canonical,body,ids)
	model.free()
	print("Max length error um=",max_length_error*1000000.0)
	print("Human anatomical groom generator: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
