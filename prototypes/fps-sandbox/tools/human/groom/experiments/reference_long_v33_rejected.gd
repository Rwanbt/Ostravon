extends RefCounted
## Experimental quasi-static long straight rest groom. Gravity supplies the
## descending tangent; fitted triangles are unilateral obstacles only.
## Dry fibres never seek the body after leaving it.
const Anatomical = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const PickSurface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const Base = preload("res://systems/character/groom/curves/reference_long_gravity.gd")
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
	var face_ridge: Dictionary = _face_ridge(bounds,surface)
	var result: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		if id<0 or id>=Set.ROOT_COUNT or result.has(id):
			return {}
		var line: PackedVector3Array = _settle(bounds,fitted.positions[id],fitted.frames[id],scale,surface,face_ridge)
		if not Set.valid_curve(id,line):
			return {}
		result[id] = line
	if surface.geometry_revision()!=revision:
		return {}
	var opened: Dictionary = _map_sheet(result,fitted,bounds,scale,surface,face_ridge)
	if opened.size()!=ids.size():
		return {}
	var baseline: Dictionary = Base.generate(fitted,ids,scale,surface)
	if baseline.size()!=ids.size():
		return {}
	return _select_face_routes(baseline,opened,fitted,bounds,surface,face_ridge)

static func _settle(bounds: AABB, root: Vector3, basis: Basis, scale: float, surface: PickSurface, face_ridge: Dictionary, prefix: PackedVector3Array = PackedVector3Array()) -> PackedVector3Array:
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
	if not prefix.is_empty():
		points = prefix.duplicate()
		previous = (basis*(points[-1]-points[-2])).normalized()
		position = frame*points[-1]
		contact = surface.nearest_contact(position,Clearance.SEARCH_M)
		arc = 0.0
		for i: int in range(1,points.size()):
			arc += points[i-1].distance_to(points[i])
	# The part is a local growth direction, faded out before the free fall.
	# Anterior follicles comb toward the temple instead of over the eyes.
	var scalp_side := Vector3(side,0,0)
	var rear: float = 1.0-smoothstep(-0.95,-0.30,q.z)
	# Front/back preference is established at the scalp, not at the torso.
	var depth_flow := Vector3(0,0,lerpf(-1.0,1.0,front))
	# Frontmost roots retain more anterior depth in the short scalp comb.
	# Keep the independently qualified temporal curtain unchanged.
	var anterior: float = smoothstep(0.35,0.95,q.z)*(1.0-0.8*temporal)
	# V24 ordered medial anterior family; lower continuation remains V23.7.
	# Separate the leading face-framing family from the immediately
	# adjacent medial family. The dividing depth is the fitted lateral
	# cheek/temple ridge, not an absolute root ID or a target on skin.
	var ridge_z: float = face_ridge[int(side)]
	var root_depth: float = root.z-center.z
	var leading: float = smoothstep(ridge_z-half.z*0.28,ridge_z+half.z*0.03,root_depth)
	var medial_lane: float = smoothstep(ridge_z-half.z*0.60,ridge_z-half.z*0.28,root_depth)
	var inner_front: float = medial_lane*(1.0-leading)*(1.0-smoothstep(0.24,0.74,absf(q.x)))
	var side_flow: float = (1.0-0.65*rear)*(1.0-0.55*inner_front)
	var scalp_flow: Vector3 = scalp_side*side_flow+depth_flow*(0.30+0.35*rear)*(1.0-0.55*temporal)+Vector3.BACK*0.22*anterior
	scalp_flow -= basis.y*scalp_flow.dot(basis.y)
	if scalp_flow.length_squared()<0.0001:
		scalp_flow = Vector3.DOWN-basis.y*Vector3.DOWN.dot(basis.y)
	scalp_flow = scalp_flow.normalized()
	for index: int in range(points.size(),Set.MAX_POINTS):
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
		if prefix.is_empty():
			comb *= 1.0-0.42*inner_front*smoothstep(0.018,0.060,arc)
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
				# Once the strand is measurably free and the remaining fall
				# is clear, avoid carrying residual shoulder steering into
				# another free edge. The permitted 0.60 rad root turn is
				# also an upper bound here, not a global solver change.
				var remaining: float = position.y-hem_y
				if contact.get("distance",Clearance.SEARCH_M)>=0.012 and previous.angle_to(Vector3.DOWN)<=0.60 and remaining>0.0:
					if surface.segment_contact(position,position+Vector3.DOWN*remaining).is_empty():
						turn_limit = 0.6001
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

## A shared cross-section map rotates the complete anterior family while
## preserving lane order. Its only radial change compensates a larger
## anatomical obstacle. Continuation begins before the old jaw fade.
const SECTION_LOW: float = -0.035
const SECTION_STEP: float = 0.010
const SECTION_COUNT: int = 19
const ANGLE_STEPS: int = 24

static func _section_radii(bounds: AABB,surface: PickSurface) -> Dictionary:
	var c: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var grid: Dictionary = {}
	for side: int in [-1,1]:
		var rows: Array[PackedFloat32Array] = []
		for row: int in range(SECTION_COUNT):
			var y: float = bounds.position.y+SECTION_LOW+row*SECTION_STEP
			var values := PackedFloat32Array()
			for i: int in range(ANGLE_STEPS+1):
				var angle: float = float(i)/ANGLE_STEPS*PI*0.5
				var direction := Vector3(side*half.x*cos(angle),0,half.z*sin(angle))
				var origin := Vector3(c.x,y,c.z)
				var hit: Dictionary = surface.segment_contact(origin+direction*3.0,origin)
				values.append((hit.point-origin).length()/direction.length() if not hit.is_empty() else 0.0)
			rows.append(values)
		grid[side] = rows
	return grid

static func _radial_sample(grid: Dictionary,side: int,height: float,angle: float) -> float:
	var rows: Array = grid[side]
	var y: float = clampf((height-SECTION_LOW)/SECTION_STEP,0.0,SECTION_COUNT-1.0)
	var a: float = clampf(angle/(PI*0.5)*ANGLE_STEPS,0.0,float(ANGLE_STEPS))
	var row: int = mini(floori(y),SECTION_COUNT-2)
	var col: int = mini(floori(a),ANGLE_STEPS-1)
	var low: float = lerpf(rows[row][col],rows[row][col+1],a-col)
	var high: float = lerpf(rows[row+1][col],rows[row+1][col+1],a-col)
	return lerpf(low,high,y-row)

static func _sheet_point(p: Vector3,arc: float,bounds: AABB,grid: Dictionary,side_grid: Dictionary,strength: float) -> Vector3:
	var h: float = p.y-bounds.position.y
	var weight: float = smoothstep(-0.035,0.045,h)*(1.0-smoothstep(0.100,0.145,h))*smoothstep(0.018,0.065,arc)
	if weight<=0.0:
		return p
	var c: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var side: int = -1 if p.x<c.x else 1
	var x: float = absf(p.x-c.x)/half.x
	var z: float = (p.z-c.z)/half.z
	if z<=0.0 or x<0.0001:
		return p
	var theta: float = atan2(z,x)
	var angle: float = theta-strength*weight*sin(2.0*theta)
	var radius: float = Vector2(x,z).length()
	var before: float = _radial_sample(grid,side,h,theta)
	var after: float = _radial_sample(grid,side,h,angle)
	# Outward-only compensation preserves an existing free gap without
	# moving a strand toward the skin when the new obstacle is smaller.
	radius += maxf(0.0,after-before)
	# A monotone depth compression about the inner temporal lane. The
	# head edge changes strongly, while lanes that already reach the
	# clavicle with minimal interference keep their depth.
	var depth_m: float = p.z-c.z
	var pivot: float = half.z*0.30
	var compression: float = strength*weight*1.65
	var next_z: float = maxf(half.z*radius*sin(angle),depth_m-compression*maxf(0.0,depth_m-pivot))
	next_z = minf(next_z,depth_m)
	if absf(next_z-depth_m)<0.000001:
		return p
	var mapped_x: float = half.x*radius*cos(angle)
	var old_x: float = x*half.x
	var surface_x: float = _lateral_sample(side_grid,side,h,next_z)
	var clearance_x: float = maxf(old_x,surface_x+0.003)
	var next_x: float = minf(mapped_x,maxf(old_x,clearance_x))
	return Vector3(c.x+side*next_x,p.y,c.z+next_z)

