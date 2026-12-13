extends SceneTree
const Wavy = preload("res://systems/character/groom/curves/reference_wavy.gd")
const Curly = preload("res://systems/character/groom/curves/reference_curly.gd")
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
	var fitted: Dictionary = canonical.evaluate(body)
	var ids: Array[int] = Distribution.select(fitted.positions,192)
	for morph: bool in [false,true]:
		if morph:
			dna.set_morph("head_width",0.6)
			dna.set_morph("head_height",-0.45)
			expect(appearance.apply_anatomy(dna),"Morphed anatomy")
			fitted = canonical.evaluate(body)
		var surface := Surface.new()
		if not expect(surface.fit(body) and surface.prepare_contacts(),"Fitted rest surface"):
			break
		var tips: Array[Vector3] = []
		for style: Script in [Wavy,Curly]:
			var curves: Dictionary = style.generate(fitted,ids)
			if not expect(curves.size()==ids.size(),"Complete guide generation"):
				continue
			expect(style.generate(fitted,ids)==curves,"Deterministic geometry")
			var corrected: Dictionary = Clearance.correct(fitted,curves,surface)
			if not expect(corrected.size()==ids.size(),"Complete corrected guide set"):
				continue
			var mean_tip: Vector3 = Vector3.ZERO
			var crossings: int = 0
			var inward: int = 0
			var reliable: int = 0
			for id: int in ids:
				var p: PackedVector3Array = corrected[id]
				expect(Set.valid_curve(id,p) and p[0]==Vector3.ZERO and p[1]==curves[id][1],"Local anchored guide")
				var frame := Transform3D(fitted.frames[id],fitted.positions[id])
				mean_tip += frame*p[-1]
				for i: int in range(1,p.size()):
					var a: Vector3 = frame*p[i-1]
					var b: Vector3 = frame*p[i]
					if i>1:
						crossings += int(not surface.segment_contact(a,b).is_empty())
					var contact: Dictionary = surface.nearest_contact(b,0.020)
					if contact.get("sign_reliable",false):
						reliable += 1
						inward += int(contact.signed_distance< -0.002)
			tips.append(mean_tip/ids.size())
			expect(crossings==0 and inward==0 and reliable>0,"No observed free crossing or reliable inward >2mm")
			print("REFERENCE_WAVY ",style.resource_path," morph=",morph," mean_tip=",tips[-1]," reliable=",reliable," crossings=",crossings," inward=",inward)
		if tips.size()==2:
			expect(tips[1].y-tips[0].y>0.045,"Curly bob distinctly shorter than shoulder-length waves")
		else:
			expect(false,"Both styles qualified")
	expect(Wavy.generate({},ids).is_empty() and Curly.generate(fitted,ids,1.26).is_empty(),"Reject invalid input")
	model.free()
	print("Reference wavy and curly: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
