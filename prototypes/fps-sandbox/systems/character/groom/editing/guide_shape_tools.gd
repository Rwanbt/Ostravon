extends RefCounted
## Local shape edits in follicle coordinates. Neither tool modifies the
## pinned edge or any rest length; the original samples remain the topology.
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const MAX_LIFT: float = PI / 3.0
const MIN_LIFT_RAMP: float = 0.025

static func smooth(source: PackedVector3Array, strength: float, center: float, radius: float = 0.35) -> PackedVector3Array:
	var guide := Guide.new()
	if not _valid(source, guide, strength) or not is_finite(center) or center<0.0 or center>1.0 or not is_finite(radius) or radius<=0.0:
		return PackedVector3Array()
	if strength==0.0:
		return source.duplicate()
	var tangents: PackedVector3Array = _tangents(source)
	var result := PackedVector3Array([source[0],source[1]])
	var arc: float = guide.lengths[0]
	var total: float = guide.arc_length()
	for index: int in range(1,tangents.size()):
		var fraction: float = (arc+guide.lengths[index]*0.5)/total
		var amount: float = strength*(1.0-smoothstep(0.0,radius,absf(fraction-center)))
		var original: Vector3 = tangents[index]
		var average: Vector3 = tangents[index-1]+original*2.0+tangents[mini(index+1,tangents.size()-1)]
		var desired: Vector3 = average.normalized() if average.length_squared()>0.000001 else original
		var direction: Vector3 = Guide.turn_toward(original,desired,original.angle_to(desired)*amount)
		result.append(result[-1]+direction*guide.lengths[index])
		arc += guide.lengths[index]
	return result if Set.valid_curve(0,result) else PackedVector3Array()

## Lift the near-root flow and transport the distal shape by a common rotation.
## Using a rotation instead of outward point offsets retains authored curls.
static func volume(source: PackedVector3Array, strength: float, increase: bool = true) -> PackedVector3Array:
	var guide := Guide.new()
	if not _valid(source,guide,strength):
		return PackedVector3Array()
	if strength==0.0:
		return source.duplicate()
	var total: float = guide.arc_length()
	var ramp: float = minf(total,maxf(MIN_LIFT_RAMP,total*0.35))
	var flow: Vector3 = Vector3.ZERO
	var arc: float = guide.lengths[0]
	var tangents: PackedVector3Array = _tangents(source)
	for index: int in range(1,tangents.size()):
		var weight: float = minf(guide.lengths[index],maxf(0.0,ramp-arc))
		flow += tangents[index]*weight
		arc += guide.lengths[index]
		if arc>=ramp:
			break
	if flow.length_squared()<0.000000000001:
		flow = tangents[1]
	flow = flow.normalized()
	# "Flatten" means tangent to skin, never toward the follicle interior.
	var goal: Vector3 = Vector3.UP
	if not increase:
		goal = flow.slide(Vector3.UP).normalized()
		if goal.length_squared()<0.5:
			for index: int in range(tangents.size()-1,0,-1):
				goal = tangents[index].slide(Vector3.UP).normalized()
				if goal.length_squared()>0.5:
					break
		if goal.length_squared()<0.5:
			goal = Vector3.RIGHT
	var axis: Vector3 = flow.cross(goal)
	if axis.length_squared()<0.00000001:
		# A purely vertical strand has no unique lateral collapse direction.
		if flow.dot(goal)>0.0:
			return source.duplicate()
		axis = flow.cross(Vector3.RIGHT)
	axis = axis.normalized()
	var angle: float = minf(MAX_LIFT,flow.angle_to(goal))*strength
	var result := PackedVector3Array([source[0],source[1]])
	arc = guide.lengths[0]
	for index: int in range(1,tangents.size()):
		var fraction: float = clampf((arc+guide.lengths[index]*0.5-guide.lengths[0])/maxf(ramp-guide.lengths[0],Guide.EPSILON),0.0,1.0)
		var direction: Vector3 = tangents[index].rotated(axis,angle*smoothstep(0.0,1.0,fraction))
		result.append(result[-1]+direction*guide.lengths[index])
		arc += guide.lengths[index]
	return result if Set.valid_curve(0,result) else PackedVector3Array()

static func _valid(source: PackedVector3Array, guide: Guide, strength: float) -> bool:
	return is_finite(strength) and strength>=0.0 and strength<=1.0 and Set.valid_curve(0,source) and guide.initialize(source)

static func _tangents(source: PackedVector3Array) -> PackedVector3Array:
	var tangents := PackedVector3Array()
	for index: int in range(1,source.size()):
		tangents.append((source[index]-source[index-1]).normalized())
	return tangents
