extends RefCounted
## Reference 05. A side-parted bob with a common chin hem, a tucked
## viewer-left temple, and a rounded inward bend. Coordinates are body
## local (+Z anterior); output is follicle local and requires Clearance.
const Anatomical = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const PART_X: float = -0.28
const PROFILE: int = 0

static func generate(fitted: Dictionary, ids: Array[int], scale: float = 1.0) -> Dictionary:
	if not is_finite(scale) or scale<0.75 or scale>1.25 or ids.is_empty() or ids.size()>Set.ROOT_COUNT or not Anatomical._valid_fitted(fitted):
		return {}
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	for root: Vector3 in fitted.positions:
		bounds = bounds.expand(root)
	if not bounds.has_volume():
		return {}
	var result: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		if id<0 or id>=Set.ROOT_COUNT or result.has(id):
			return {}
		var line: PackedVector3Array = _curve(bounds,fitted.positions[id],fitted.frames[id],scale)
		if not Set.valid_curve(id,line):
			return {}
		result[id] = line
	return result

static func _curve(bounds: AABB, root: Vector3, frame: Basis, scale: float) -> PackedVector3Array:
	var center: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var q: Vector3 = (root-center)/half
	var part: float = PART_X+0.12*(1.0-smoothstep(-0.5,0.75,q.z))
	var side: float = -1.0 if q.x<part else 1.0
	var front: float = smoothstep(-0.20,0.90,q.z)
	var back: float = 1.0-smoothstep(-0.95,-0.20,q.z)
	var tuck: float = front*float(side<0.0)
	var main: float = front*float(side>0.0)
	var part_sweep: float = main*smoothstep(0.72,0.98,q.z)*(1.0-smoothstep(0.22,0.65,absf(q.x-part)))
	# Front roots nearest the part form the inner cheek edge; the roots
	# farther behind feed a fuller outer bank instead of a planar wall.
	var layer: float = 0.003*sin(q.x*7.0+q.z*5.0)+0.006*smoothstep(-0.6,0.85,q.y)
	var outer: float = 1.0-smoothstep(0.0,1.0,q.z)
	var side_x: float = side*(half.x+0.010+0.012*outer+layer)
	var side_z: float = half.z*clampf(q.z*0.68+0.20,-0.55,0.82)-0.044*tuck
	# The heavy bank wraps continuously from the anterior cheek to the
	# lateral ear. Do not send all of its roots to the outer silhouette.
	var cheek: float = float(side>0.0)*smoothstep(-0.45,0.45,q.z)
	var inner_bank: float = cheek*(1.0-smoothstep(0.35,0.95,absf(q.x-part)))
	if side>0.0:
		side_x = lerpf(half.x*0.88,half.x+0.024,outer)+layer+0.012*smoothstep(0.72,0.98,q.z)+0.014*part_sweep
		side_z = lerpf(side_z,half.z+0.021+layer*0.5,cheek)
	var back_x: float = q.x*half.x*1.12
	var back_z: float = -half.z-0.019-layer
	var join_y: float = minf(root.y-0.021,bounds.position.y+0.035-0.019*cheek)
	var join := Vector3(center.x+lerpf(side_x,back_x,back),join_y,center.z+lerpf(side_z,back_z,back))
	var start: Vector3 = root+frame.y*Anatomical.ROOT_EDGE
	var upper: Vector3 = start+frame.y*(0.008+0.012*smoothstep(0.0,0.8,frame.y.y))
	upper.x += side*0.018*smoothstep(0.15,0.80,frame.y.y)
	upper.x += 0.022*part_sweep
	var across := Vector3(join.x,maxf(join.y+0.025,root.y+0.010*smoothstep(0.15,0.7,frame.y.y)),join.z)
	# A forward control point lets the heavy front section pass over the
	# brow corner and descend across the cheek in a diagonal arc.
	across.x = lerpf(across.x,center.x+lerpf(half.x*0.80,half.x*1.04,outer),main)+0.020*part_sweep
	across.x -= 0.035*inner_bank
	across.y += 0.019*part_sweep-0.020*inner_bank-0.008*main
	across.z += 0.040*main+0.012*inner_bank
	# The nape is shorter; the sides bow outward before tapering inward.
	var hem_y: float = bounds.position.y-0.049*scale+0.018*back-0.004*main+0.003*sin(q.z*6.0+q.x*4.0)+0.004*outer*(1.0-back)+0.008*part_sweep
	var inward: float = 0.030+0.005*front-0.014*main
	var hem_x: float = join.x-side*inward*(1.0-back)
	if side>0.0 and back<0.5:
		hem_x = maxf(hem_x,center.x+half.x*lerpf(0.94,0.65,back*2.0)+0.010*part_sweep)
	elif side<0.0 and back<0.5:
		hem_x = minf(hem_x,center.x-half.x*lerpf(0.94,0.65,back*2.0))
	var hem := Vector3(hem_x,hem_y,join.z+0.026*back+0.008*tuck-0.006*main)
	var below := join+Vector3(side*0.014*(1.0-back)-0.008*inner_bank,-maxf(0.010,(join.y-hem_y)*0.48),-0.013*back-0.006*main)
	var bend := Vector3(hem.x+side*0.024*(1.0-back),hem_y+0.006,hem.z-0.017*back)
	return _sample(root,frame,start,upper,across,join,below,bend,hem)

static func _sample(root: Vector3, frame: Basis, start: Vector3, upper: Vector3, across: Vector3, join: Vector3, below: Vector3, bend: Vector3, hem: Vector3) -> PackedVector3Array:
	var inverse: Basis = frame.transposed()
	var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*Anatomical.ROOT_EDGE])
	var cap_steps: int = clampi(ceili((start.distance_to(upper)+upper.distance_to(across)+across.distance_to(join))/0.005),8,34)
	var drop_steps: int = clampi(ceili((join.distance_to(below)+below.distance_to(bend)+bend.distance_to(hem))/0.005),6,Set.MAX_POINTS-2-cap_steps)
	for i: int in range(1,cap_steps+1):
		var point: Vector3 = start.bezier_interpolate(upper,across,join,float(i)/float(cap_steps))
		points.append(inverse*(point-root))
	for i: int in range(1,drop_steps+1):
		var point: Vector3 = join.bezier_interpolate(below,bend,hem,float(i)/float(drop_steps))
		points.append(inverse*(point-root))
	return points
