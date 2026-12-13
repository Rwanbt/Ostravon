extends SceneTree

const Curly = preload("res://systems/character/groom/curves/reference_curly.gd")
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
	var ids: Array[int] = []
	for id: int in Set.ROOT_COUNT:
		ids.append(id)
	_verify(body,fitted,ids)
	var subset: Array[int] = [0,17,57]
	var first: Dictionary = Curly.generate(fitted,subset)
	expect(not first.is_empty() and first==Curly.generate(fitted,subset),"Deterministic")
	for scale: float in [0.75,1.25]:
		expect(Curly.generate(fitted,subset,scale).size()==subset.size(),"Scale endpoints")
	for scale: float in [0.74,1.26,NAN,INF]:
		expect(Curly.generate(fitted,subset,scale).is_empty(),"Reject invalid scale")
	expect(Curly.generate({},subset).is_empty() and Curly.generate(fitted,[0,0] as Array[int]).is_empty() and Curly.generate(fitted,[Set.ROOT_COUNT] as Array[int]).is_empty(),"Reject invalid geometry and ids")
	dna.set_morph("head_width",0.6)
	dna.set_morph("head_height",-0.45)
	dna.set_morph("height",0.35)
	expect(appearance.apply_anatomy(dna),"Fitted morphology")
	_verify(body,canonical.evaluate(body),ids)
	dna.set_morph("height",0.0)
	dna.set_morph("head_height",0.0)
	dna.set_morph("head_width",-0.6)
	dna.set_morph("gender",-0.7)
	expect(appearance.apply_anatomy(dna),"Feminine review morphology")
	_verify(body,canonical.evaluate(body),ids)
	model.free()
	print("CURLY_LOCK_CPU checks=",checks," failures=",failures)
	print("Reference curly locks: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _verify(body: MeshInstance3D,fitted: Dictionary,ids: Array[int]) -> void:
	var original: Dictionary = fitted.duplicate(true)
	var curves: Dictionary = Curly.generate(fitted,ids)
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
	var anchors: Array[int] = Distribution.select(fitted.positions,Curly.LOCK_COUNT)
	var groups: Dictionary = {}
	var min_radius: float = INF
	var max_radius: float = 0.0
	var min_turns: float = INF
	var max_turns: float = 0.0
	var average_coherence: float = 0.0
	var coherence_count: int = 0
	var mean_helix_error: float = 0.0
	var helix_count: int = 0
	var helix_turn_sum: float = 0.0
	var corrected_turn_sum: float = 0.0
	var turn_spacing_sum: float = 0.0
	var turn_spacing_count: int = 0
	var crossing: int = 0
	var inward: int = 0
	var reliable: int = 0
	var fringe_length: float = 0.0
	var fringe_count: int = 0
	var fringe_lowest: float = INF
	var side_length: float = 0.0
	var side_count: int = 0
	var crown_tip_height: float = 0.0
	var crown_count: int = 0
	var lower_tip_height: float = 0.0
	var lower_count: int = 0
	for id: int in ids:
		var parent: int = Curly.lock_parent(fitted,bounds,anchors,id)
		groups[parent] = groups.get(parent,0)+1
		var points: PackedVector3Array = corrected[id]
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		var q: Vector3 = (frame.origin-bounds.get_center())/(bounds.size*0.5)
		expect(Set.valid_curve(id,points) and points.size()==64 and points[0]==Vector3.ZERO and points[1]==curves[id][1] and points[1]==Vector3.UP*Curly.ROOT_EDGE,"Exact anchored 64-knot curve")
		var arc: float = 0.0
		for i: int in range(1,points.size()):
			var edge: float = points[i].distance_to(points[i-1])
			arc += edge
			expect(absf(edge-curves[id][i].distance_to(curves[id][i-1]))<0.000002,"Preserve edge length")
			var a: Vector3 = frame*points[i-1]
			var b: Vector3 = frame*points[i]
			if i>1:
				crossing += int(not surface.segment_contact(a,b).is_empty())
			for position: Vector3 in [b,a.lerp(b,0.5)]:
				var contact: Dictionary = surface.nearest_contact(position,0.020)
				if contact.get("sign_reliable",false):
					reliable += 1
					inward += int(contact.signed_distance< -0.002)
		if q.z>0.85 and absf(q.x)<0.25:
			fringe_count += 1
			fringe_length += arc
			for point: Vector3 in points:
				fringe_lowest = minf(fringe_lowest,(frame*point).y)
		elif absf(q.x)>0.75 and q.y>0.0:
			side_count += 1
			side_length += arc
		if q.y>0.85 and q.z<0.45:
			crown_count += 1
			crown_tip_height += (frame*points[-1]).y
		elif q.y<0.1 and absf(q.x)>0.6:
			lower_count += 1
			lower_tip_height += (frame*points[-1]).y
		if parent!=id and corrected.has(parent):
			var parent_frame := Transform3D(fitted.frames[parent],fitted.positions[parent])
			for i: int in range(28,57,7):
				average_coherence += (frame*points[i]).distance_to(parent_frame*corrected[parent][i])
				coherence_count += 1
		if parent==id:
			var master: Dictionary = Curly._master(bounds,frame.origin,frame.basis,id,1.0)
			min_radius = minf(min_radius,master.radius)
			max_radius = maxf(max_radius,master.radius)
			min_turns = minf(min_turns,master.turns)
			max_turns = maxf(max_turns,master.turns)
			var raw_turn: float = 0.0
			var fixed_turn: float = 0.0
			var revolution: int = roundi(float(Curly.KNOTS-2)/master.turns)
			for i: int in range(16,54-revolution):
				turn_spacing_sum += points[i].distance_to(points[i+revolution])
				turn_spacing_count += 1
			for i: int in range(16,54):
				var center: Vector3 = master.centers[i-1]
				var raw: Vector3 = master.points[i-1]-center
				var fixed: Vector3 = frame*points[i]-center
				mean_helix_error += absf(fixed.length()-raw.length())
				helix_count += 1
				var raw_next: Vector3 = master.points[i]-master.centers[i]
				var fixed_next: Vector3 = frame*points[i+1]-master.centers[i]
				raw_turn += raw.angle_to(raw_next)
				fixed_turn += fixed.angle_to(fixed_next)
			helix_turn_sum += raw_turn
			corrected_turn_sum += fixed_turn
	expect(groups.size()>=Curly.LOCK_COUNT and min_radius>=0.0058 and max_radius<=0.0092 and min_turns>=1.9 and max_turns>3.0,"Finer independent compact spiral axes with bounded radii and staggered turns")
	expect(min_turns>=3.3 and max_turns>5.0 and max_turns<5.7,"Compact V6 ringlets increase turn density by approximately 1.65x")
	expect(coherence_count>100 and average_coherence/maxi(1,coherence_count)<0.006,"Narrow coherent corrected locks")
	expect(helix_count>100 and mean_helix_error/maxi(1,helix_count)<0.006 and corrected_turn_sum>helix_turn_sum*0.7,"Corrected master preserves 3D ringlet rotation")
	var turn_spacing: float = turn_spacing_sum/maxi(1,turn_spacing_count)
	expect(turn_spacing_count>100 and turn_spacing>0.009 and turn_spacing>8.0*average_coherence/maxi(1,coherence_count),"Open successive turns relative to the lock cross-section")
	expect(turn_spacing<0.030,"Compact ringlets have shorter axial spacing")
	expect(fringe_count>5 and side_count>5 and fringe_length/maxi(1,fringe_count)<side_length/maxi(1,side_count),"Shorter frontal layers")
	expect(fringe_lowest>bounds.end.y-0.090,"Central fringe remains above the previous eye-level hem")
	var crown_separation: float = crown_tip_height/maxi(1,crown_count)-lower_tip_height/maxi(1,lower_count)
	expect(crown_count>5 and lower_count>5 and crown_separation>0.055,"Distinct rounded crown layers above the cheek-length hem")
	expect(crossing==0 and inward==0 and reliable>0,"No observed free segment crossings or inward >2mm")
	_silhouette(fitted,bounds,corrected,ids)
	print("CURLY_LOCK groups=",groups.size()," radius_mm=",min_radius*1000.0,"..",max_radius*1000.0," turns=",min_turns,"..",max_turns," coherence_mm=",average_coherence/maxi(1,coherence_count)*1000.0," radius_error_mm=",mean_helix_error/maxi(1,helix_count)*1000.0," retained_turn=",corrected_turn_sum/maxf(helix_turn_sum,0.001)," turn_spacing_mm=",turn_spacing*1000.0," fringe_mm=",fringe_length/maxi(1,fringe_count)*1000.0," fringe_lowest_below_crown_mm=",(bounds.end.y-fringe_lowest)*1000.0," side_mm=",side_length/maxi(1,side_count)*1000.0," crown_separation_mm=",crown_separation*1000.0," crossing=",crossing," inward=",inward," reliable=",reliable)

func _silhouette(fitted: Dictionary,bounds: AABB,curves: Dictionary,ids: Array[int]) -> void:
	var center: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var cheek_cells: Array[Dictionary] = [{},{}]
	var ear_cells: Array[Dictionary] = [{},{}]
	var chin_guides: Array[Dictionary] = [{},{}]
	var cheek_width: Array[float] = [0.0,0.0]
	var hem_width: Array[float] = [0.0,0.0]
	var chin_width: Array[float] = [0.0,0.0]
	var rear_extent: float = 0.0
	for id: int in ids:
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		var points: PackedVector3Array = curves[id]
		for i: int in range(8,points.size()):
			var world: Vector3 = frame*points[i]
			var q: Vector3 = (world-center)/half
			var depth: float = bounds.end.y-world.y
			var side: int = int(q.x>=0.0)
			var x: float = absf(q.x)
			if depth>0.065:
				rear_extent = maxf(rear_extent,-q.z)
			if q.z<0.24 or x<0.65:
				continue
			if depth>=0.105 and depth<0.175:
				cheek_cells[side][Vector2i(floori(x*10.0),floori(depth/0.008))] = true
				cheek_width[side] = maxf(cheek_width[side],x)
			if depth>=0.095 and depth<0.165 and x<1.38 and q.z>0.40:
				ear_cells[side][Vector2i(floori(x*10.0),floori(depth/0.008))] = true
			if depth>=0.175 and depth<0.235:
				hem_width[side] = maxf(hem_width[side],x)
				if depth>=0.195:
					chin_guides[side][id] = true
				if depth>=0.205:
					chin_width[side] = maxf(chin_width[side],x)
	for side: int in 2:
		expect(cheek_cells[side].size()>=65,"Broad front-projected cheek coverage")
		expect(ear_cells[side].size()>=30,"Inner ringlets fill front-of-ear projection")
		expect(chin_guides[side].size()>=20,"Independent guides reach the chin-height hem")
		expect(cheek_width[side]>=1.80 and hem_width[side]<=cheek_width[side]*1.10,"Full cheek envelope with tucked lower edge")
	expect(rear_extent<1.58,"Rear silhouette does not dominate the face-framing mass")
	print("CURLY_SILHOUETTE cheek_cells=",cheek_cells[0].size(),"/",cheek_cells[1].size()," ear_cells=",ear_cells[0].size(),"/",ear_cells[1].size()," chin_guides=",chin_guides[0].size(),"/",chin_guides[1].size()," cheek_width=",cheek_width," hem_width=",hem_width," chin_width=",chin_width," rear_extent=",rear_extent)


func expect(ok: bool,message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok
