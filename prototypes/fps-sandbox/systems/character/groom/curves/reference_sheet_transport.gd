extends RefCounted
## Opt-in static multi-parent displacement interpolation for long reference hair.
## Requires an already fitted anatomical contact surface; no runtime activation.
## All positions are in the same anatomical coordinate system. Never
## target skin. Incompatible lanes retain their original valid transport.
const RADIUS: float = 0.020
const MAX_SHIFT: float = 0.010
const STEP: float = 0.006
const N: int = 105

static func _lane(points: PackedVector3Array,top: float) -> PackedVector3Array:
	var row := PackedVector3Array()
	row.resize(N)
	var i: int = 1
	for k: int in N:
		var y: float = top-k*STEP
		while i<points.size() and not (points[i-1].y>=y and points[i].y<y):
			if points[i].y<y and points[i-1].y<y:
				break
			i+=1
		if i<points.size() and points[i-1].y>=y and points[i].y<y:
			row[k]=points[i-1].lerp(points[i],(points[i-1].y-y)/(points[i-1].y-points[i].y))
		else:
			row[k]=Vector3(NAN,NAN,NAN)
	return row

static func _at(row: PackedVector3Array,y: float,top: float) -> Vector3:
	var t: float = (top-y)/STEP
	if t<0.0 or t>=N-1:
		return Vector3(NAN,NAN,NAN)
	var i: int = floori(t)
	if not row[i].is_finite() or not row[i+1].is_finite():
		return Vector3(NAN,NAN,NAN)
	return row[i].lerp(row[i+1],t-i)

