extends RefCounted
## Experimental reference 02: short tapered perimeter and a sculpted
## lateral/backward top. Body space +Z is the front, +X viewer-right
## for a front camera. No density change, material or actual fade implied.
const Generator = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const MIN_SCALE: float = 0.75
const MAX_SCALE: float = 1.25
const PART_X: float = 0.49

## Region from the complete fitted canonical scalp, not from selected IDs.
## Normal/height/temple transitions keep a continuous length envelope.
static func _region(bounds: AABB, root: Vector3, normal: Vector3) -> Dictionary:
	var center: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var x: float = clampf((root.x-center.x)/maxf(half.x,0.001),-1.0,1.0)
	var z: float = clampf((root.z-center.z)/maxf(half.z,0.001),-1.0,1.0)
	var height: float = clampf((root.y-bounds.position.y)/maxf(bounds.size.y,0.001),0.0,1.0)
	var front: float = smoothstep(0.10,0.80,z)
	var central: float = 1.0-smoothstep(0.58,0.95,absf(x))
	var top: float = smoothstep(0.04,0.76,normal.y)*smoothstep(0.34,0.77,height)
	top = maxf(top,front*central*smoothstep(0.48,0.74,height))
	var part: float = PART_X-0.04*smoothstep(-0.65,0.80,z)
	var signed_lane: float = 2.0*smoothstep(-0.045,0.045,x-part)-1.0
	var main: float = 1.0-smoothstep(-0.055,0.055,x-part)
	var part_band: float = (1.0-smoothstep(0.012,0.060,absf(x-part)))*smoothstep(-0.50,0.15,z)
	var side_length: float = lerpf(0.012,0.032,smoothstep(0.12,0.72,height))
	# Subtle smooth, spatially correlated variation rather than root RNG.
	var phase: float = 12.0*z+5.0*x+0.6
	var lock: float = sin(phase)
	var top_length: float = clampf(0.065+0.023*front+0.009*main+0.005*lock-0.002*part_band,0.065,0.100)
	var length: float = lerpf(side_length,top_length,top)
	var crown: float = 1.0-smoothstep(-0.72,-0.10,z)
	var top_flow := Vector3(signed_lane*(0.65+0.65*main+0.18*lock),-0.12,-0.83-0.20*lock)
	top_flow = top_flow.lerp(Vector3(0.35*x,-0.15,-1.0),crown*0.85)
	var side_flow := Vector3(0.16*x,-0.83,-0.45)
	var flow: Vector3 = side_flow.lerp(top_flow,top).normalized()
	var lift: float = lerpf(0.0035,0.012+0.012*front+0.008*main+0.004*lock,top)*(1.0-0.56*part_band*top)
	return {"top":top,"length":length,"flow":flow,"lift":lift,"front":front,"lane":signed_lane,"lock":lock,"phase":phase,"crown":crown}

static func generate(fitted: Dictionary, ids: Array[int], scale: float = 1.0) -> Dictionary:
	if not is_finite(scale) or scale<MIN_SCALE or scale>MAX_SCALE or ids.is_empty() or ids.size()>Set.ROOT_COUNT or not Generator._valid_fitted(fitted):
		return {}
	var field := Generator.ScalpField.new(fitted.positions,fitted.normals,Generator.DEFAULT_OPTIONS)
	if not field.bounds.has_volume():
		return {}
	var result: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		if id<0 or id>=Set.ROOT_COUNT or result.has(id):
			return {}
		var region: Dictionary = _region(field.bounds,fitted.positions[id],fitted.normals[id])
		var curve: PackedVector3Array = _curve(field,fitted.frames[id],fitted.positions[id],region,scale)
		if not Set.valid_curve(id,curve):
			return {}
		result[id] = curve
	return result

static func _curve(field: Generator.ScalpField, frame: Basis, root: Vector3, region: Dictionary, scale: float) -> PackedVector3Array:
	var length: float = region.length*scale
	var top: float = region.top
	var segments: int = clampi(ceili(length/0.003),6,Set.MAX_POINTS-1)
	var first: float = minf(0.0025,length/segments)
	var edge: float = (length-first)/float(segments-1)
	var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*first])
	var inverse: Basis = frame.transposed()
	var direction: Vector3 = region.flow
	var previous: Vector3 = frame.y
	var position: Vector3 = root+frame.y*first
	for index: int in range(1,segments):
		var t: float = float(index)/float(segments-1)
		var support: Vector4 = field.support(position)
		var raw_normal := Vector3(support.x,support.y,support.z)
		var confidence: float = smoothstep(0.0,0.65,raw_normal.length())
		var normal: Vector3 = raw_normal.normalized() if confidence>0.01 else frame.y
		var curved: Vector3 = direction.rotated(Vector3.UP,top*(1.0-0.5*region.crown)*0.32*sin(PI*t+region.phase))
		# Once the sweep reaches the side of the crown, turn it back/down
		# around the head instead of allowing an unsupported lateral wing.
		var half_width: float = field.bounds.size.x*0.5
		var lateral: float = (position.x-field.bounds.get_center().x)/half_width
		var wing: float = smoothstep(0.82,1.08,absf(lateral))*smoothstep(0.16,0.58,t)*top
		if curved.x*lateral>0.0:
			curved.x = lerpf(curved.x,-signf(lateral)*0.25,wing)
		curved.z -= wing*0.45
		curved.y -= wing*0.36
		var tangent: Vector3 = curved.slide(normal)
		if tangent.length_squared()<0.000001:
			tangent = previous.slide(normal)
		if tangent.length_squared()<0.000001:
			tangent = Generator._side(normal)
		tangent = tangent.normalized()
		# High front lift then a rounded, settled sweep. A shared spatial
		# envelope produces coherent locks; no independent random phase.
		var arch: float = sin(PI*t)
		var gap_target: float = lerpf(region.lift*scale,0.0025*scale,smoothstep(0.48,0.94,t))
		gap_target += scale*top*arch*(0.004+0.004*sin(TAU*t+region.phase))
		var lift: float = clampf((gap_target-support.w)/0.014,-0.40,0.95)
		lift = lerpf(lerpf(0.20,1.05,top),lift,smoothstep(0.0,0.28,t))
		var supported: Vector3 = (tangent+normal*lift).normalized()
		var free: Vector3 = (curved+Vector3.DOWN*lerpf(0.18,1.10,smoothstep(0.38,1.0,t))).normalized()
		var desired: Vector3 = free.lerp(supported,confidence).normalized()
		if desired.length_squared()<0.5:
			desired = supported
		var next_axis: Vector3 = Guide.turn_toward(previous,desired,deg_to_rad(30.0))
		if confidence>0.01:
			var minimum: float = clampf((0.0008-support.w)/edge,-0.9,0.75)
			next_axis = Generator._outward_limit(next_axis,normal,lerpf(-1.0,minimum,confidence),tangent)
		var step_length: float = edge
		if index==segments-1:
			var actual: float = 0.0
			for j: int in range(1,points.size()):
				actual += points[j].distance_to(points[j-1])
			step_length = length-actual
		points.append(points[-1]+(inverse*next_axis).normalized()*step_length)
		position = root+frame*points[-1]
		previous = next_axis
	return points
