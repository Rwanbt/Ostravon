extends SceneTree

const Generator = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(dna),"Actual neutral anatomy"):
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var canonical := Roots.new()
	if not expect(canonical.load_canonical(body.mesh),"Canonical roots"):
		quit(1)
		return
	var ids: Array[int] = []
	for id: int in range(0,Set.ROOT_COUNT,16):
		ids.append(id)
	var fitted: Dictionary = canonical.evaluate(body)
	var legacy: Dictionary = Generator.generate(fitted,ids,0.12,0)
	expect(not legacy.is_empty() and legacy==Generator.generate(fitted,ids,0.12,0,{"part_position":-0.8,"part_strength":0.0}),"Zero strength exact legacy")
	expect(Generator.generate(fitted,ids,0.12,5)==Generator.generate(fitted,ids,0.12,5,{"part_position":0.5,"part_strength":1.0}),"Unsupported profile retains legacy")
	for opts: Dictionary in [{"part_position":1.1},{"part_position":NAN},{"part_strength":-0.1},{"part_strength":1.1},{"part_strength":true},{"part_position":"left"}]:
		expect(Generator.generate(fitted,ids,0.12,0,opts).is_empty(),"Reject invalid part setting")
	_verify_field(fitted)
	for profile: int in range(5):
		_verify_curves(fitted,ids,0.12,profile,0.0,null)
	dna.set_morph("head_width",0.6)
	dna.set_morph("head_height",-0.45)
	expect(appearance.apply_anatomy(dna),"Apply head morphs")
	fitted = canonical.evaluate(body)
	_verify_field(fitted)
	var surface := Surface.new()
	expect(surface.fit(body) and surface.prepare_contacts(),"Fitted rest surface")
	_verify_curves(fitted,ids,0.28,0,-0.25,surface)
	_verify_curves(fitted,ids,0.28,4,0.25,surface)
	model.free()
	print("PART_FIELD_CPU checks=",checks," failures=",failures)
	print("Human groom part field: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _verify_field(fitted: Dictionary) -> void:
	var settings: Dictionary = Generator.DEFAULT_OPTIONS.duplicate()
	settings.part_strength = 1.0
	settings.part_position = 0.2
	var field := Generator.ScalpField.new(fitted.positions,fitted.normals,settings)
	var center: Vector3 = field.bounds.get_center()
	var half: Vector3 = field.bounds.size*0.5
	var last := Vector3.ZERO
	for i: int in range(101):
		var x: float = -1.0+2.0*i/100.0
		var point: Vector3 = center+Vector3(x*half.x,half.y,0.0)
		var direction: Vector3 = field.flow(point,Vector3.UP)
		expect(direction.is_finite() and absf(direction.length()-1.0)<0.00001,"Finite unit flow")
		if i>0:
			expect(direction.dot(last)>0.98,"Continuous field across soft part")
		if absf(x-0.2)>0.35:
			expect(direction.x*signf(x-0.2)>0.8,"Upper scalp sweeps away from shifted part")
		last = direction
	var part: Vector3 = center+Vector3(0.2*half.x,half.y,0.0)
	expect(field.flow(part,Vector3.UP).dot(Vector3.FORWARD)>0.999,"Part center flows backward")
	expect(field.flow(center+Vector3(half.x,0,0),Vector3.RIGHT).dot(Vector3.DOWN)>0.98,"Side falls toward gravity")
	expect(field.flow(center-Vector3(0,0,half.z),Vector3.BACK).dot(Vector3.DOWN)>0.98,"Nape falls toward gravity")

func _verify_curves(fitted: Dictionary,ids: Array[int],length: float,profile: int,part: float,surface: Surface) -> void:
	var options: Dictionary = {"part_position":part,"part_strength":1.0}
	var curves: Dictionary = Generator.generate(fitted,ids,length,profile,options)
	if not expect(curves.size()==ids.size(),"Complete part guide batch profile "+str(profile)):
		return
	var legacy: Dictionary = Generator.generate(fitted,ids,length,profile)
	expect(curves!=legacy,"Part changes generated style")
	var corrected: Dictionary = curves
	if surface!=null:
		corrected = Clearance.correct(fitted,curves,surface)
		if not expect(corrected.size()==curves.size(),"Long morphed guide clearance"):
			return
	var crossings: int = 0
	var inward: int = 0
	var reliable: int = 0
	var basal_gap: float = 0.0
	var basal_samples: int = 0
	var max_turn: float = 0.0
	var upper_count: int = 0
	var upper_away: int = 0
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	for root_position: Vector3 in fitted.positions:
		bounds = bounds.expand(root_position)
	for id: int in ids:
		var points: PackedVector3Array = corrected[id]
		expect(Set.valid_curve(id,points) and points[0]==legacy[id][0] and points[1]==legacy[id][1],"Exact pinned root/first edge")
		var arc: float = 0.0
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		var normalized: Vector3 = (frame.origin-bounds.get_center())/(bounds.size*0.5)
		if profile==0 and frame.basis.y.y>0.78 and normalized.z> -0.35 and absf(normalized.x-part)>0.35:
			var proximal: Vector3 = (frame.basis*(points[3]-points[1])).slide(frame.basis.y).normalized()
			upper_count += 1
			upper_away += int(proximal.x*signf(normalized.x-part)>0.1)
		for i: int in range(1,points.size()):
			var edge: float = points[i].distance_to(points[i-1])
			arc += edge
			expect(absf(edge-curves[id][i].distance_to(curves[id][i-1]))<0.000002,"Preserved segment length")
			if i>1:
				max_turn = maxf(max_turn,(points[i-1]-points[i-2]).angle_to(points[i]-points[i-1]))
			if surface!=null:
				var a: Vector3 = frame*points[i-1]
				var b: Vector3 = frame*points[i]
				if i>1:
					crossings += int(not surface.segment_contact(a,b).is_empty())
				for position: Vector3 in [b,a.lerp(b,0.5)]:
					var contact: Dictionary = surface.nearest_contact(position,0.020)
					if contact.get("sign_reliable",false):
						reliable += 1
						inward += int(contact.signed_distance< -0.002)
			if arc<0.04:
				var nearest: float = INF
				var gap: float = 0.0
				var position: Vector3 = frame*points[i]
				for j: int in fitted.positions.size():
					var delta: Vector3 = position-fitted.positions[j]
					if delta.length_squared()<nearest:
						nearest = delta.length_squared()
						gap = delta.dot(fitted.normals[j])
				basal_gap += maxf(gap,0.0)
				basal_samples += 1
		expect(absf(arc-length)<0.000002,"Preserve requested length")
	expect(basal_gap/maxi(1,basal_samples)<0.020,"Modest proximal scalp stand-off")
	if profile==0:
		expect(max_turn<PI*0.5,"No straight-guide reversals")
		expect(upper_count>=2 and upper_away>=upper_count*0.8,"Actual upper-scalp guides diverge from part")
	if surface!=null:
		expect(crossings==0 and inward==0 and reliable>0,"No observed free segment crossings or reliable inward >2mm")
	print("PART profile=",profile," length=",length," roots=",ids.size()," basal_gap_mm=",basal_gap/maxi(1,basal_samples)*1000.0," max_turn_deg=",rad_to_deg(max_turn)," crossings=",crossings," inward=",inward," reliable=",reliable," upper_away=",upper_away,"/",upper_count)

func expect(ok: bool,message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok
