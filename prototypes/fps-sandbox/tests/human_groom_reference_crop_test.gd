extends SceneTree

const Crop = preload("res://systems/character/groom/curves/reference_crop.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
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
	var ids: Array[int] = Distribution.select(fitted.positions,192)
	_verify(body,fitted,ids,1.0)
	var first: Dictionary = Crop.generate(fitted,ids,1.0)
	var subset: Array[int] = [ids[17],ids[2],ids[1]]
	var separate: Dictionary = Crop.generate(fitted,subset,1.0)
	expect(not separate.is_empty() and separate[ids[17]]==first[ids[17]] and separate[ids[2]]==first[ids[2]],"Deterministic subset and ordering")
	expect(Crop.generate(fitted,ids,1.0)==first,"Deterministic generation")
	for scale: float in [0.75,1.25]:
		var scaled: Dictionary = Crop.generate(fitted,subset,scale)
		expect(scaled.size()==subset.size(),"Scale endpoints accepted")
		for id: int in scaled:
			expect(absf(_length(scaled[id])/_length(first[id])-scale)<0.0001,"Scale exact arc length")
	for scale: float in [0.74,1.26,NAN,INF]:
		expect(Crop.generate(fitted,ids,scale).is_empty(),"Reject invalid scale")
	expect(Crop.generate({},ids).is_empty() and Crop.generate(fitted,[] as Array[int]).is_empty() and Crop.generate(fitted,[ids[0],ids[0]] as Array[int]).is_empty() and Crop.generate(fitted,[Set.ROOT_COUNT] as Array[int]).is_empty(),"Reject malformed geometry and IDs")
	dna.set_morph("head_width",0.6)
	dna.set_morph("head_height",-0.45)
	dna.set_morph("height",0.35)
	expect(appearance.apply_anatomy(dna),"Fitted morphology")
	_verify(body,canonical.evaluate(body),ids,1.0)
	model.free()
	print("REFERENCE_CROP_CPU checks=",checks," failures=",failures)
	print("Reference crop: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _length(points: PackedVector3Array) -> float:
	var length: float = 0.0
	for i: int in range(1,points.size()):
		length += points[i].distance_to(points[i-1])
	return length

func _verify(body: MeshInstance3D,fitted: Dictionary,ids: Array[int],scale: float) -> void:
	var original: Dictionary = fitted.duplicate(true)
	var curves: Dictionary = Crop.generate(fitted,ids,scale)
	if not expect(curves.size()==ids.size() and fitted==original,"Complete source, anatomy unchanged"):
		return
	var surface := Surface.new()
	if not expect(surface.fit(body) and surface.prepare_contacts(),"Fitted rest surface"):
		return
	var corrected: Dictionary = Clearance.correct(fitted,curves,surface)
	if not expect(corrected.size()==ids.size(),"Actual anatomical correction"):
		return
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	for point: Vector3 in fitted.positions:
		bounds = bounds.expand(point)
	var top_count: int = 0
	var forward_count: int = 0
	var raised_count: int = 0
	var left_count: int = 0
	var right_count: int = 0
	var curved_count: int = 0
	var side_count: int = 0
	var down_count: int = 0
	var top_min: float = INF
	var top_max: float = 0.0
	var side_min: float = INF
	var side_max: float = 0.0
	var crossings: int = 0
	var inward: int = 0
	var reliable: int = 0
	for id: int in ids:
		var points: PackedVector3Array = corrected[id]
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		var q: Vector3 = (frame.origin-bounds.get_center())/(bounds.size*0.5)
		var weight: float = Crop.top_weight(q,frame.basis.y)
		var length: float = _length(points)
		expect(Set.valid_curve(id,points) and points[0]==Vector3.ZERO and points[1]==curves[id][1] and points[1].x==0.0 and points[1].z==0.0,"Valid anchored curve")
		expect(absf(length-_length(curves[id]))<0.000002,"Preserve total length")
		if weight>0.95:
			top_count += 1
			top_min = minf(top_min,length)
			top_max = maxf(top_max,length)
			expect(length>=0.045*scale and length<=0.065*scale,"Top length range")
			var displacement: Vector3 = frame.basis*(points[-1]-points[1])
			forward_count += int(displacement.z>0.015*scale)
			raised_count += int((frame.basis*(points[-1]-points[-2])).dot(frame.basis.y)>0.0)
			left_count += int(displacement.x< -0.003*scale)
			right_count += int(displacement.x>0.003*scale)
			var middle: int = points.size()/2
			curved_count += int((points[middle]-points[1]).angle_to(points[-1]-points[middle])>deg_to_rad(12.0))
		elif weight<0.01:
			side_count += 1
			side_min = minf(side_min,length)
			side_max = maxf(side_max,length)
			expect(length>=0.0055*scale and length<=0.027*scale,"Fuller tapered short zone")
			down_count += int((frame.basis*(points[-1]-points[1])).y<0.0)
		for i: int in range(1,points.size()):
			var a: Vector3 = frame*points[i-1]
			var b: Vector3 = frame*points[i]
			expect(absf(points[i].distance_to(points[i-1])-curves[id][i].distance_to(curves[id][i-1]))<0.000002,"Exact segment length")
			if i>1:
				crossings += int(not surface.segment_contact(a,b).is_empty())
			for position: Vector3 in [b,a.lerp(b,0.5)]:
				var contact: Dictionary = surface.nearest_contact(position,0.020)
				if contact.get("sign_reliable",false):
					reliable += 1
					inward += int(contact.signed_distance< -0.002)
	expect(top_count>10 and side_count>30 and top_max-top_min>0.004 and side_max-side_min>0.004,"Distinct variable lengths on actual scalp")
	expect(forward_count>=top_count*0.8 and raised_count>=top_count*0.05 and raised_count<=top_count*0.5,"Forward top with minority raised tips")
	expect(left_count>=top_count*0.1 and right_count>=top_count*0.1 and curved_count>=top_count*0.5,"Fan direction and curved locks")
	expect(down_count>=side_count*0.8,"Short side/nape gravity direction")
	expect(crossings==0 and inward==0 and reliable>0,"No observed free segment crossings or inward >2mm")
	print("CROP top=",top_count," forward=",forward_count," raised=",raised_count," left=",left_count," right=",right_count," curved=",curved_count," top_mm=",top_min*1000.0,"..",top_max*1000.0," side=",side_count," down=",down_count," side_mm=",side_min*1000.0,"..",side_max*1000.0," crossings=",crossings," inward=",inward," reliable=",reliable)

func expect(ok: bool,message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok
