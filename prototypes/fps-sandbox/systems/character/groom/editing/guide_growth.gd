extends RefCounted
## Extend an authored polyline without moving its existing samples. Textured
## tips use a continuation of the profile's periodic tangent, aligned to the
## authored tip. This is a geometric approximation, not a fibre simulation.
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
const Edit = preload("res://systems/character/groom/editing/guide_edit_session.gd")
const MAX_STEP: float = 0.008
const CURL_SAMPLES: float = 8.0

static func extend(source: PackedVector3Array, target: float, profile: int, seed: int) -> PackedVector3Array:
	var guide := Guide.new()
	if not guide.initialize(source) or not Set.valid_curve(0,source) or not is_finite(target) or profile<0 or profile>=NaturalTexture.NAMES.size():
		return PackedVector3Array()
	var original: float = guide.arc_length()
	if target<original-0.000001:
		return PackedVector3Array()
	target = minf(target,Set.MAX_LENGTH)
	if target-original<Guide.EPSILON:
		return source.duplicate()
	if profile==0:
		return Edit.resize_length(source,target)
	var slots: int = Set.MAX_POINTS-source.size()
	if slots<=0:
		return source.duplicate()
	var period: float = NaturalTexture.PERIODS[profile]
	var sample_step: float = minf(MAX_STEP,period/CURL_SAMPLES)
	var amount: float = minf(target-original,slots*sample_step)
	if amount<Guide.EPSILON:
		return source.duplicate()
	var count: int = clampi(ceili(amount/sample_step),1,slots)
	var edge: float = amount/count
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var phase: float = rng.randf_range(0.0,TAU)+TAU*original/period
	var tip: Vector3 = (source[-1]-source[-2]).normalized()
	var reference: Vector3 = _tangent(profile,phase)
	var rotation := Quaternion(reference,tip)
	# If the old tip has a measurable curvature, align the periodic plane
	# to that curvature instead of choosing an arbitrary roll around the tip.
	var previous: Vector3 = (source[-2]-source[-3]).normalized()
	var old_bend: Vector3 = (tip-previous).slide(tip)
	var next_bend: Vector3 = (rotation*_tangent(profile,phase+0.01)-tip).slide(tip)
	if old_bend.length_squared()>0.00000001 and next_bend.length_squared()>0.00000001:
		var twist: float = next_bend.normalized().signed_angle_to(old_bend.normalized(),tip)
		rotation = Quaternion(tip,twist)*rotation
	var result: PackedVector3Array = source.duplicate()
	for index: int in count:
		var turn: float = phase+TAU*(index+0.5)*edge/period
		var direction: Vector3 = (rotation*_tangent(profile,turn)).normalized()
		result.append(result[-1]+direction*edge)
	return result if Set.valid_curve(0,result) else PackedVector3Array()

static func _tangent(profile: int, phase: float) -> Vector3:
	var deviation: float = deg_to_rad(NaturalTexture.DEVIATIONS[profile])
	if profile<4:
		return Vector3.UP.rotated(Vector3.FORWARD,deviation*sin(phase))
	return (Vector3.UP*cos(deviation)+(Vector3.RIGHT*cos(phase)+Vector3.FORWARD*sin(phase))*sin(deviation)).normalized()