static func apply(strands: Dictionary,samples: Dictionary,positions: PackedVector3Array,normals: PackedVector3Array,guides: Dictionary,surface: RefCounted,strength: float = 1.0) -> Dictionary:
	if surface==null or not surface.has_method("prepare_contacts") or not surface.has_method("segment_contact") or not surface.prepare_contacts():
		return {}
	if positions.size()!=768 or normals.size()!=768 or guides.size()!=768 or strands.get("omitted",1)!=0 or strands.get("attached",1)!=0 or not is_finite(strength) or strength<0.0 or strength>1.0:
		return {}
	if not strands.get("curves") is Dictionary or not strands.get("parents") is Dictionary or not samples.get("normals") is PackedVector3Array:
		return {}
	for id: int in 768:
		if not positions[id].is_finite() or not normals[id].is_finite() or not guides.get(id) is PackedVector3Array or guides[id].size()<2:
			return {}
	for id: Variant in strands.curves:
		if not id is int or id<0 or id>=samples.normals.size() or not samples.normals[id].is_finite() or not strands.curves[id] is PackedVector3Array or strands.curves[id].size()<2:
			return {}
		var parent: Variant = strands.parents.get(id)
		if not parent is int or parent<0 or parent>=768:
			return {}
	var bounds := AABB(positions[0],Vector3.ZERO)
	for p: Vector3 in positions:
		bounds=bounds.expand(p)
	var center: Vector3 = bounds.get_center()
	var top: float = bounds.end.y+0.030
	var lanes: Dictionary = {}
	var nearby: Dictionary = {}
	for id: int in 768:
		lanes[id]=_lane(guides[id],top)
		var neighbors := PackedInt32Array()
		for j: int in 768:
			if j==id or (positions[id].x-center.x)*(positions[j].x-center.x)<0.0 or normals[id].dot(normals[j])<0.75 or positions[id].distance_to(positions[j])>RADIUS*1.6:
				continue
			neighbors.append(j)
		nearby[id]=neighbors
	var result: Dictionary = strands.duplicate()
	var curves: Dictionary = strands.curves.duplicate()
	var changed: int = 0
	var refused: int = 0
	var eligible: int = 0
	var collision_refused: int = 0
	var max_shift: float = 0.0
	var max_arc_delta: float = 0.0
	for id: int in curves:
		var a: PackedVector3Array = strands.curves[id]
		var parent: int = strands.parents[id]
		var root: Vector3 = a[0]
		var weights: Dictionary = {}
		# Use partition of unity over compatible neighbouring follicle
		# domains. Parent always participates, preventing remote jumps.
		var self_d: float = root.distance_to(positions[parent])
		var self_w: float = maxf(0.10,pow(maxf(0.0,1.0-self_d*self_d/(RADIUS*RADIUS)),2.0))
		for j: int in nearby[parent]:
			var d: float = root.distance_to(positions[j])
			if d>=RADIUS or samples.normals[id].dot(normals[j])<0.70 or (root.x-center.x)*(positions[j].x-center.x)<0.0:
				continue
			# Only blend lanes already adjacent at their release level.
			# Avoid mixing front and back drapes across the shoulder.
			var level: float = bounds.position.y-0.19
			var u: Vector3 = _at(lanes[parent],level,top)
			var v: Vector3 = _at(lanes[j],level,top)
			if not u.is_finite() or not v.is_finite() or u.distance_to(v)>0.030:
				continue
			weights[j]=pow(1.0-d*d/(RADIUS*RADIUS),2.0)
		if weights.is_empty():
			continue
		eligible+=1
		var b: PackedVector3Array = a.duplicate()
		var arc: float = a[0].distance_to(a[1])
		var delta_max: float = 0.0
		# Below release, freeze displacement at the release plane so
		# a vertical free tail remains vertical (no attraction or bend).
		for i: int in range(2,a.size()):
			arc+=a[i-1].distance_to(a[i])
			var y: float = maxf(a[i].y,bounds.position.y-0.19)
			var p: Vector3 = _at(lanes[parent],y,top)
			if not p.is_finite():
				continue
			var delta := Vector3.ZERO
			var total: float = self_w
			for j: int in weights:
				var q: Vector3 = _at(lanes[j],y,top)
				if not q.is_finite():
					continue
				var diff: Vector3 = q-p
				diff.y=0.0
				# Subtract the root-offset component already present in
				# lock transport. Interpolate displacement, not roots.
				var root_diff: Vector3 = positions[j]-positions[parent]
				root_diff.y=0.0
				diff-=root_diff*0.60
				if diff.length()>0.035:
					continue
				delta+=diff*weights[j]
				total+=weights[j]
			delta=(delta/total).limit_length(MAX_SHIFT)*smoothstep(0.010,0.060,arc)*strength
			b[i]+=delta
			delta_max=maxf(delta_max,delta.length())
		if delta_max<0.00005:
			continue
		var old_arc: float = 0.0
		var new_arc: float = 0.0
		var valid: bool = true
		for i: int in range(1,a.size()):
			var old_edge: float = a[i].distance_to(a[i-1])
			var new_edge: float = b[i].distance_to(b[i-1])
			old_arc+=old_edge
			new_arc+=new_edge
			valid=valid and b[i].is_finite() and new_edge>=0.000001 and new_edge>=old_edge*0.85 and new_edge<=old_edge*1.15
			if i>1:
				valid=valid and (b[i]-b[i-1]).angle_to(b[i-1]-b[i-2])<=1.50
		if not valid or absf(new_arc-old_arc)>0.002:
			refused+=1
			continue
		if not accepts_deformation(a,b,surface):
			collision_refused+=1
			refused+=1
			continue
		curves[id]=b
		changed+=1
		max_shift=maxf(max_shift,delta_max)
		max_arc_delta=maxf(max_arc_delta,absf(new_arc-old_arc))
	result.curves=curves
	result.sheet_eligible=eligible
	result.sheet_changed=changed
	result.sheet_refused=refused
	result.sheet_collision_refused=collision_refused
	result.sheet_max_shift_mm=max_shift*1000.0
	result.sheet_max_arc_delta_mm=max_arc_delta*1000.0
	return result


## Reject the entire proposed fibre, never push it against the skin.
## Check every changed edge including the join to the fixed first edge.
## Existing unchanged intersections are not silently repaired or worsened.
static func accepts_deformation(before: PackedVector3Array, after: PackedVector3Array, surface: RefCounted) -> bool:
	if surface == null or not surface.has_method("segment_contact") or before.size() != after.size() or before.size() < 2:
		return false
	if before[0] != after[0] or before[1] != after[1]:
		return false
	for i: int in range(2, after.size()):
		if not after[i].is_finite():
			return false
		if before[i] == after[i] and before[i-1] == after[i-1]:
			continue
		# Candidate segment and each endpoint displacement are tested on
		# the actual triangulated anatomical surface, not an ellipsoid.
		if not surface.segment_contact(after[i-1],after[i]).is_empty():
			return false
		if before[i] != after[i] and not surface.segment_contact(before[i],after[i]).is_empty():
			return false
	return true
