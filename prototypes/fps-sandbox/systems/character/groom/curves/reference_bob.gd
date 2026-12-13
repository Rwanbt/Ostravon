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
	var front: float = smoothstep(-0.2,0.85,q.z)
	var back: float = 1.0-smoothstep(-0.85,-0.22,q.z)
	var tuck: float = front*float(side<0.0)
	var main: float = front*float(side>0.0)
	# Preserve depth and radial layering instead of mapping every root to
	# a single line. The narrow side sweeps behind the ear; the main side
	# retains an anterior sheet and more volume.
	var layer: float = 0.004*sin(q.x*10.0+q.z*5.0)+0.006*smoothstep(-0.6,0.85,q.y)
	var side_x: float = side*(half.x+0.017+0.009*front+layer)
	var side_z: float = half.z*clampf(q.z*0.68+0.20,-0.55,0.82)-0.055*tuck
	if side>0.0:
		var inner: float = smoothstep(0.15,0.95,q.z)
		side_x = lerpf(half.x+0.027+layer,half.x*1.08+layer*0.3,inner)
		side_z = lerpf(side_z,half.z+0.014,main)
	var back_x: float = q.x*half.x*1.10
	var back_z: float = -half.z-0.014-layer
	var shoulder_x: float = lerpf(side_x,back_x,back)
	var shoulder_z: float = lerpf(side_z,back_z,back)
	var join_y: float = minf(root.y-0.025,bounds.position.y+0.066)
	var join := Vector3(center.x+shoulder_x,join_y,center.z+shoulder_z)
	var start: Vector3 = root+frame.y*Anatomical.ROOT_EDGE
	var upper: Vector3 = start+frame.y*(0.014+0.024*smoothstep(0.0,0.8,frame.y.y))
	var across := Vector3(join.x,maxf(join.y+0.025,root.y+0.014*smoothstep(0.15,0.7,frame.y.y)),join.z)
	# The heavy side travels diagonally over the temple rather than
	# following the tucked side's near-vertical silhouette.
	across.x = lerpf(across.x,lerpf(root.x,join.x,0.72),main)
	across.y -= 0.012*main
	across.z += 0.014*main
	var hem_y: float = bounds.position.y-0.038*scale-0.004*front*float(side>0.0)+0.003*sin(q.z*8.0+q.x*3.0)
	var inward: float = 0.016+0.006*front-0.013*main
	var hem := Vector3(join.x-side*inward*(1.0-back),hem_y,join.z+0.014*back+0.005*tuck)
	var below := join+Vector3.DOWN*maxf(0.010,(join.y-hem_y)*0.45)
	var bend := Vector3(join.x,hem_y+0.008,join.z)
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
