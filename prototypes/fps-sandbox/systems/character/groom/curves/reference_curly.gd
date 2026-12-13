extends RefCounted
## Reference 08: individual compact 3D ringlets. Canonical scalp neighborhoods
## select distinct master axes; fibers converge gradually to a narrow lock.
## No dependence on the wavy generator, material, or strand thickness.
const Generator = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const LOCK_COUNT: int = 256
const KNOTS: int = 64
const ROOT_EDGE: float = 0.0025

static func generate(fitted: Dictionary, ids: Array[int], scale: float = 1.0) -> Dictionary:
	if not is_finite(scale) or scale<0.75 or scale>1.25 or ids.is_empty() or ids.size()>Set.ROOT_COUNT or not Generator._valid_fitted(fitted):
		return {}
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	for p: Vector3 in fitted.positions:
		bounds = bounds.expand(p)
	if not bounds.has_volume():
		return {}
	var anchors: Array[int] = Distribution.select(fitted.positions,LOCK_COUNT)
	var masters: Dictionary = {}
	var result: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		if id<0 or id>=Set.ROOT_COUNT or result.has(id):
			return {}
		var parent: int = lock_parent(fitted,bounds,anchors,id)
		if not masters.has(parent):
			masters[parent] = _master(bounds,fitted.positions[parent],fitted.frames[parent],parent,scale)
		var master: Dictionary = masters[parent]
		var root: Vector3 = fitted.positions[id]
		var frame: Basis = fitted.frames[id]
		var root_delta: Vector3 = root-fitted.positions[parent]
		var normal_delta: Vector3 = frame.y-fitted.normals[parent]
		var inverse: Basis = frame.transposed()
		var curve := PackedVector3Array([Vector3.ZERO,Vector3.UP*ROOT_EDGE])
		for i: int in range(1,KNOTS-1):
			var t: float = float(i)/float(KNOTS-2)
			# Retain a narrow cross-section, taper the actual bundle at the
			# tip. No interpolated macro wave and no flattening into a sheet.
			var gather: float = smoothstep(0.0,0.21,t)
			var residual: float = lerpf(1.0,0.10,gather)*(1.0-0.48*smoothstep(0.80,1.0,t))
			var world: Vector3 = master.points[i]+root_delta*residual
			world += normal_delta*ROOT_EDGE*(1.0-gather)
			curve.append(inverse*(world-root))
		if not Set.valid_curve(id,curve):
			return {}
		result[id] = curve
	return result

static func lock_parent(fitted: Dictionary,bounds: AABB,anchors: Array[int],id: int) -> int:
	var root: Vector3 = fitted.positions[id]
	var region: int = _region(root,bounds)
	var parent: int = id
	var distance: float = INF
	for candidate: int in anchors:
		if _region(fitted.positions[candidate],bounds)!=region or fitted.normals[id].dot(fitted.normals[candidate])<0.55:
			continue
		var d: float = root.distance_squared_to(fitted.positions[candidate])
		if d<distance:
			distance = d
			parent = candidate
	return parent if distance<=0.016*0.016 else id

## Shared lock centerline and its parallel transported helical frame.
## Radius and phase vary per lock, not per fiber. Each distinct centerline
## has its own pitch, staggered phase, and a modest coherent axial tilt.
static func _master(bounds: AABB,root: Vector3,frame: Basis,id: int,scale: float) -> Dictionary:
	var center: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var q: Vector3 = (root-center)/half
	var side: float = -1.0 if q.x<0.0 else 1.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 71357+id*7919
	var radius: float = rng.randf_range(0.0058,0.0092)*scale
	var phase: float = rng.randf_range(0.0,TAU)
	var stagger: float = rng.randf_range(-1.0,1.0)
	var handedness: float = -1.0 if id%3==0 else 1.0
	var fringe: float = smoothstep(0.38,0.76,q.z)*(1.0-smoothstep(0.35,0.73,absf(q.x)))
	var crown: float = smoothstep(0.20,0.92,q.y)*(1.0-fringe)
	var rear: float = smoothstep(0.15,0.85,-q.z)
	var lateral: float = smoothstep(0.20,0.76,absf(q.x))*(1.0-fringe)*(1.0-0.65*rear)
	var front_lane: float = smoothstep(-0.34,0.42,q.z)
	var azimuth := Vector3(q.x,0.0,q.z)
	var radial_extent: float = azimuth.length()
	if radial_extent<0.08:
		azimuth = Vector3(cos(phase),0.0,sin(phase))
	else:
		azimuth /= radial_extent
	# Crown locks end higher on the head; only lower layers reach the jaw.
	# Individual azimuth lanes avoid piling the whole crown into two sheets.
	var extent: float = lerpf(1.31-0.18*rear,clampf(radial_extent+0.52,0.65,1.24),crown)+0.075*stagger
	var y_tip: float = lerpf(bounds.end.y-0.184+0.028*rear,bounds.end.y-0.057,crown)+0.010*stagger
	var target := Vector3(center.x+azimuth.x*(half.x*extent+0.008),y_tip,center.z+azimuth.z*(half.z*extent+0.008))
	# Side layers occupy the temple and cheek lanes, with a rounder upper
	# side and tucked jaw hem instead of a wide, hollow lower curtain.
	var cheek_extent: float = lerpf(1.42,0.95,front_lane)+0.10*stagger
	var side_depth: float = lerpf(0.218,0.125,smoothstep(0.28,0.96,q.y))+0.012*stagger
	var cheek := Vector3(center.x+side*(half.x*cheek_extent+0.008),bounds.end.y-side_depth,center.z+half.z*lerpf(0.24,0.99,front_lane)+0.006*stagger)
	target = target.lerp(cheek,lateral)
	# A swept fringe leaves more forehead exposed on one side while a few
	# compact curls end just above the opposite brow.
	var fringe_depth: float = lerpf(0.048,0.073,smoothstep(-0.42,0.35,q.x))
	target = target.lerp(Vector3(root.x+0.016+0.007*stagger,bounds.end.y-fringe_depth+0.007*stagger,bounds.end.z+0.015),fringe)
	var p0: Vector3 = root+frame.y*ROOT_EDGE
	var p1: Vector3 = root+(frame.y*(0.042+0.007*stagger)+azimuth*0.010+Vector3(side*lerpf(0.018,0.008,front_lane),0.0,0.008)*lateral)*scale
	var p2: Vector3 = target+Vector3.UP*lerpf(0.035,0.020,crown)+azimuth*0.012
	p2.x += side*(lerpf(0.044,0.012,front_lane)+0.006*stagger)*lateral
	p2.z += 0.015*lateral
	p2.x += 0.013*fringe
	# Scale the intermediate control point around its root as well.
	p2 = root+(p2-root)*scale
	target = root+(target-root)*scale
	var turns: float = lerpf(5.10+0.48*stagger,3.90+0.50*stagger,crown)
	turns = lerpf(turns,5.30+0.32*stagger,lateral)
	turns = lerpf(turns,3.85+0.43*stagger,fringe)
	turns = minf(5.65,turns+lerpf(0.55,0.12,fringe))
	var previous_axis: Vector3 = (p1-p0).normalized()
	var radial: Vector3 = Vector3(side,0,0).slide(previous_axis).normalized()
	if radial.length_squared()<0.5:
		radial = Generator._side(previous_axis)
	var points := PackedVector3Array([p0])
	var centers := PackedVector3Array([p0])
	for i: int in range(1,KNOTS-1):
		var t: float = float(i)/float(KNOTS-2)
		var u: float = 1.0-t
		var axis_point: Vector3 = p0*u*u*u+3.0*p1*u*u*t+3.0*p2*u*t*t+target*t*t*t
		var tangent: Vector3 = ((p1-p0)*3.0*u*u+(p2-p1)*6.0*u*t+(target-p2)*3.0*t*t).normalized()
		radial = (Quaternion(previous_axis,tangent)*radial).slide(tangent).normalized()
		if radial.length_squared()<0.5:
			radial = Generator._side(tangent)
		var binormal: Vector3 = tangent.cross(radial).normalized()
		var envelope: float = smoothstep(0.025,0.18,t)*(1.0-0.38*smoothstep(0.86,1.0,t))
		var theta: float = phase+handedness*TAU*turns*t
		var r: float = radius*envelope*(1.0+0.06*sin(TAU*t+phase))
		points.append(axis_point+(radial*cos(theta)+binormal*sin(theta))*r)
		centers.append(axis_point)
		previous_axis = tangent
	return {"points":points,"centers":centers,"radius":radius,"turns":turns,"phase":phase}

static func _region(root: Vector3,bounds: AABB) -> int:
	var q: Vector3 = (root-bounds.get_center())/(bounds.size*0.5)
	if q.z>0.70 and absf(q.x)<0.40:
		return 0 if q.x<0.0 else 1
	return (2 if q.z> -0.32 else 4)+int(q.x>=0.0)
