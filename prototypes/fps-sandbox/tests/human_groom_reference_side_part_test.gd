extends SceneTree

const Reference = preload("res://systems/character/groom/curves/reference_side_part.gd")
const Generator = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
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

func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	var canonical := Roots.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(dna) and canonical.load_canonical(appearance.body_mesh().mesh),"Actual neutral foundation"):
		model.free()
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var fitted: Dictionary = canonical.evaluate(body)
	var ids: Array[int] = Distribution.select(fitted.positions,384)
	var surface := Surface.new()
	if expect(surface.fit(body) and surface.prepare_contacts(),"Neutral contact surface"):
		for scale: float in [0.75,1.0,1.25]:
			_assess(fitted,ids,surface,scale,"neutral")
	var one: Array[int] = [ids[0]]
	for invalid: float in [0.74,1.26,NAN,INF]:
		expect(Reference.generate(fitted,one,invalid).is_empty(),"Reject invalid scale")
	expect(Reference.generate({},one).is_empty(),"Reject invalid fitted geometry")
	var duplicate: Array[int] = [ids[0],ids[0]]
	var invalid_ids: Array[int] = [-1]
	expect(Reference.generate(fitted,duplicate).is_empty() and Reference.generate(fitted,invalid_ids).is_empty(),"Reject duplicate/out-of-range IDs")
	expect(Reference.generate(fitted,one)==Reference.generate(fitted,one),"Deterministic subset")
	expect(dna.set_morph("head_width",0.6) and dna.set_morph("head_height",-0.45) and appearance.apply_anatomy(dna),"Morphed scalp")
	fitted = canonical.evaluate(body)
	if expect(surface.fit(body) and surface.prepare_contacts(),"Morphed contact surface"):
		_assess(fitted,ids,surface,1.0,"morph")
	model.free()
	print("Reference side part: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _assess(fitted: Dictionary, ids: Array[int], surface: Surface, scale: float, name: String) -> void:
	var started: int = Time.get_ticks_usec()
	var before: Dictionary = Reference.generate(fitted,ids,scale)
	if not expect(before.size()==ids.size(),"Generate "+name+" "+str(scale)):
		return
	var corrected: Dictionary = Clearance.correct(fitted,before,surface)
	if not expect(corrected.size()==ids.size(),"Clearance "+name+" "+str(scale)):
		return
	var field := Generator.ScalpField.new(fitted.positions,fitted.normals,Generator.DEFAULT_OPTIONS)
	var top_count: int = 0
	var side_count: int = 0
	var top_length: float = 0.0
	var side_length: float = 0.0
	var top_lift: float = 0.0
	var top_lift_min: float = INF
	var top_lift_max: float = 0.0
	var curved_count: int = 0
	var main_count: int = 0
	var main_lateral: float = 0.0
	var main_back: float = 0.0
	var small_count: int = 0
	var small_lateral: float = 0.0
	var max_knots: int = 0
	var max_error: float = 0.0
	var valid: bool = true
	var crossings: int = 0
	var inward: int = 0
	for id: int in ids:
		var region: Dictionary = Reference._region(field.bounds,fitted.positions[id],fitted.normals[id])
		var line: PackedVector3Array = corrected[id]
		var raw: PackedVector3Array = before[id]
		var arc: float = 0.0
		var lift: float = 0.0
		max_knots = maxi(max_knots,line.size())
		valid = valid and Set.valid_curve(id,line) and raw.size()==line.size() and line[0]==raw[0] and line[1]==raw[1]
		var transform := Transform3D(fitted.frames[id],fitted.positions[id])
		for i: int in range(1,line.size()):
			var edge: float = line[i].distance_to(line[i-1])
			arc += edge
			lift = maxf(lift,line[i].y)
			max_error = maxf(max_error,absf(edge-raw[i].distance_to(raw[i-1])))
			if id%16==0 and i>1:
				var a: Vector3 = transform*line[i-1]
				var b: Vector3 = transform*line[i]
				crossings += int(not surface.segment_contact(a,b).is_empty())
				var contact: Dictionary = surface.nearest_contact(b,0.020)
				inward += int(contact.get("sign_reliable",false) and contact.signed_distance< -0.002)
		valid = valid and absf(arc-region.length*scale)<=0.000002
		if region.top>=0.95:
			top_count += 1
			top_length += arc
			top_lift += lift
			top_lift_min = minf(top_lift_min,lift)
			top_lift_max = maxf(top_lift_max,lift)
			var middle: int = line.size()/2
			curved_count += int((line[middle]-line[1]).angle_to(line[-1]-line[middle])>deg_to_rad(12.0))
			valid = valid and arc>=0.062*scale and arc<=0.100001*scale
			var displacement: Vector3 = transform.basis*line[-1]
			if region.lane< -0.8:
				main_count += 1
				main_lateral += displacement.x
				main_back += displacement.z
			elif region.lane>0.8:
				small_count += 1
				small_lateral += displacement.x
		if region.top<=0.01:
			side_count += 1
			side_length += arc
			valid = valid and arc>=0.011999*scale and arc<=0.033*scale
	expect(valid and max_knots<=Set.MAX_POINTS and max_error<=0.000002,"Canonical local curve/length contract")
	expect(top_count>20 and side_count>20 and top_length/maxi(1,top_count)>side_length/maxi(1,side_count)*2.8,"Distinct tapered regional lengths")
	expect(top_lift/maxi(1,top_count)>0.009*scale,"Lifted sculpted top")
	expect(top_lift_max-top_lift_min>0.008*scale and curved_count>=top_count*0.5,"Varied lifted arches and curved locks")
	expect(main_count>10 and small_count>5 and main_lateral/maxi(1,main_count)< -0.012*scale and main_back<0.0 and small_lateral>0.0,"Opposed lateral part flow and swept-back main top")
	expect(crossings==0 and inward==0,"No observed free segment crossing or reliable inward >2mm on sampled guides")
	print("SIDE_PART ",name," scale=",scale," roots=",ids.size()," top=",top_count," sides=",side_count," mean_top_mm=",top_length/maxi(1,top_count)*1000.0," mean_side_mm=",side_length/maxi(1,side_count)*1000.0," lift_mm=",top_lift/maxi(1,top_count)*1000.0," main_count=",main_count," main_x_mm=",main_lateral/maxi(1,main_count)*1000.0," main_z_mm=",main_back/maxi(1,main_count)*1000.0," small_count=",small_count," small_x_mm=",small_lateral/maxi(1,small_count)*1000.0," knots=",max_knots," edge_error_um=",max_error*1e6," crossings=",crossings," inward=",inward," ms=",(Time.get_ticks_usec()-started)/1000.0)
