extends RefCounted
## Guide-scale texture editing, not a physical fibre model. Retexturing
## keeps the authored follicle and first edge, and integrates unit tangents
## over the same arc length. Free edges may be split, never decimated.
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
const MAX_STEP: float = 0.008
const CURL_SAMPLES: float = 8.0


## Empty means invalid input or insufficient capacity for the requested
## texture. Zero strength returns an exact copy, even for long tight coils.
## The source profile is needed to estimate the macro flow of existing curls.
static func retexture(source: PackedVector3Array, target_profile: int, strength: float, seed: int, source_profile: int = 0) -> PackedVector3Array:
	if not Set.valid_curve(0,source) or not Set.valid_profile(target_profile) or not Set.valid_profile(source_profile) or not is_finite(strength) or strength<0.0 or strength>1.0:
		return PackedVector3Array()
	if strength==0.0:
		return source.duplicate()
	var sampled: PackedVector3Array = _subdivide(source,target_profile)
	if sampled.is_empty():
		return sampled
	var arc := PackedFloat64Array([0.0])
	for index: int in range(1,sampled.size()):
		arc.append(arc[-1]+sampled[index].distance_to(sampled[index-1]))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var phase: float = rng.randf_range(0.0,TAU)
	var result := PackedVector3Array([source[0],source[1]])
	var axis: Vector3 = (source[1]-source[0]).normalized()
	var side: Vector3 = Vector3.RIGHT.slide(axis).normalized()
	if side.length_squared()<0.5:
		side = Vector3.FORWARD.slide(axis).normalized()
	for index: int in range(2,sampled.size()):
		var edge: float = arc[index]-arc[index-1]
		var midpoint: float = (arc[index]+arc[index-1])*0.5
		var original: Vector3 = (sampled[index]-sampled[index-1]).normalized()
		var flow: Vector3 = _macro_flow(sampled,arc,midpoint,source_profile,original)
		side = _transport_side(axis,flow,side)
		axis = flow
		var goal: Vector3 = _target_tangent(axis,side,midpoint-arc[1],arc[-1]-arc[1],target_profile,phase)
		# Use a distance-based ramp so a fixed pin never joins a full curl
		# abruptly; a partial brush strength interpolates angularly.
		var ramp: float = minf(0.025,(arc[-1]-arc[1])*0.3)
		var amount: float = strength*smoothstep(0.0,maxf(ramp,Guide.EPSILON),midpoint-arc[1])
		var direction: Vector3 = Guide.turn_toward(original,goal,original.angle_to(goal)*amount)
		result.append(result[-1]+direction.normalized()*edge)
	return result if Set.valid_curve(0,result) else PackedVector3Array()


## Report explicit failure instead of reducing the target's sampling rate.
## The pinned first edge is intentionally outside the texture domain.
static func _subdivide(source: PackedVector3Array, profile: int) -> PackedVector3Array:
	if profile==0:
		return source.duplicate()
	var step: float = minf(MAX_STEP,NaturalTexture.PERIODS[profile]/CURL_SAMPLES)
	var result := PackedVector3Array([source[0],source[1]])
	for index: int in range(2,source.size()):
		var length: float = source[index-1].distance_to(source[index])
		var pieces: int = maxi(1,ceili(length/step-0.00001))
		if result.size()+pieces>Set.MAX_POINTS:
			return PackedVector3Array()
		for piece: int in range(1,pieces+1):
			result.append(source[index-1].lerp(source[index],float(piece)/pieces))
	return result


## A complete source-period chord cancels periodic tangent variation on a
## straight axis. At the ends shift the window rather than shrink it, so
## existing curls are not retained just because the brush reaches a tip.
static func _macro_flow(points: PackedVector3Array, arc: PackedFloat64Array, midpoint: float, profile: int, fallback: Vector3) -> Vector3:
	if profile==0:
		return fallback
	var width: float = minf(NaturalTexture.PERIODS[profile],arc[-1]-arc[1])
	var start: float = clampf(midpoint-width*0.5,arc[1],arc[-1]-width)
	var chord: Vector3 = _point_at(points,arc,start+width)-_point_at(points,arc,start)
	return chord.normalized() if chord.length_squared()>0.000000000001 else fallback


static func _point_at(points: PackedVector3Array, arc: PackedFloat64Array, distance: float) -> Vector3:
	for index: int in range(2,arc.size()):
		if distance<=arc[index]:
			return points[index-1].lerp(points[index],clampf((distance-arc[index-1])/(arc[index]-arc[index-1]),0.0,1.0))
	return points[-1]


static func _transport_side(previous: Vector3, next: Vector3, side: Vector3) -> Vector3:
	if previous.dot(next)<-0.9999:
		# Antiparallel tangents have no unique minimal rotation. Preserve a
		# stable transverse direction instead of normalizing a zero cross.
		return side.slide(next).normalized()
	var rotated: Vector3 = (Quaternion(previous,next)*side).slide(next).normalized()
	if rotated.length_squared()<0.5:
		return next.cross(Vector3.RIGHT if absf(next.x)<0.8 else Vector3.UP).normalized()
	return rotated


static func _target_tangent(axis: Vector3, side: Vector3, arc: float, available: float, profile: int, phase: float) -> Vector3:
	if profile==0:
		return axis
	var period: float = NaturalTexture.PERIODS[profile]
	var envelope: float = smoothstep(0.0,maxf(Guide.EPSILON,minf(period*0.5,available*0.35)),arc)
	var angle: float = deg_to_rad(NaturalTexture.DEVIATIONS[profile])*envelope
	var turn: float = TAU*arc/period+phase
	var perpendicular: Vector3 = axis.cross(side).normalized()
	if profile<4:
		return axis.rotated(perpendicular,angle*sin(turn))
	return (axis*cos(angle)+(side*cos(turn)+perpendicular*sin(turn))*sin(angle)).normalized()
