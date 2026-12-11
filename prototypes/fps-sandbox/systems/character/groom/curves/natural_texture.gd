extends RefCounted
## Guide-scale texture, not a microscopic fibre model. Period is measured along
## arc length in metres; the deviation is a tangent angle, not a world offset.
## Coils require sufficient samples; never silently alias a long tight curl.
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const NAMES: Array[String] = ["1", "2A", "2B", "2C", "3A", "3B", "3C", "4A", "4B", "4C"]
const PERIODS: Array[float] = [1.0, 0.11, 0.085, 0.065, 0.065, 0.048, 0.036, 0.029, 0.023, 0.018]
const DEVIATIONS: Array[float] = [0.0, 12.0, 24.0, 40.0, 58.0, 68.0, 76.0, 81.0, 85.0, 87.0]
const SAMPLES_PER_PERIOD: float = 6.0

static func generate(length: float, texture: int, hanging: Vector3, seed: int) -> PackedVector3Array:
	if not is_finite(length) or length < 0.001 or length > 1.0 or texture < 0 or texture >= NAMES.size() or not hanging.is_finite() or hanging.length_squared() < 0.000001:
		return PackedVector3Array()
	var segments: int = clampi(ceili(length/0.008), 12, 63)
	if texture > 0:
		segments = maxi(segments, ceili(length/PERIODS[texture]*SAMPLES_PER_PERIOD))
		if segments > 63:
			return PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var phase: float = rng.randf_range(0.0, TAU)
	var result := PackedVector3Array([Vector3.ZERO])
	var axis: Vector3 = Vector3.UP
	var side: Vector3 = Vector3.RIGHT
	var edge: float = length/segments
	for i: int in segments:
		var s: float = i*edge
		var progress: float = float(i)/float(segments-1)
		var aim: Vector3 = Guide.turn_toward(Vector3.UP, hanging.normalized(), Vector3.UP.angle_to(hanging.normalized())*smoothstep(0.0, 0.65, progress))
		var next_axis: Vector3 = Guide.turn_toward(axis, aim, deg_to_rad(20.0))
		side = (Quaternion(axis, next_axis)*side).slide(next_axis).normalized()
		axis = next_axis
		var tangent: Vector3 = axis
		if texture > 0:
			var turn: float = TAU*s/PERIODS[texture]+phase
			var envelope: float = smoothstep(0.0, minf(PERIODS[texture]*0.5, length*0.35), s)
			var angle: float = deg_to_rad(DEVIATIONS[texture])*envelope
			if texture < 4:
				tangent = axis.rotated(axis.cross(side).normalized(), angle*sin(turn))
			else:
				var radial: Vector3 = side*cos(turn)+axis.cross(side).normalized()*sin(turn)
				tangent = (axis*cos(angle)+radial*sin(angle)).normalized()
		result.append(result[-1]+tangent*edge)
	return result
