extends SceneTree
const Wavy = preload("res://systems/character/groom/curves/reference_wavy.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL = preload("res://assets/characters/human/human_foundation.glb")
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
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(dna),"Actual neutral anatomy"):
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var canonical := Roots.new()
	if not expect(canonical.load_canonical(body.mesh),"Canonical roots"):
		quit(1)
		return
	for female: bool in [false,true]:
		if female:
			dna.set_morph("gender",-0.7)
			dna.set_morph("head_width",-0.6)
			expect(appearance.apply_anatomy(dna),"Feminine review morphology")
		var fitted: Dictionary = canonical.evaluate(body)
		var bounds := AABB(fitted.positions[0],Vector3.ZERO)
		for position: Vector3 in fitted.positions:
			bounds = bounds.expand(position)
		var ids: Array[int] = Distribution.select(fitted.positions,Set.ROOT_COUNT)
		var subset: Array[int] = Distribution.select(fitted.positions,192)
		var curves: Dictionary = Wavy.generate(fitted,ids)
		if not expect(curves.size()==768,"Complete authored canonical set"):
			break
		var partial: Dictionary = Wavy.generate(fitted,subset)
		var deterministic: bool = partial.size()==subset.size()
		for id: int in subset:
			deterministic = deterministic and partial.get(id)==curves[id]
		expect(deterministic,"Stable lock geometry independent of subset")
		var surface := Surface.new()
		if not expect(surface.fit(body) and surface.prepare_contacts(),"Fitted rest surface"):
			break
		var corrected: Dictionary = Clearance.correct(fitted,curves,surface)
		if not expect(corrected.size()==768,"All guides accepted by static clearance"):
			break
		var crossings: int = 0
		var inward: int = 0
		var reliable: int = 0
		var max_segment_error: float = 0.0
		var front_tips: Array[Vector3] = []
		var back_tips: Array[Vector3] = []
		var min_tip: float = INF
		var max_tip: float = -INF
		for id: int in ids:
			var p: PackedVector3Array = corrected[id]
			var raw: PackedVector3Array = curves[id]
			expect(Set.valid_curve(id,p) and p[0]==Vector3.ZERO and p[1]==raw[1] and p.size()==raw.size(),"Anchored guide")
			var frame := Transform3D(fitted.frames[id],fitted.positions[id])
			var tip: Vector3 = frame*p[-1]
			min_tip = minf(min_tip,tip.y)
			max_tip = maxf(max_tip,tip.y)
			if Wavy._wave_bank(bounds,frame.origin)<2:
				front_tips.append(tip)
			else:
				back_tips.append(tip)
			for i: int in range(1,p.size()):
				max_segment_error = maxf(max_segment_error,absf(p[i].distance_to(p[i-1])-raw[i].distance_to(raw[i-1])))
				var a: Vector3 = frame*p[i-1]
				var b: Vector3 = frame*p[i]
				if i>1:
					crossings += int(not surface.segment_contact(a,b).is_empty())
				var contact: Dictionary = surface.nearest_contact(b,0.020)
				if contact.get("sign_reliable",false):
					reliable += 1
					inward += int(contact.signed_distance< -0.002)
		var front_z: float = 0.0
		var back_z: float = 0.0
		for tip: Vector3 in front_tips:
			front_z += tip.z/front_tips.size()
		for tip: Vector3 in back_tips:
			back_z += tip.z/back_tips.size()
		expect(crossings==0 and inward==0 and reliable>0,"No observed free crossing or inward >2mm")
		expect(max_segment_error<0.000002,"Segment lengths preserved")
		expect(front_z-back_z>0.15,"Front and rear banks remain separate")
		expect(max_tip-min_tip>0.025,"Layered rather than uniform hem")
		print("WAVY_LOCKS female=",female," front_z=",front_z," back_z=",back_z," hem_span_mm=",(max_tip-min_tip)*1000.0," reliable=",reliable," crossings=",crossings," inward=",inward," max_edge_error_um=",max_segment_error*1000000.0)
		expect(Wavy.generate(fitted,ids,1.26).is_empty(),"Reject invalid scale")
	model.free()
	print("Reference wavy locks: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