## Handoff on the stable part of the upper map, before its old jaw fade.
## The following path is a fresh unilateral gravity solution on the actual
## neck/shoulder/chest; there is no target on the old guide.
const HANDOFF_HEIGHT: float = 0.045
const MAP_STRENGTH: float = 0.26

static func _map_sheet(curves: Dictionary,fitted: Dictionary,bounds: AABB,scale: float,surface: PickSurface,face_ridge: Dictionary) -> Dictionary:
	var grid: Dictionary = _section_radii(bounds,surface)
	var side_grid: Dictionary = _lateral_grid(bounds,surface)
	var mapped: Dictionary[int,PackedVector3Array] = {}
	var continued: int = 0
	for id: int in curves:
		var line: PackedVector3Array = curves[id]
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		var inverse: Transform3D = frame.affine_inverse()
		var trial := PackedVector3Array([line[0],line[1]])
		var arc: float = line[0].distance_to(line[1])
		var changed: bool = false
		for i: int in range(2,line.size()):
			arc += line[i-1].distance_to(line[i])
			var p: Vector3 = frame*line[i]
			var q: Vector3 = _sheet_point(p,arc,bounds,grid,side_grid,MAP_STRENGTH)
			changed = changed or p.distance_to(q)>0.00005
			trial.append(inverse*q if p!=q else line[i])
			if p.y<bounds.position.y+HANDOFF_HEIGHT and (frame*line[i-1]).y>=bounds.position.y+HANDOFF_HEIGHT:
				break
		if not changed:
			mapped[id] = line
			continue
		if trial.size()>=line.size() or not _safe_sheet(line,trial,frame,surface):
			printerr("SHEET_PREFIX_INVALID id=",id)
			return {}
		var neck: PackedVector3Array = _continue_neck(trial,frame*line[trial.size()-1],frame,bounds,surface)
		if neck.is_empty():
			printerr("SHEET_NECK_INVALID id=",id)
			return {}
		var route: PackedVector3Array = _settle(bounds,frame.origin,frame.basis,scale,surface,face_ridge,neck)
		if not Set.valid_curve(id,route):
			printerr("SHEET_CONTINUATION_INVALID id=",id)
			return {}
		mapped[id] = route
		continued += 1
	print("SHEET_CONTINUATION count=",continued," strength=",MAP_STRENGTH)
	return mapped

static func _safe_sheet(line: PackedVector3Array,trial: PackedVector3Array,frame: Transform3D,surface: PickSurface) -> bool:
	for i: int in range(2,trial.size()):
		if line[i]==trial[i] and line[i-1]==trial[i-1]:
			continue
		var a: Vector3 = frame*trial[i-1]
		var b: Vector3 = frame*trial[i]
		var length: float = a.distance_to(b)
		if length<0.00005 or length>0.030 or not surface.segment_contact(a,b).is_empty():
			return false
		if Clearance._inward(surface.nearest_contact(b,Clearance.SEARCH_M)) or Clearance._inward(surface.nearest_contact(a.lerp(b,0.5),Clearance.SEARCH_M)):
			return false
		if i+1<trial.size():
			var turn: float = (trial[i]-trial[i-1]).angle_to(trial[i+1]-trial[i])
			var old_turn: float = (line[i]-line[i-1]).angle_to(line[i+1]-line[i])
			if turn>maxf(old_turn+0.12,0.70):
				return false
	return true

const DEPTH_STEP: float = 0.005
const DEPTH_COUNT: int = 29
const DEPTH_LOW: float = -0.015

static func _lateral_grid(bounds: AABB,surface: PickSurface) -> Dictionary:
	var c: Vector3 = bounds.get_center()
	var grid: Dictionary = {}
	for side: int in [-1,1]:
		var rows: Array[PackedFloat32Array] = []
		for row: int in range(SECTION_COUNT):
			var y: float = bounds.position.y+SECTION_LOW+row*SECTION_STEP
			var values := PackedFloat32Array()
			for col: int in range(DEPTH_COUNT):
				var z: float = c.z+DEPTH_LOW+col*DEPTH_STEP
				var hit: Dictionary = surface.segment_contact(Vector3(c.x+side*0.25,y,z),Vector3(c.x,y,z))
				values.append(absf(hit.point.x-c.x) if not hit.is_empty() else 0.0)
			rows.append(values)
		grid[side] = rows
	return grid

