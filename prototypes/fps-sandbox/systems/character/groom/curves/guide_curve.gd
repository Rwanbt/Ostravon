extends RefCounted
## A guide owns its control polyline and exact rest segment lengths.
## Editing direction does not change length; root and first segment stay pinned.
const EPSILON: float=0.000001
var points: PackedVector3Array
var lengths: PackedFloat32Array

func initialize(source: PackedVector3Array) -> bool:
	if source.size()<4 or source.size()>64:
		return false
	var candidate:=PackedFloat32Array()
	for index: int in source.size():
		if not source[index].is_finite():
			return false
		if index>0:
			var distance: float=source[index].distance_to(source[index-1])
			if distance<EPSILON or distance>1.0:
				return false
			candidate.append(distance)
	points=source.duplicate()
	lengths=candidate
	return true

func arc_length() -> float:
	var total: float=0.0
	for length: float in lengths:
		total+=length
	return total

static func turn_toward(start: Vector3,target: Vector3,max_angle: float) -> Vector3:
	var angle: float=start.angle_to(target)
	if angle<=max_angle or angle<EPSILON:
		return target
	var axis: Vector3=start.cross(target)
	if axis.length_squared()<EPSILON*EPSILON:
		axis=start.cross(Vector3.RIGHT if absf(start.x)<0.8 else Vector3.UP)
	return start.rotated(axis.normalized(),max_angle).normalized()

func comb(direction: Vector3,strength: float,start_fraction: float=0.0,max_turn_degrees: float=55.0) -> bool:
	if points.size()<4 or not direction.is_finite() or direction.length_squared()<EPSILON or not is_finite(strength) or strength<0.0 or strength>1.0 or not is_finite(start_fraction) or start_fraction<0.0 or start_fraction>1.0 or not is_finite(max_turn_degrees) or max_turn_degrees<=0.0 or max_turn_degrees>=180.0:
		return false
	if strength==0.0 or start_fraction==1.0:
		return true
	var source: PackedVector3Array=points.duplicate()
	var previous: Vector3=(points[1]-points[0]).normalized()
	for index: int in range(2,points.size()):
		var fraction: float=float(index)/float(points.size()-1)
		var influence: float=smoothstep(start_fraction,minf(start_fraction+0.25,1.0),fraction)*strength
		var original: Vector3=(source[index]-source[index-1]).normalized()
		var desired: Vector3=turn_toward(original,direction.normalized(),original.angle_to(direction.normalized())*influence)
		var tangent: Vector3=turn_toward(previous,desired,deg_to_rad(max_turn_degrees))
		points[index]=points[index-1]+tangent*lengths[index-1]
		previous=tangent
	return true

static func natural(root: Vector3,normal: Vector3,length: float,segments: int) -> PackedVector3Array:
	var result:=PackedVector3Array()
	if not root.is_finite() or not normal.is_finite() or normal.length_squared()<EPSILON or not is_finite(length) or length<=0.0 or length>1.0 or segments<3 or segments>63:
		return result
	var tangent: Vector3=normal.normalized()
	result.append(root)
	for index: int in range(1,segments+1):
		# An angularly continuous bend from the follicle to the hanging direction;
		# this is an initial guide, not a collision or dynamics solution.
		var phase: float=float(index-1)/float(segments-1)
		var aim: Vector3=turn_toward(normal.normalized(),Vector3.DOWN,normal.normalized().angle_to(Vector3.DOWN)*smoothstep(0.0,0.65,phase))
		tangent=turn_toward(tangent,aim,deg_to_rad(35.0))
		result.append(result[-1]+tangent*(length/segments))
	return result
