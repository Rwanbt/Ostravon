extends RefCounted
## Reference 06. Center-parted straight hair, with continuous ear coverage
## and layered shoulder drapes. Caller applies Clearance.
const Anatomical = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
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
	var side: float = -1.0 if q.x<0.0 else 1.0
	# Split behind the ear to keep the front sheets and back sheet from
	# converging through the neck or shoulder.
	var front: bool = q.z> -0.27
	var layer: float = 0.004*sin(q.x*9.0+q.z*4.0)+0.008*smoothstep(-0.6,0.85,q.y)
	var lateral: float = smoothstep(0.15,0.9,absf(q.x))
	# Frontal roots feed the inner edge of each curtain, temple and crown
	# roots progressively fill its outer edge. This preserves a broad sheet.
	var bank: float = 1.0-smoothstep(-0.27,0.95,q.z)
	var side_x: float = side*(half.x+0.009+0.009*lateral+layer)
	var side_z: float = half.z*clampf(q.z*0.65+0.24,-0.15,0.85)
	if front:
		side_x = side*(lerpf(half.x*0.82,half.x+0.019,bank)+layer*0.45)
		side_z = half.z*lerpf(1.02,0.64,bank)+0.008
	else:
		var back: float = 1.0-smoothstep(-0.95,-0.27,q.z)
		side_x = lerpf(side_x,q.x*half.x*1.10,back)
		side_z = lerpf(-half.z*0.65,-half.z-0.015-layer,back)
	# The upper drape must cover the temple before the lengths route
	# around the shoulder. A binary front/rear cap leaves a bare ear
	# lane. Blend scalp depth continuously for lateral roots, while
	# keeping the lower front/back banks and safe hem unchanged.
	var side_bridge: float = smoothstep(0.06,0.42,absf(q.x))*(1.0-smoothstep(0.45,0.90,absf(q.z+0.18)))
	var lane_z: float = lerpf(-half.z-0.014,half.z+0.014,smoothstep(-0.85,0.72,q.z))
	var cap_x: float = lerpf(side_x,side*(half.x+0.021+layer*0.7),side_bridge)
	var cap_z: float = lerpf(side_z,lane_z,side_bridge)
	var join_y: float = minf(root.y-0.018,bounds.position.y-0.020*side_bridge+0.010*(1.0-side_bridge))
	var join := Vector3(center.x+cap_x,join_y,center.z+cap_z)
	var start: Vector3 = root+frame.y*Anatomical.ROOT_EDGE
	var upper: Vector3 = start+frame.y*(0.008+0.011*smoothstep(0.0,0.8,frame.y.y))
	upper.x += side*0.016*smoothstep(0.25,0.80,frame.y.y)
	var across := Vector3(join.x,maxf(join.y+0.025,root.y+0.012*smoothstep(0.15,0.7,frame.y.y)),join.z)
	if front:
		# A continuous diagonal cap leads the face-framing roots forward.
		var face_frame: float = 1.0-bank
		across.x = lerpf(across.x,center.x+side*half.x*0.82,face_frame*0.62)
		across.y -= 0.004*face_frame
		across.z += 0.018*face_frame
	# Neck is narrower than skull. Route around the shoulder from a
	# continuous lateral lane instead of separating the banks at the ear.
	var depth: float = (half.z*0.45+0.014+0.010*bank+layer) if front else (-half.z-0.016-0.006*lateral-layer)
	var lower_x: float = side*(lerpf(half.x*0.90,half.x+0.064,bank)+layer*0.45) if front else side_x*1.22
	var shoulder_x: float = lower_x*lerpf(0.98,0.82,bank) if front else lower_x*0.94
	var shoulder := Vector3(center.x+shoulder_x,bounds.position.y-0.105,center.z+depth)
	var hem_depth: float = (0.394+0.041*bank+0.022*lateral+0.021*sin(q.z*5.0+q.x*4.0)+0.015*q.y) if front else (0.370+0.050*lateral+0.022*cos(q.z*6.0)+0.015*q.y)
	var hem_z: float = center.z+half.z+0.029+0.014*lateral+layer+0.006*sin(q.z*8.0+q.x*5.0) if front else center.z-half.z+0.004-0.012*lateral+layer
	var hem := Vector3(center.x+lower_x+side*(0.006-0.008*bank if front else 0.008*lateral),bounds.position.y-hem_depth*scale,hem_z)
	var neck_bridge: float = side_bridge*(1.0-smoothstep(0.10,0.50,absf(q.z+0.27)))
	var first_control: Vector3 = join+Vector3.DOWN*(0.046+0.044*neck_bridge)
	first_control.x = lerpf(first_control.x,center.x+side*(half.x+0.013+layer),side_bridge*0.55)
	first_control.z = lerpf(first_control.z,center.z+cap_z*0.65,side_bridge*0.65)
	var drop: float = shoulder.y-hem.y
	var flow: float = sin(q.z*7.0+q.x*5.0)*0.007
	var lower_first := shoulder+Vector3(side*(0.006+0.009*bank+flow),-drop*0.32,0.035+0.010*bank+layer if front else -0.012-layer)
	# Frontmost roots near the part shorten during dense transport.
	# Keep their mid-length outside the central chest/face corridor.
	var part_margin: float = smoothstep(0.65,0.95,q.z)*(1.0-smoothstep(0.20,0.55,absf(q.x)))
	lower_first.x += side*0.012*part_margin
	var lower_second := hem+Vector3(side*(-0.014-0.020*bank+flow),drop*0.30,-0.008+0.009*bank if front else -0.012)
	var second_control: Vector3 = shoulder-(lower_first-shoulder).normalized()*0.042
	second_control.z = lerpf(second_control.z,center.z+cap_z*0.65,neck_bridge*0.85)
	return _sample(root,frame,start,upper,across,join,first_control,second_control,shoulder,lower_first,lower_second,hem)

static func _sample(root: Vector3, frame: Basis, start: Vector3, upper: Vector3, across: Vector3, join: Vector3, first_control: Vector3, second_control: Vector3, shoulder: Vector3, lower_first: Vector3, lower_second: Vector3, hem: Vector3) -> PackedVector3Array:
	var inverse: Basis = frame.transposed()
	var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*Anatomical.ROOT_EDGE])
	var cap_steps: int = clampi(ceili((start.distance_to(upper)+upper.distance_to(across)+across.distance_to(join))/0.007),8,23)
	var shoulder_steps: int = 15
	var drop_steps: int = Set.MAX_POINTS-2-cap_steps-shoulder_steps
	for i: int in range(1,cap_steps+1):
		var point: Vector3 = start.bezier_interpolate(upper,across,join,float(i)/float(cap_steps))
		points.append(inverse*(point-root))
	for i: int in range(1,shoulder_steps+1):
		var point: Vector3 = join.bezier_interpolate(first_control,second_control,shoulder,float(i)/float(shoulder_steps))
		points.append(inverse*(point-root))
	for i: int in range(1,drop_steps+1):
		var point: Vector3 = shoulder.bezier_interpolate(lower_first,lower_second,hem,float(i)/float(drop_steps))
		points.append(inverse*(point-root))
	return points