static func _lateral_sample(grid: Dictionary,side: int,height: float,depth: float) -> float:
	var rows: Array = grid[side]
	var y: float = clampf((height-SECTION_LOW)/SECTION_STEP,0.0,SECTION_COUNT-1.0)
	var z: float = clampf((depth-DEPTH_LOW)/DEPTH_STEP,0.0,DEPTH_COUNT-1.0)
	var row: int = mini(floori(y),SECTION_COUNT-2)
	var col: int = mini(floori(z),DEPTH_COUNT-2)
	var low: float = lerpf(rows[row][col],rows[row][col+1],z-col)
	var high: float = lerpf(rows[row+1][col],rows[row+1][col+1],z-col)
	return lerpf(low,high,y-row)

## Estimate support timing from the actual old descending ray, then choose
## the nearest anterior lane whose contact begins no more than one guide
## edge earlier. This is a geometric constraint, not a target on the old
## curve. The whole approach is completed before free lower fall.
const NECK_EXIT: float = -0.035
const SUPPORT_DEPTH_DELTA: float = 0.012

static func _continue_neck(prefix: PackedVector3Array,old_anchor: Vector3,frame: Transform3D,bounds: AABB,surface: PickSurface) -> PackedVector3Array:
	var start: Vector3 = frame*prefix[-1]
	var end_y: float = bounds.position.y+NECK_EXIT
	var distance: float = start.y-end_y
	if distance<=0.005:
		return prefix
	var target_z: float = start.z
	var original_hit: Dictionary = surface.segment_contact(old_anchor,Vector3(old_anchor.x,bounds.position.y-0.32,old_anchor.z))
	if not original_hit.is_empty() and original_hit.normal.y>0.10 and original_hit.normal.z>0.10 and original_hit.point.y<bounds.position.y-0.08:
		var y: float = original_hit.point.y+SUPPORT_DEPTH_DELTA
		var c: Vector3 = bounds.get_center()
		var boundary: Dictionary = surface.segment_contact(Vector3(start.x,y,c.z+0.4),Vector3(start.x,y,c.z-0.4))
		if not boundary.is_empty() and boundary.normal.z>0.0:
			target_z = maxf(target_z,minf(old_anchor.z,boundary.point.z+0.004))
	var result: PackedVector3Array = prefix.duplicate()
	var inverse: Transform3D = frame.affine_inverse()
	var count: int = maxi(2,ceili(distance/STEP_M))
	var previous: Vector3 = (frame.basis*(result[-1]-result[-2])).normalized()
	for i: int in range(1,count+1):
		var t: float = float(i)/count
		var point := Vector3(start.x,lerpf(start.y,end_y,t),lerpf(start.z,target_z,smoothstep(0.0,1.0,t)))
		var local: Vector3 = inverse*point
		var a: Vector3 = frame*result[-1]
		var b: Vector3 = frame*local
		var edge: Vector3 = b-a
		if edge.length()<0.00005 or edge.length()>0.030 or previous.angle_to(edge)>0.70:
			return PackedVector3Array()
		if not surface.segment_contact(a,b).is_empty() or Clearance._inward(surface.nearest_contact(b,Clearance.SEARCH_M)) or Clearance._inward(surface.nearest_contact(a.lerp(b,0.5),Clearance.SEARCH_M)):
			return PackedVector3Array()
		result.append(local)
		previous = edge.normalized()
	return result

