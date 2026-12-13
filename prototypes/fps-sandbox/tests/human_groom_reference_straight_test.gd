extends SceneTree

const Bob = preload("res://systems/character/groom/curves/reference_bob.gd")
const LongStraight = preload("res://systems/character/groom/curves/reference_long_straight.gd")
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
	var ids: Array[int] = Distribution.select(fitted.positions,192)
	_verify(body,fitted,ids,"neutral")
	for generator: GDScript in [Bob,LongStraight]:
		var subset: Array[int] = [ids[17],ids[2]]
		var full: Dictionary = generator.generate(fitted,ids)
		var partial: Dictionary = generator.generate(fitted,subset)
		expect(partial.size()==2 and partial[ids[17]]==full[ids[17]] and partial[ids[2]]==full[ids[2]],"Deterministic subset")
		for scale: float in [0.75,1.25]:
			var scaled: Dictionary = generator.generate(fitted,ids,scale)
			expect(scaled.size()==ids.size(),"Scale limits generate valid curves")
		for invalid: float in [0.74,1.26,NAN,INF]:
			expect(generator.generate(fitted,subset,invalid).is_empty(),"Reject invalid scale")
		expect(generator.generate({},subset).is_empty() and generator.generate(fitted,[ids[0],ids[0]] as Array[int]).is_empty() and generator.generate(fitted,[-1] as Array[int]).is_empty(),"Reject invalid input")
	expect(dna.set_morph("head_width",0.6) and dna.set_morph("head_height",-0.45) and dna.set_morph("height",0.35) and appearance.apply_anatomy(dna),"Morphed scalp")
	_verify(body,canonical.evaluate(body),ids,"morph")
	dna = DNA.new()
	expect(dna.set_morph("gender",-0.7) and dna.set_morph("head_width",-0.6) and appearance.apply_anatomy(dna),"Feminine review anatomy")
	_verify(body,canonical.evaluate(body),ids,"female")
	model.free()
	print("Reference straight: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _verify(body: MeshInstance3D, fitted: Dictionary, ids: Array[int], label: String) -> void:
	var surface := Surface.new()
	if not expect(surface.fit(body) and surface.prepare_contacts(),"Fitted rest surface"):
		return
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	for root_position: Vector3 in fitted.positions:
		bounds = bounds.expand(root_position)
	print("SCALP ",label," bounds=",bounds)
	var original: Dictionary = fitted.duplicate(true)
	for generator: GDScript in [Bob,LongStraight]:
		var raw: Dictionary = generator.generate(fitted,ids)
		if not expect(raw.size()==ids.size() and fitted==original,"Complete source, unchanged anatomy"):
			continue
		var corrected: Dictionary = Clearance.correct(fitted,raw,surface)
		if not expect(corrected.size()==ids.size(),"Actual body clearance "+generator.resource_path+" "+label):
			for id: int in ids:
				var single: Dictionary = Clearance.correct(fitted,{id:raw[id]},surface)
				if single.is_empty():
					print("UNCORRECTABLE root=",id," position=",fitted.positions[id])
			continue
		_measure(generator==Bob,raw,corrected,fitted,ids,surface,bounds,label)

func _measure(is_bob: bool, raw: Dictionary, corrected: Dictionary, fitted: Dictionary, ids: Array[int], surface: Surface, bounds: AABB, label: String) -> void:
	var min_length: float = INF
	var max_length: float = 0.0
	var min_hem: float = INF
	var max_hem: float = -INF
	var max_error: float = 0.0
	var crossings: int = 0
	var inward: int = 0
	var left_front: int = 0
	var right_front: int = 0
	var left_z: float = 0.0
	var right_z: float = 0.0
	var front_drop: int = 0
	var inner_x := Vector2(INF,INF)
	var outer_x := Vector2.ZERO
	for id: int in ids:
		var points: PackedVector3Array = corrected[id]
		var source: PackedVector3Array = raw[id]
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		expect(Set.valid_curve(id,points) and points[0]==Vector3.ZERO and points[1]==source[1] and points[1].x==0.0 and points[1].z==0.0,"Canonical exact roots")
		var arc: float = 0.0
		for i: int in range(1,points.size()):
			var edge: float = points[i].distance_to(points[i-1])
			arc += edge
			max_error = maxf(max_error,absf(edge-source[i].distance_to(source[i-1])))
			if i>1:
				var a: Vector3 = frame*points[i-1]
				var b: Vector3 = frame*points[i]
				crossings += int(not surface.segment_contact(a,b).is_empty())
				for sample: Vector3 in [b,a.lerp(b,0.5)]:
					var contact: Dictionary = surface.nearest_contact(sample,0.020)
					inward += int(contact.get("sign_reliable",false) and contact.signed_distance< -0.002)
		min_length = minf(min_length,arc)
		max_length = maxf(max_length,arc)
		var tip: Vector3 = frame*points[-1]
		var q: Vector3 = (frame.origin-bounds.get_center())/(bounds.size*0.5)
		if not is_bob and tip.z>bounds.end.z+0.025 and tip.y<bounds.position.y-0.27:
			var side: int = 0 if tip.x<bounds.get_center().x else 1
			var x: float = absf(tip.x-bounds.get_center().x)
			inner_x[side] = minf(inner_x[side],x)
			outer_x[side] = maxf(outer_x[side],x)
		min_hem = minf(min_hem,tip.y)
		max_hem = maxf(max_hem,tip.y)
		if q.z>0.45:
			if q.x< -0.35:
				left_front += 1
				left_z += tip.z
			elif q.x>0.35:
				right_front += 1
				right_z += tip.z
			front_drop += int(tip.z>bounds.end.z+0.035 and tip.y<bounds.position.y-0.27)
	expect(max_error<0.000002 and crossings==0 and inward==0,"Preserved segment lengths and observed body clearance")
	expect(max_length-min_length>0.06 and max_length<=Set.MAX_LENGTH,"Distinct regional arc lengths")
	if is_bob:
		expect(min_hem>bounds.position.y-0.085 and max_hem<bounds.position.y+0.015 and max_hem-min_hem<0.10,"Common chin hem")
		expect(left_front>0 and right_front>0 and right_z/maxi(1,right_front)-left_z/maxi(1,left_front)>0.060,"Asymmetric tucked temple and forward heavy bank")
	else:
		expect(max_hem<bounds.position.y-0.24 and min_hem<bounds.position.y-0.37,"Long drop below shoulders")
		expect(front_drop>10,"Front drape in front of torso")
		var width: Vector2 = outer_x-inner_x
		expect(width.x>=0.055 and width.y>=0.055 and width.x<=0.105 and width.y<=0.105,"Broad front curtains on both sides")
		expect(maxf(inner_x.x,inner_x.y)<bounds.size.x*0.55,"Inner edges reach the chest without crossing the midline")
		print("FRONT BANK ",label," inner=",inner_x," outer=",outer_x," width=",width)
	print("STRAIGHT ",label," bob=",is_bob," length=",min_length,"..",max_length," hem=",min_hem,"..",max_hem," left_z=",left_z/maxi(1,left_front)," right_z=",right_z/maxi(1,right_front)," front_drop=",front_drop," crossings=",crossings," inward=",inward," error_um=",max_error*1e6)
