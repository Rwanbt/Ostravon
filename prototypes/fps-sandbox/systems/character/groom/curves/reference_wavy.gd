extends RefCounted
## Reference 07: shoulder-length layered S-waves. The large-scale
## silhouette is independently authored rather than a texture on a drape.
const Generator = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")

static func generate(fitted: Dictionary, ids: Array[int], scale: float = 1.0) -> Dictionary:
	return _generate(fitted,ids,scale,false)

static func _generate(fitted: Dictionary, ids: Array[int], scale: float, curly: bool) -> Dictionary:
	if not is_finite(scale) or scale<0.75 or scale>1.25 or ids.is_empty() or ids.size()>Set.ROOT_COUNT or not Generator._valid_fitted(fitted):
		return {}
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	for p: Vector3 in fitted.positions:
		bounds = bounds.expand(p)
	if not bounds.has_volume():
		return {}
	var result: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		if id<0 or id>=Set.ROOT_COUNT or result.has(id):
			return {}
		var curve: PackedVector3Array = _curve(bounds,fitted.positions[id],fitted.frames[id],id,scale,curly)
		if not Set.valid_curve(id,curve):
			return {}
		result[id] = curve
	return result

static func _curve(bounds: AABB, root: Vector3, frame: Basis, id: int, scale: float, curly: bool) -> PackedVector3Array:
	var center: Vector3 = bounds.get_center()
	var q: Vector3 = (root-center)/(bounds.size*0.5)
	var side: float = -1.0 if q.x<0.035 else 1.0
	var front: float = smoothstep(-0.55,0.38,q.z)
	var back: float = 1.0-smoothstep(-0.75,-0.15,q.z)
	var high: float = smoothstep(-0.1,0.8,q.y)
	var cluster: float = sin(q.z*11.0+q.x*8.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42081+id*173
	var jitter: float = rng.randf_range(-1.0,1.0)
	# Root lanes cover front, side and posterior separately. Rear strands
	# fall behind the neck; anterior locks stay to the outside of the face.
	var z_tip: float = center.z+lerpf(-0.095,0.135,front)-back*0.015
	var x_tip: float = center.x+side*lerpf(0.085,0.112,front)
	var y_tip: float = bounds.end.y-(0.282+0.022*back-0.038*front*high)
	var fringe: float = 0.0
	if curly:
		y_tip = bounds.end.y-(0.173+0.02*back-0.045*front*high)
		x_tip = center.x+side*lerpf(0.095,0.114,front)
		z_tip = center.z+lerpf(-0.090,0.105,front)-back*0.012
		# Forehead ringlets are a separate short layer. The front-most
		# central roots stay in front of the forehead, instead of all
		# being swept sideways into a visible central part.
		fringe = smoothstep(0.58,0.87,q.z)*(1.0-smoothstep(0.18,0.68,absf(q.x)))
		y_tip = lerpf(y_tip,bounds.end.y-0.105-0.012*cluster,fringe)
		x_tip = lerpf(x_tip,center.x+q.x*0.068+side*0.010,fringe)
		z_tip = lerpf(z_tip,center.z+bounds.size.z*0.5+0.035,fringe)
	y_tip += 0.013*cluster+0.003*jitter
	var target := Vector3(x_tip,y_tip,z_tip)
	target = root+(target-root)*scale
	var outward := Vector3(side,0,lerpf(-0.55,0.12,front)).normalized()
	var lift: float = (0.037 if curly else 0.021)*scale
	var p0: Vector3 = root+frame.y*0.0025
	var p1: Vector3 = root+frame.y*lift+outward*lerpf(0.040 if curly else 0.027,0.005,fringe)*scale
	# Strong lateral escape near the scalp, then descend on the outside
	# of the cheek and shoulder. Inward taper is part of the end envelope.
	var p2: Vector3 = Vector3(center.x+side*lerpf(0.100,0.125,front),lerpf(root.y,target.y,0.58),lerpf(root.z,target.z,0.78))
	p2 = p2.lerp(Vector3(target.x,lerpf(root.y,target.y,0.45),target.z+0.008),fringe)
	p2 = root+(p2-root)*scale
	var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*0.0025])
	var inverse: Basis = frame.transposed()
	var knots: int = 62 if curly else 49
	var phase: float = 1.25*q.z+0.8*sin(q.x*4.0+q.z*3.0)+0.15*jitter
	var previous_axis: Vector3 = (p1-p0).normalized()
	var radial: Vector3 = Vector3(side,0,0).slide(previous_axis).normalized()
	if radial.length_squared()<0.5:
		radial = Generator._side(previous_axis)
	for i: int in range(1,knots):
		var t: float = float(i)/float(knots-1)
		var u: float = 1.0-t
		var position: Vector3 = p0*u*u*u+3.0*p1*u*u*t+3.0*p2*u*t*t+target*t*t*t
		var tangent: Vector3 = ((p1-p0)*3.0*u*u+(p2-p1)*6.0*u*t+(target-p2)*3.0*t*t).normalized()
		radial = (Quaternion(previous_axis,tangent)*radial).slide(tangent).normalized()
		if radial.length_squared()<0.5:
			radial = Generator._side(tangent)
		var binormal: Vector3 = tangent.cross(radial).normalized()
		var envelope: float = smoothstep(0.015,0.22,t)*(1.0-0.25*smoothstep(0.85,1.0,t))
		if curly:
			# Defined ringlets: parallel-transported radial frame, multiple
			# coherent turns and subtle phase/size variation between locks.
			var turn: float = TAU*lerpf(2.4+0.6*high,1.8,fringe)*t+phase*2.7
			var amplitude: float = (0.016+0.003*cluster+0.001*jitter)*envelope*scale
			position += (radial*cos(turn)+binormal*sin(turn))*amplitude
		else:
			var turn: float = TAU*(1.65+0.35*high)*t+phase
			var amplitude: float = (0.020+0.005*cluster)*envelope*scale
			# Keep the S visibly in the frontal plane, with depth also
			# varying. The planar wave is not a helical texture.
			var lateral: Vector3 = Vector3(side,0,0).slide(tangent).normalized()
			if lateral.length_squared()<0.5:
				lateral = radial
			position += lateral*sin(turn)*amplitude+Vector3(0,0,sin(turn+0.7)*amplitude*0.4)
		points.append(inverse*(position-root))
		previous_axis = tangent
	return points