## Fitted cheek/temple break: where the frontal envelope turns lateral.
## A median over the upper cheek and temple avoids relying on one triangle.
## This is a root-family boundary only. It never attracts a free fibre.
static func _face_ridge(bounds: AABB,surface: PickSurface) -> Dictionary:
	var c: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var result: Dictionary = {}
	for side: int in [-1,1]:
		var depths: Array[float] = []
		for height_fraction: float in [0.38,0.45,0.52,0.59,0.66]:
			var y: float = bounds.position.y+bounds.size.y*height_fraction
			for i: int in range(25):
				var x: float = c.x+side*half.x*(0.40+float(i)*0.025)
				var hit: Dictionary = surface.segment_contact(Vector3(x,y,c.z+0.30),Vector3(x,y,c.z-0.30))
				if not hit.is_empty() and hit.normal.x*side>=0.88 and hit.normal.z>=0.25 and hit.normal.z<=0.55:
					depths.append(hit.point.z-c.z)
					break
		depths.sort()
		result[side] = depths[depths.size()/2] if not depths.is_empty() else half.z*0.70
	print("FACE_RIDGE ",result)
	return result

## Compare complete, previously qualified solver paths. Never interpolate
## through the face or use the body as a position target. Select the opened
## route only where a profile obstruction is actually reduced, and reject
## paths that add frontal cheek occlusion. All other roots retain V19.
static func _section_at(line: PackedVector3Array,y: float) -> Vector3:
	for i: int in range(1,line.size()):
		var a: Vector3 = line[i-1]
		var b: Vector3 = line[i]
		if a.y>=y and b.y<y:
			return a.lerp(b,(a.y-y)/(a.y-b.y))
	return Vector3(NAN,NAN,NAN)

static func _face_score(line: PackedVector3Array,bounds: AABB,surface: PickSurface,ridge: float,side: float) -> Dictionary:
	var c: Vector3 = bounds.get_center()
	var profile: float = 0.0
	var front_mask: int = 0
	var front_excess: float = 0.0
	var index: int = 0
	# Anatomically fixed sampling, from lower cheek to upper temple.
	for h: float in [-0.040,-0.030,-0.020,-0.010,0.0,0.010,0.020,0.030,0.040,0.050,0.060,0.070,0.080,0.090]:
		var y: float = bounds.position.y+h
		var p: Vector3 = _section_at(line,y)
		if p.is_finite():
			# Test actual frontal projection; no hit means this point
			# cannot hide the cheek on this anatomical horizontal line.
			var f: Dictionary = surface.segment_contact(Vector3(p.x,y,c.z+0.30),Vector3(p.x,y,c.z-0.30))
			if not f.is_empty() and p.z>=f.point.z and absf(p.x-c.x)<bounds.size.x*0.52:
				front_mask |= 1<<index
				front_excess+=maxf(0.0,p.z-f.point.z)
			if p.z-c.z>ridge*0.70 and (p.x-c.x)*side>0.0:
				var s: Dictionary = surface.segment_contact(Vector3(c.x+side*0.30,y,p.z),Vector3(c.x-side*0.30,y,p.z))
				if not s.is_empty() and (p.x-s.point.x)*side>=0.0:
					profile+=p.z-c.z-ridge*0.70
		index+=1
	return {"profile":profile,"front_mask":front_mask,"front_excess":front_excess}

static func _select_face_routes(baseline: Dictionary,opened: Dictionary,fitted: Dictionary,bounds: AABB,surface: PickSurface,face_ridge: Dictionary) -> Dictionary:
	var result: Dictionary[int,PackedVector3Array] = {}
	var selected: int = 0
	var rejected_front: int = 0
	var gain: float = 0.0
	for id: int in baseline:
		var old: PackedVector3Array = baseline[id]
		var fresh: PackedVector3Array = opened[id]
		result[id]=old
		if old==fresh:
			continue
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		var side: float = -1.0 if frame.origin.x<bounds.get_center().x else 1.0
		var before: Dictionary = _face_score(frame*old,bounds,surface,face_ridge[int(side)],side)
		var after: Dictionary = _face_score(frame*fresh,bounds,surface,face_ridge[int(side)],side)
		if before.profile-after.profile<0.005:
			continue
		# Require no newly covered frontal sample and no increased
		# cumulative forward excess where the frontal ray overlaps.
		if (after.front_mask & ~before.front_mask)!=0 or after.front_excess>before.front_excess+0.001:
			rejected_front+=1
			continue
		result[id]=fresh
		selected+=1
		gain+=before.profile-after.profile
	print("FACE_ROUTE_SELECTION selected=",selected," refused_front=",rejected_front," profile_gain_mm=",gain*1000.0)
	return result
