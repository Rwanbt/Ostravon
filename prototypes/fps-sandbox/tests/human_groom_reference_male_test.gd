extends SceneTree

const Curtains = preload("res://systems/character/groom/curves/reference_curtains.gd")
const Afro = preload("res://systems/character/groom/curves/reference_afro.gd")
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
	_verify(body,fitted,ids)
	for generator: GDScript in [Curtains,Afro]:
		var subset: Array[int] = [ids[0],ids[11],ids[17]]
		var full: Dictionary = generator.generate(fitted,ids)
		var small: Dictionary = generator.generate(fitted,subset)
		expect(not full.is_empty() and not small.is_empty() and small[ids[0]]==full[ids[0]] and small[ids[17]]==full[ids[17]],"Subset deterministic")
		expect(generator.generate(fitted,subset)==small,"Repeat deterministic")
		for scale: float in [0.75,1.25]:
			var scaled: Dictionary = generator.generate(fitted,subset,scale)
			expect(scaled.size()==subset.size(),"Valid endpoint scale")
			for id: int in scaled:
				expect(absf(_length(scaled[id])/_length(small[id])-scale)<0.0001,"Scale exact arc length")
		expect(generator.generate({},ids).is_empty() and generator.generate(fitted,[ids[0],ids[0]] as Array[int]).is_empty() and generator.generate(fitted,[Set.ROOT_COUNT] as Array[int]).is_empty(),"Reject invalid input")
		for scale: float in [0.74,1.26,NAN,INF]:
			expect(generator.generate(fitted,ids,scale).is_empty(),"Reject invalid scale")
	dna.set_morph("head_width",0.6)
	dna.set_morph("head_height",-0.45)
	dna.set_morph("height",0.35)
	expect(appearance.apply_anatomy(dna),"Fitted morphology")
	_verify(body,canonical.evaluate(body),ids)
	model.free()
	print("REFERENCE_MALE_CPU checks=",checks," failures=",failures)
	print("Reference male: %d passed, %d failed" % [checks-failures, failures])
	quit(0 if failures==0 else 1)

func _length(points: PackedVector3Array) -> float:
	var length: float = 0.0
	for i: int in range(1,points.size()):
		length += points[i].distance_to(points[i-1])
	return length

