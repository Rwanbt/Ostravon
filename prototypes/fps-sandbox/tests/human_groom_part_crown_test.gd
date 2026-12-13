extends SceneTree

const Generator = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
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
	var fitted: Dictionary = canonical.evaluate(body)
	_assess(fitted)
	_verify_field(fitted)
	var ids: Array[int] = []
	for id: int in range(0,fitted.positions.size(),16):
		ids.append(id)
	var opts: Dictionary = {"part_position":0.25,"part_strength":1.0}
	var old: Dictionary = Generator.generate(fitted,ids,0.12,0,opts)
	expect(not old.is_empty() and old==Generator.generate(fitted,ids,0.12,0,opts.merged({"part_crown_preserve":0.0})),"Default exact current part")
	var legacy: Dictionary = Generator.generate(fitted,ids,0.12,0)
	expect(not legacy.is_empty() and legacy==Generator.generate(fitted,ids,0.12,0,{"part_crown_preserve":1.0}),"No part strength exact legacy")
	for profile: int in range(5,10):
		var unsupported: Dictionary = Generator.generate(fitted,ids,0.12,profile)
		expect(not unsupported.is_empty() and unsupported==Generator.generate(fitted,ids,0.12,profile,opts.merged({"part_crown_preserve":1.0})),"Unsupported profile unchanged")
	for value: Variant in [-0.1,1.1,NAN,INF,true,"1"]:
		expect(Generator.generate(fitted,ids,0.12,0,{"part_crown_preserve":value}).is_empty(),"Reject invalid preserve value")
	dna.set_morph("head_width",0.6)
	dna.set_morph("head_height",-0.45)
	expect(appearance.apply_anatomy(dna),"Morphed scalp")
	fitted = canonical.evaluate(body)
	_assess(fitted)
	_verify_field(fitted)
	var surface := Surface.new()
	if expect(surface.fit(body) and surface.prepare_contacts(),"Fitted rest surface"):
		_verify_curves(fitted,ids,surface,0)
		_verify_curves(fitted,ids,surface,4)
	model.free()
	print("PART_CROWN_CPU checks=",checks," failures=",failures)
	print("Human groom part crown: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _assess(fitted: Dictionary) -> void:
	var field := Generator.ScalpField.new(fitted.positions,fitted.normals,Generator.DEFAULT_OPTIONS)
	var center: Vector3 = field.bounds.get_center()
	var half: Vector3 = field.bounds.size*0.5
	var highest: int = 0
	var bins: Dictionary = {}
	for id: int in fitted.positions.size():
		var p: Vector3 = fitted.positions[id]
		if p.y>fitted.positions[highest].y:
			highest = id
		var normalized: Vector3 = (p-center)/half
		var bin: int = clampi(floori((normalized.z+1.0)*5.0),0,9)
		if not bins.has(bin):
			bins[bin] = {"all":0,"upper":0,"temple":0}
		bins[bin].all += 1
		bins[bin].upper += int(fitted.normals[id].y>0.75)
		bins[bin].temple += int(absf(normalized.x)>0.65 and fitted.normals[id].y>0.12 and fitted.normals[id].y<0.75)
	print("SCALP bounds=",field.bounds," highest_normalized=",(fitted.positions[highest]-center)/half," bins=",JSON.stringify(bins))

func _verify_field(fitted: Dictionary) -> void:
	var original := Generator.ScalpField.new(fitted.positions,fitted.normals,Generator.DEFAULT_OPTIONS)
	var settings: Dictionary = Generator.DEFAULT_OPTIONS.merged({"part_position":0.25,"part_strength":1.0},true)
	var old := Generator.ScalpField.new(fitted.positions,fitted.normals,settings)
	var preserved := Generator.ScalpField.new(fitted.positions,fitted.normals,settings.merged({"part_crown_preserve":1.0},true))
	var center: Vector3 = original.bounds.get_center()
	var half: Vector3 = original.bounds.size*0.5
	var crown_count: int = 0
	var front_count: int = 0
	var temple_count: int = 0
	var crown_old: float = 0.0
	var crown_new: float = 0.0
	var front_old: float = 0.0
	var front_new: float = 0.0
	for id: int in fitted.positions.size():
		var point: Vector3 = fitted.positions[id]
		var normal: Vector3 = fitted.normals[id]
		var q: Vector3 = (point-center)/half
		var baseline: Vector3 = original.flow(point,normal)
		var before: Vector3 = old.flow(point,normal)
		var after: Vector3 = preserved.flow(point,normal)
		expect(after.is_finite() and absf(after.length()-1.0)<0.00001,"Finite unit flow at fitted root")
		if q.z<=0.12 and absf(q.x)<0.45 and normal.y>0.75:
			crown_count += 1
			crown_old += before.angle_to(baseline)
			crown_new += after.angle_to(baseline)
		if q.z>=0.62:
			front_count += 1
			front_old += before.angle_to(baseline)
			front_new += after.angle_to(baseline)
			expect(after.is_equal_approx(before),"Anterior field retained")
		if q.z>=0.42 and absf(q.x)>=0.65 and normal.y>0.12 and normal.y<0.75:
			temple_count += 1
			expect(after.is_equal_approx(before),"Anterior temple field retained")
		if q.z<= -0.22:
			expect(after.is_equal_approx(baseline),"Rear field restored")
	expect(crown_count>10 and crown_old>0.1 and crown_new<0.0001,"Crown deviation removed")
	expect(front_count>10 and front_old>0.1 and absf(front_old-front_new)<0.0001,"Frontal deviation retained")
	expect(temple_count>0,"Actual temple samples")
	# Longitudinal sweep across transition, with fixed up normal to isolate
	# the mask from the pre-existing tangent projection singularities.
	for x: float in [-0.9,-0.5,0.0,0.25,0.5,0.9]:
		var previous := Vector3.ZERO
		for i: int in range(201):
			var z: float = -1.0+2.0*i/200.0
			var direction: Vector3 = preserved.flow(center+Vector3(x*half.x,half.y,z*half.z),Vector3.UP)
			expect(direction.is_finite() and absf(direction.length()-1.0)<0.00001,"Finite longitudinal flow")
			if i>0:
				expect(direction.dot(previous)>0.98,"Continuous longitudinal transition")
			previous = direction
	print("CROWN_FIELD roots=",crown_count," mean_old_deg=",rad_to_deg(crown_old/maxi(1,crown_count))," mean_new_deg=",rad_to_deg(crown_new/maxi(1,crown_count))," front=",front_count," front_old_deg=",rad_to_deg(front_old/maxi(1,front_count))," front_new_deg=",rad_to_deg(front_new/maxi(1,front_count))," temples=",temple_count)

func _verify_curves(fitted: Dictionary,ids: Array[int],surface: Surface,profile: int) -> void:
	var opts: Dictionary = {"part_position":0.25,"part_strength":1.0}
	var old: Dictionary = Generator.generate(fitted,ids,0.28,profile,opts)
	var curves: Dictionary = Generator.generate(fitted,ids,0.28,profile,opts.merged({"part_crown_preserve":1.0}))
	if not expect(old.size()==ids.size() and curves.size()==ids.size() and curves!=old,"Long guide batch changed"):
		return
	var corrected: Dictionary = Clearance.correct(fitted,curves,surface)
	if not expect(corrected.size()==ids.size(),"Long guide clearance"):
		return
	var crossings: int = 0
	var inward: int = 0
	var reliable: int = 0
	for id: int in ids:
		var points: PackedVector3Array = corrected[id]
		expect(points[0]==old[id][0] and points[1]==old[id][1],"Exact first segment")
		var length: float = 0.0
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		for i: int in range(1,points.size()):
			var edge: float = points[i].distance_to(points[i-1])
			length += edge
			expect(absf(edge-curves[id][i].distance_to(curves[id][i-1]))<0.000002,"Preserve edge length")
			var a: Vector3 = frame*points[i-1]
			var b: Vector3 = frame*points[i]
			if i>1:
				crossings += int(not surface.segment_contact(a,b).is_empty())
			for point: Vector3 in [b,a.lerp(b,0.5)]:
				var contact: Dictionary = surface.nearest_contact(point,0.020)
				if contact.get("sign_reliable",false):
					reliable += 1
					inward += int(contact.signed_distance< -0.002)
		expect(absf(length-0.28)<0.000002,"Preserve 28cm arc length")
	expect(crossings==0 and inward==0 and reliable>0,"No observed free segment crossings or inward >2mm")
	print("CROWN_CLEARANCE profile=",profile," roots=",ids.size()," crossings=",crossings," inward=",inward," reliable=",reliable)

func expect(ok: bool,message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok
