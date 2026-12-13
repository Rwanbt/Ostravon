extends RefCounted
## Experimental quasi-static long straight rest groom. Gravity supplies the
## descending tangent; fitted triangles are unilateral obstacles only.
## Dry fibres never seek the body after leaving it.
const Anatomical = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const PickSurface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const PROFILE: int = 0
const STEP_M: float = 0.011
const TURN: float = 0.29

static func generate(fitted: Dictionary, ids: Array[int], scale: float, surface: PickSurface) -> Dictionary:
	if not is_finite(scale) or scale<0.75 or scale>1.25 or ids.is_empty() or ids.size()>Set.ROOT_COUNT or not Anatomical._valid_fitted(fitted):
		return {}
	if surface==null or not surface.is_rest_pose() or not surface.prepare_contacts():
		return {}
	var revision: int = surface.geometry_revision()
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	for root: Vector3 in fitted.positions:
		bounds = bounds.expand(root)
	if not bounds.has_volume():
		return {}
	var result: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		if id<0 or id>=Set.ROOT_COUNT or result.has(id):
			return {}
		var line: PackedVector3Array = _settle(bounds,fitted.positions[id],fitted.frames[id],scale,surface)
		if not Set.valid_curve(id,line):
			return {}
		result[id] = line
	return result if surface.geometry_revision()==revision else {}

static func _settle(bounds: AABB, root: Vector3, basis: Basis, scale: float, surface: PickSurface) -> PackedVector3Array:
	var frame := Transform3D(basis,root)
	var center: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var q: Vector3 = (root-center)/half
	var side: float = -1.0 if q.x<0.0 else 1.0
	var front: float = smoothstep(-0.55,0.10,q.z)
	var root_contact: Dictionary = surface.nearest_contact(root,Clearance.ROOT_MATCH_M)
	if root_contact.is_empty() or root_contact.normal.dot(basis.y)<0.5:
		return PackedVector3Array()
	# Distinct layers are measured in millimetres, not arbitrary bulk.
	var layer: float = 0.004+0.0055*smoothstep(-0.6,0.95,q.y)+0.0015*sin(q.x*8.0+q.z*6.0)
	# Lateral follicles close to the upper ear need a little more
	# separation before settling down its convex rim. Without this,
	# a nearly tangent step can enter the ear's concave fold.
	var ear_lane: float = smoothstep(0.78,0.96,absf(q.x))*(1.0-smoothstep(0.18,0.48,absf(q.z+0.12)))*(1.0-smoothstep(0.20,0.65,q.y))
	var temporal: float = smoothstep(0.45,0.85,absf(q.x))*(1.0-smoothstep(0.22,0.62,absf(q.z+0.12)))
	var hem_y: float = bounds.position.y-(0.385+0.030*front+0.016*sin(q.z*5.0+q.x*4.0)+0.012*q.y)*scale
	var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*Anatomical.ROOT_EDGE])
	var previous: Vector3 = basis.y
	var position: Vector3 = frame*points[-1]
	var contact: Dictionary = surface.nearest_contact(position,Clearance.SEARCH_M)
	var arc: float = Anatomical.ROOT_EDGE
	# The part is a local growth direction, faded out before the free fall.
	# Anterior follicles comb toward the temple instead of over the eyes.
	var scalp_side := Vector3(side,0,0)
	var rear: float = 1.0-smoothstep(-0.95,-0.30,q.z)
	# Front/back preference is established at the scalp, not at the torso.
	var depth_flow := Vector3(0,0,lerpf(-1.0,1.0,front))
	# Frontmost roots retain more anterior depth in the short scalp comb.
	# Keep the independently qualified temporal curtain unchanged.
	var anterior: float = smoothstep(0.35,0.95,q.z)*(1.0-0.8*temporal)
	var scalp_flow: Vector3 = scalp_side*(1.0-0.65*rear)+depth_flow*(0.30+0.35*rear)*(1.0-0.55*temporal)+Vector3.BACK*0.22*anterior
	scalp_flow -= basis.y*scalp_flow.dot(basis.y)
	if scalp_flow.length_squared()<0.0001:
		scalp_flow = Vector3.DOWN-basis.y*Vector3.DOWN.dot(basis.y)
	scalp_flow = scalp_flow.normalized()
	for index: int in range(2,Set.MAX_POINTS):
		if position.y<=hem_y and index>12:
			break
		var step: float = STEP_M*scale
		# Reserve the last knots for the actual hem on tall/wide anatomies.
		step = maxf(step,(position.y-hem_y)/float(Set.MAX_POINTS-index))
		# A pinned root exits normally, but the next few short edges turn
		# rapidly along the scalp. A full-size first edge makes a false
		# upright crown before gravity has a chance to act.
		var root_turn: float = 1.0-smoothstep(0.005,0.038,arc)
		step = lerpf(step,0.0045*scale,root_turn)
		step = minf(step,0.018)
		var tangent: Vector3 = Vector3.DOWN
		var active_layer: float = layer+0.008*ear_lane*(1.0-smoothstep(0.045,0.12,arc))
		var comb: float = (1.0-smoothstep(0.012,0.100,arc))*smoothstep(-0.6,0.55,q.z)
		comb = maxf(comb,(1.0-smoothstep(0.004,0.060,arc))*maxf(0.0,basis.y.y))
		tangent = (tangent+scalp_flow*comb*3.0).normalized()
		# Anticipate only a local obstacle in the descending path of
		# temporal fibres. The pinna protrudes beyond the scalp; routing
		# after a collision splits the curtain into anterior/rear strips.
		# A one-sided lookahead clears its rim before the guide reaches it.
		# Once clear, no force remains and the strand falls vertically.
		var ear_height: float = position.y-bounds.position.y
		var temporal_depth: float = absf(position.z-center.z+half.z*0.12)
		var ear_avoid: float = 0.0
		if ear_height>0.005 and ear_height<0.105 and absf(position.x-center.x)>half.x*0.60 and temporal_depth<half.z*0.42:
			for look: float in [0.012,0.024,0.036]:
				var y: float = position.y-look
				if y<bounds.position.y+0.003:
					continue
				var hit: Dictionary = surface.segment_contact(Vector3(center.x+side*(half.x+0.060),y,position.z),Vector3(center.x,y,position.z))
				if hit.is_empty():
					continue
				var extent: float = (hit.point.x-center.x)*side
				var gap: float = extent+active_layer+0.003-absf(position.x-center.x)
				ear_avoid = maxf(ear_avoid,clampf(gap/look,0.0,1.0))
			if ear_avoid>0.0:
				tangent = (tangent+scalp_side*ear_avoid*1.35).normalized()
		# A short vertical ray anticipates the real anterior shoulder.
		# Only a collision in the descending path can change free fall.
		# Starting the turn before impact distributes the inner bank
		# across the upper chest without pulling it toward the torso.
		var shoulder_depth: float = bounds.position.y-position.y
		var medial_root: float = smoothstep(0.05,0.90,q.z)
		if shoulder_depth>0.025 and shoulder_depth<0.18 and medial_root>0.05:
			var obstacle: Dictionary = surface.segment_contact(position,position+Vector3.DOWN*0.045)
			if not obstacle.is_empty():
				var obstacle_normal: Vector3 = obstacle.normal
				if obstacle_normal.y>0.15 and obstacle_normal.z>0.10:
					var normal_yz := Vector3(0,obstacle_normal.y,obstacle_normal.z)
					var slide_yz := Vector3(0,-obstacle_normal.z,obstacle_normal.y).normalized()
					var clearance_weight: float = smoothstep(half.x*0.58,half.x*1.15,absf(position.x-center.x))
					var medial_slide: Vector3 = -scalp_side*(0.95*medial_root*clearance_weight)
					medial_slide -= normal_yz*(medial_slide.dot(obstacle_normal)/maxf(0.01,normal_yz.length_squared()))
					var obstacle_slide: Vector3 = (slide_yz+medial_slide).normalized()
					var imminence: float = 1.0-smoothstep(0.012,0.045,position.distance_to(obstacle.point))
					# Keep anticipatory steering modest until the obstacle
					# is close enough to support a real contact response.
					var obstacle_gap: float = position.distance_to(obstacle.point)
					var response: float = lerpf(0.65,0.85,1.0-smoothstep(0.018,0.035,obstacle_gap))
					tangent = tangent.lerp(obstacle_slide,imminence*medial_root*response).normalized()
		# Unilateral contact: react only to a nearby surface in the path
		# of the next step. No attraction even when the gap is large.
		if not contact.is_empty() and contact.normal.length_squared()>0.5:
			var normal: Vector3 = contact.normal
			var distance: float = (position-contact.point).dot(normal)
			var approach: float = maxf(0.0,-tangent.dot(normal))
			var predicted_gap: float = distance-approach*step
			if predicted_gap<active_layer:
				# At the shoulder choose a collision tangent in the
				# sagittal plane. Lateral escape down the arm would
				# remain a large offset for the entire free lower span.
				var shoulder: bool = position.y<bounds.position.y-0.025 and normal.y>0.15 and approach>0.05
				if shoulder:
					var sagittal := Vector3(0,normal.y,normal.z).normalized()
					var sign_z: float = signf(normal.z) if absf(normal.z)>0.12 else (1.0 if front>=0.5 else -1.0)
					var slide := Vector3(0,-absf(sagittal.z),sign_z*sagittal.y)
					# The anterior shoulder is a curved obstacle, not a
					# fixed sagittal rail. Distribute its front-facing
					# slide by root order: frontal roots can turn toward
					# the medial chest, while temple roots retain width.
					# The correction lies in the actual contact plane
					# and vanishes immediately upon leaving the obstacle.
					if sign_z>0.0 and front>0.4:
						var clavicle: float = 1.0-smoothstep(0.13,0.21,shoulder_depth)
						var medial: float = lerpf(smoothstep(0.05,0.90,q.z),smoothstep(-0.02,0.78,q.z),clavicle)
						var inner_clearance: float = smoothstep(half.x*0.52,half.x*1.02,absf(position.x-center.x))
						var lateral := -scalp_side*(lerpf(0.78,2.15,clavicle)*medial*inner_clearance)
						var sagittal_normal := Vector3(0,normal.y,normal.z)
						lateral -= sagittal_normal*(lateral.dot(normal)/maxf(0.01,sagittal_normal.length_squared()))
						var proposed: Vector3 = (slide+lateral).normalized()
						if proposed.y<=0.0:
							slide = proposed
					tangent = slide+normal*clampf((active_layer-distance)*65.0,0.0,0.30)
				else:
					tangent += normal*approach
					tangent += normal*clampf((active_layer-distance)*85.0,0.0,0.70)
					if ear_avoid>0.0:
						# Prefer escaping the pinna laterally rather than
						# displacing the guide into the adjacent depth lane.
						tangent = tangent.lerp((Vector3.DOWN+scalp_side*ear_avoid*1.5).normalized(),0.55)
				# At the top of a convex obstacle the projected gravity
				# can vanish. Use the existing lay of the strand to
				# choose a local escape, never a remote target.
				if tangent.length_squared()<0.08:
					var slide: Vector3 = previous-normal*previous.dot(normal)
					var depth_slide: Vector3 = depth_flow-normal*depth_flow.dot(normal)
					tangent += (slide+depth_slide*0.65).normalized()*0.8
		if tangent.length_squared()<0.01:
			tangent = Vector3.DOWN
		var turn_limit: float = lerpf(TURN,0.60,root_turn)
		# Release curvature only when the desired tangent is already
		# gravity and a short descending path is demonstrably clear.
		# Contact routing and the scalp are untouched by this release.
		if shoulder_depth>0.040 and tangent.normalized().dot(Vector3.DOWN)>0.99999 and previous.dot(Vector3.DOWN)<0.999:
			if surface.segment_contact(position,position+Vector3.DOWN*0.045).is_empty():
				turn_limit = 0.43
		tangent = Guide.turn_toward(previous,tangent.normalized(),turn_limit)
		var choice: Dictionary = Clearance._select_edge(frame,points[-1],step,tangent,previous,contact,surface,turn_limit+0.05)
		# Local concave features may demand a smaller integration step.
		# Retry at half-step before permitting a larger collision turn.
		if choice.is_empty():
			step *= 0.5
			choice = Clearance._select_edge(frame,points[-1],step,tangent,previous,contact,surface,turn_limit+0.18)
		if choice.is_empty():
			step *= 0.65
			choice = Clearance._select_edge(frame,points[-1],step,tangent,previous,contact,surface,0.88)
		if choice.is_empty():
			# Recover from a steep or concave triangle without tunneling.
			# This is an exceptional local contact turn, not a bulk route.
			choice = Clearance._select_edge(frame,points[-1],step,tangent,previous,contact,surface,PI*0.5)
		if choice.is_empty():
			return PackedVector3Array()
		var next_point: Vector3 = choice.local
		previous = (basis*(next_point-points[-1])).normalized()
		points.append(next_point)
		position = frame*next_point
		contact = choice.end_contact
		arc += step
	return _finish_hem(points,frame,bounds,q,scale,surface)

## A bounded terminal cut, after the original gravity integration. The
## original path is untouched above the last 30mm, including its knot budget.
## The rear and anterior banks retain distinct lengths and a softly rounded
## silhouette. Never attract a free strand to the body.
static func _finish_hem(points: PackedVector3Array,frame: Transform3D,bounds: AABB,q: Vector3,scale: float,surface: PickSurface) -> PackedVector3Array:
	if points.size()<13:
		return points
	var tip: Vector3 = frame*points[-1]
	var center: Vector3 = bounds.get_center()
	var front_bank: float = smoothstep(-0.025,0.025,tip.z-center.z)
	var contour: float = 0.004*cos(absf(q.x)*PI*0.5)+0.002*cos(q.z*PI)
	var target_y: float = bounds.position.y-(0.388+0.030*front_bank+contour)*scale
	# Restrict change to the terminal arc, not the upstream integrator.
	var delta: float = clampf((target_y-tip.y)*0.55,-0.024,0.024)
	if absf(delta)<0.00005:
		return points
	target_y = tip.y+delta
	if delta>0.0:
		var walked: float = 0.0
		for i: int in range(points.size()-1,1,-1):
			var a: Vector3 = frame*points[i-1]
			var b: Vector3 = frame*points[i]
			var edge: float = a.distance_to(b)
			if a.y>=target_y and b.y<target_y and a.y-b.y>0.000001:
				var t: float = (a.y-target_y)/(a.y-b.y)
				if walked+edge*(1.0-t)>0.030:
					return points
				var trimmed: PackedVector3Array = points.slice(0,i)
				if t*edge>0.00005:
					trimmed.append(points[i-1].lerp(points[i],t))
				return trimmed if trimmed.size()>=4 else points
			walked += edge
			if walked>0.030:
				break
		return points
	var tangent: Vector3 = (frame.basis*(points[-1]-points[-2])).normalized()
	if tangent.dot(Vector3.DOWN)<0.985:
		return points
	var distance: float = delta/tangent.y
	if distance>0.030:
		return points
	var end: Vector3 = tip+tangent*distance
	if not surface.segment_contact(tip,end).is_empty():
		return points
	for point: Vector3 in [tip.lerp(end,0.5),end]:
		if Clearance._inward(surface.nearest_contact(point,Clearance.SEARCH_M)):
			return points
	# Continue the last straight edge; no change to the previous knots.
	var extended: PackedVector3Array = points.duplicate()
	extended[-1] = frame.affine_inverse()*end
	return extended