func _verify(body: MeshInstance3D,fitted: Dictionary,ids: Array[int]) -> void:
	var original: Dictionary = fitted.duplicate(true)
	var surface := Surface.new()
	if not expect(surface.fit(body) and surface.prepare_contacts(),"Fitted rest surface"):
		return
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	for point: Vector3 in fitted.positions:
		bounds = bounds.expand(point)
	var metrics: Array[Dictionary] = []
	for generator: GDScript in [Curtains,Afro]:
		var selected: Array[int] = ids
		if generator==Curtains:
			selected = []
			for id: int in fitted.positions.size():
				selected.append(id)
		var curves: Dictionary = generator.generate(fitted,selected)
		if not expect(curves.size()==selected.size() and fitted==original,"Complete source, anatomy unchanged"):
			return
		var corrected: Dictionary = Clearance.correct(fitted,curves,surface)
		if not expect(corrected.size()==selected.size(),"Actual anatomical correction"):
			return
		var top: int = 0
		var top_length: float = 0.0
		var perimeter: int = 0
		var perimeter_length: float = 0.0
		var top_y: float = 0.0
		var front_count: int = 0
		var front_out: int = 0
		var front_down: int = 0
		var arch_count: int = 0
		var curl_count: int = 0
		var low_medial: int = 0
		var medial_front: int = 0
		var turns: float = 0.0
		var turn_count: int = 0
		var crossings: int = 0
		var inward: int = 0
		var reliable: int = 0
		for id: int in selected:
			var points: PackedVector3Array = corrected[id]
			var frame := Transform3D(fitted.frames[id],fitted.positions[id])
			var q: Vector3 = (frame.origin-bounds.get_center())/(bounds.size*0.5)
			var length: float = _length(points)
			expect(Set.valid_curve(id,points) and points[0]==Vector3.ZERO and points[1]==curves[id][1] and points[1].x==0.0 and points[1].z==0.0,"Valid anchored curve")
			expect(absf(length-_length(curves[id]))<0.000002,"Preserve total length")
			var displacement: Vector3 = frame.basis*(points[-1]-points[0])
			if q.y>0.82:
				top += 1
				top_length += length
				top_y += displacement.y
				for i: int in range(3,points.size()):
					turns += (points[i]-points[i-1]).angle_to(points[i-1]-points[i-2])
					turn_count += 1
			if q.y< -0.5:
				perimeter += 1
				perimeter_length += length
			if q.z>0.45 and absf(q.x)>0.2 and q.y>0.0:
				front_count += 1
				front_out += int(displacement.x*signf(q.x)>0.01)
				front_down += int(displacement.y< -0.015)
			if generator==Curtains and q.z>0.55 and q.y>0.0 and absf(q.x)<0.70:
				medial_front += 1
				var sign_x: float = -1.0 if q.x<0.0 else 1.0
				var peak: float = 0.0
				var inward_waist: bool = false
				var outward_tip: bool = false
				var eye_lane: bool = false
				for k: int in range(2,points.size()):
					var p: Vector3 = frame*points[k]
					var delta: Vector3 = frame.basis*(points[k]-points[k-1])
					var u: float = float(k)/float(points.size()-1)
					peak = maxf(peak,p.y-frame.origin.y)
					if u>0.28 and u<0.82 and delta.x*sign_x< -0.0002:
						inward_waist = true
					if u>0.75 and delta.x*sign_x>0.0002:
						outward_tip = true
					if p.y<frame.origin.y-0.035 and absf(p.x-bounds.get_center().x)<bounds.size.x*0.30:
						eye_lane = true
				arch_count += int(peak>0.005)
				curl_count += int(inward_waist and outward_tip)
				low_medial += int(eye_lane)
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
		expect(top>5 and perimeter>10 and top_length/maxi(1,top)>perimeter_length/maxi(1,perimeter)*1.5,"Regional taper")
		expect(crossings==0 and inward==0 and reliable>0,"No observed free segment crossings or inward >2mm")
		if generator==Curtains:
			print("CURTAIN_ENVELOPE medial_front=",medial_front," arch=",arch_count," curl=",curl_count," low_medial=",low_medial)
			expect(medial_front>5 and arch_count>=medial_front*0.7 and curl_count>=medial_front*0.5 and low_medial==0,"Lifted frontal arch, inward waist and outward curl outside medial lower lane")
		var m: Dictionary = {"top_length_mm":top_length/maxi(1,top)*1000.0,"perimeter_length_mm":perimeter_length/maxi(1,perimeter)*1000.0,"top_tip_y_mm":top_y/maxi(1,top)*1000.0,"mean_turn_deg":rad_to_deg(turns/maxi(1,turn_count)),"front":front_count,"front_out":front_out,"front_down":front_down,"crossings":crossings,"inward":inward,"reliable":reliable}
		metrics.append(m)
		print("MALE ",generator.resource_path," ",JSON.stringify(m))
	if metrics.size()==2:
		var curtain: Dictionary = metrics[0]
		var afro: Dictionary = metrics[1]
		expect(curtain.front>5 and curtain.front_out>=curtain.front*0.6 and curtain.front_down>=curtain.front*0.6,"Curtain forelocks sweep outward then drop")
		expect(afro.top_tip_y_mm>25.0 and afro.top_tip_y_mm>curtain.top_tip_y_mm+35.0,"Afro upward compact volume distinct from curtain")
		expect(afro.mean_turn_deg>30.0 and afro.mean_turn_deg>curtain.mean_turn_deg*2.0,"Afro tightly coiled distinct from broad waves")

func expect(ok: bool,message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok
