extends RefCounted
## Compact rounded coiled crop. The guide-scale coil is deliberately sampled
## at >=6 knots per 18mm arc period (profile 9), not a microscopic fiber.
## Caller must perform fitted mesh clearance before importing the curves.
const Anatomical = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const PERIOD: float = 0.018
const MIN_SCALE: float = 0.75
const MAX_SCALE: float = 1.25

static func generate(fitted: Dictionary,ids: Array[int],scale: float = 1.0) -> Dictionary:
	if not is_finite(scale) or scale<MIN_SCALE or scale>MAX_SCALE or ids.is_empty() or ids.size()>Set.ROOT_COUNT or not Anatomical._valid_fitted(fitted):
		return {}
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	for point: Vector3 in fitted.positions:
		bounds = bounds.expand(point)
	if minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<0.001:
		return {}
	var result: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		if id<0 or id>=Set.ROOT_COUNT or result.has(id):
			return {}
		var q: Vector3 = (fitted.positions[id]-bounds.get_center())/(bounds.size*0.5)
		var points: PackedVector3Array = _guide(q,fitted.frames[id],id,scale)
		if not Set.valid_curve(id,points):
			return {}
		result[id] = points
	return result

static func _guide(q: Vector3,frame: Basis,id: int,scale: float) -> PackedVector3Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 58291+id*7919
	var variation: float = rng.randf_range(-1.0,1.0)
	var cluster: float = sin(q.x*13.0+q.z*7.0)*cos(q.z*11.0-q.x*3.0)
	# Short perimeter blended into a rounded, longer upper mass. Keep the
	# anterior hairline full, with temples/nape tapering into the perimeter.
	var upper: float = smoothstep(-0.15,0.78,q.y)
	var front: float = smoothstep(0.35,0.8,q.z)*(1.0-smoothstep(0.5,0.9,absf(q.x)))*smoothstep(-0.35,0.25,q.y)
	var fullness: float = maxf(upper,front*0.65)
	var length: float = (lerpf(0.025,0.138,fullness)+0.004*cluster+0.0025*variation)*scale
	# Fixed period, adaptive knot count; 63 edges is a hard document bound.
	var first: float = minf(0.0025,length/4.0)
	var segments: int = maxi(4,1+ceili((length-first)/(PERIOD/6.0)))
	if segments>=Set.MAX_POINTS:
		return PackedVector3Array()
	var edge: float = (length-first)/(segments-1)
	var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*first])
	# Rise along the local outward normal, biased slightly upward on sides.
	# Avoid the long-hair gravity axis which collapses an afro into curtains.
	var axis: Vector3 = (frame.y+Vector3.UP*0.18*fullness).normalized()
	var side: Vector3 = frame.x.slide(axis).normalized()
	var cross_axis: Vector3 = axis.cross(side).normalized()
	var phase: float = rng.randf_range(0.0,TAU)
	var arc: float = first
	for i: int in range(1,segments):
		var theta: float = TAU*(arc-first)/PERIOD+phase
		var envelope: float = smoothstep(0.0,0.008,arc-first+edge*0.5)
		# 67–72 degrees from the axis yields tight ~2.5mm radius coils
		# with 35–40% axial extension, rather than elongated ringlets.
		var angle: float = deg_to_rad(70.0+2.0*cluster)*envelope
		var radial: Vector3 = side*cos(theta)+cross_axis*sin(theta)
		var direction: Vector3 = (axis*cos(angle)+radial*sin(angle)).normalized()
		var step: float = edge
		if i==segments-1:
			var actual: float = 0.0
			for j: int in range(1,points.size()):
				actual += points[j].distance_to(points[j-1])
			step = length-actual
		points.append(points[-1]+(frame.transposed()*direction).normalized()*step)
		arc += edge
	return points
