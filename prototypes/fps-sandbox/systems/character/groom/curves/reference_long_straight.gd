extends RefCounted
## Reference 06. Center-parted straight hair, with separate front and
## posterior drapes that pass around the shoulders. Caller applies Clearance.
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
	var layer: float = 0.005*sin(q.x*9.0+q.z*4.0)+0.008*smoothstep(-0.6,0.85,q.y)
	var lateral: float = smoothstep(0.15,0.9,absf(q.x))
	# Frontal roots feed the inner edge of each curtain, temple and crown
	# roots progressively fill its outer edge. This preserves a broad sheet.
	var bank: float = 1.0-smoothstep(-0.27,0.95,q.z)
	var side_x: float = side*(half.x+0.013+0.012*lateral+layer)
	var side_z: float = half.z*clampf(q.z*0.65+0.24,-0.15,0.85)
	if front:
		side_x = side*(lerpf(half.x*0.93,half.x+0.024,bank)+layer*0.45)
		side_z = half.z*lerpf(1.02,0.64,bank)+0.008
	else:
		var back: float = 1.0-smoothstep(-0.95,-0.27,q.z)
		side_x = lerpf(side_x,q.x*half.x*1.10,back)
		side_z = lerpf(-half.z*0.65,-half.z-0.015-layer,back)
	var join_y: float = minf(root.y-0.025,bounds.position.y+0.062)
	var join := Vector3(center.x+side_x,join_y,center.z+side_z)
	var start: Vector3 = root+frame.y*Anatomical.ROOT_EDGE
	var upper: Vector3 = start+frame.y*(0.012+0.022*smoothstep(0.0,0.8,frame.y.y))
	var across := Vector3(join.x,maxf(join.y+0.025,root.y+0.012*smoothstep(0.15,0.7,frame.y.y)),join.z)
	# Move in front of the chest or behind the back before the shoulder
	# height; the long lower span is nearly vertical with broad layering.
	# Neck is much shallower than the skull; delay the additional forward
	# displacement until chest level to avoid a floating curtain.
	var depth: float = (half.z*0.76+0.021+0.012*bank+layer) if front else (-half.z-0.034-0.008*lateral-layer)
	var lower_x: float = side*(lerpf(half.x*0.98,half.x+0.064,bank)+layer*0.45) if front else side_x*1.22
	var shoulder := Vector3(center.x+lower_x,bounds.position.y-0.10,center.z+depth)
	var hem_depth: float = (0.399+0.045*bank+0.010*lateral+0.010*sin(q.z*6.0+q.x*4.0)) if front else (0.365+0.055*lateral+0.014*cos(q.z*6.0))
	var hem_z: float = center.z+half.z+0.039+0.014*lateral+layer if front else shoulder.z+0.012
	var hem := Vector3(shoulder.x+side*(0.004+0.009*bank if front else 0.013*lateral),bounds.position.y-hem_depth*scale,hem_z)
	var first_control: Vector3 = join+Vector3.DOWN*0.055
	var second_control: Vector3 = shoulder+Vector3.UP*0.050
	return _sample(root,frame,start,upper,across,join,first_control,second_control,shoulder,hem)

static func _sample(root: Vector3, frame: Basis, start: Vector3, upper: Vector3, across: Vector3, join: Vector3, first_control: Vector3, second_control: Vector3, shoulder: Vector3, hem: Vector3) -> PackedVector3Array:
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
	var drop: float = shoulder.y-hem.y
	for i: int in range(1,drop_steps+1):
		var point: Vector3 = shoulder.bezier_interpolate(shoulder+Vector3.DOWN*drop*0.32,hem+Vector3.UP*drop*0.32,hem,float(i)/float(drop_steps))
		points.append(inverse*(point-root))
	return points
