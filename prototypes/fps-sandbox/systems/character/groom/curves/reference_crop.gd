extends RefCounted
## Reference crop authoring: anatomical length zones and a forward textured
## top. Body axes: +Z anterior, +Y up. Output is follicle-local rest guides.
## This is a geometric initial style; caller must run AnatomicalClearance.
const Anatomical = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const MIN_SCALE: float = 0.75
const MAX_SCALE: float = 1.25

static func generate(fitted: Dictionary,ids: Array[int],scale: float = 1.0) -> Dictionary:
	if not is_finite(scale) or scale<MIN_SCALE or scale>MAX_SCALE or ids.is_empty() or ids.size()>Set.ROOT_COUNT or not Anatomical._valid_fitted(fitted):
		return {}
	var field := Anatomical.ScalpField.new(fitted.positions,fitted.normals,Anatomical.DEFAULT_OPTIONS)
	if field.bounds.size.x<0.001 or field.bounds.size.y<0.001 or field.bounds.size.z<0.001:
		return {}
	var result: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		if id<0 or id>=Set.ROOT_COUNT or result.has(id):
			return {}
		var points: PackedVector3Array = _guide(field,fitted.frames[id],id,scale)
		if not Set.valid_curve(id,points):
			return {}
		result[id] = points
	return result

## Blend across the upper temples, never assign a hard horizontal cut line.
static func top_weight(q: Vector3,normal: Vector3) -> float:
	var crown: float = smoothstep(-0.02,0.72,normal.y)*smoothstep(-0.02,0.70,q.y)
	# The fringe must originate at the anterior hairline as well as the
	# horizontal crown. Otherwise a disconnected long crest leaves a buzzed
	# forehead strip. Blend out before the temples.
	var frontal: float = smoothstep(0.18,0.68,q.z)*(1.0-smoothstep(0.38,0.98,absf(q.x)))*smoothstep(-0.25,0.30,q.y)
	return maxf(crown,frontal)

static func _guide(field: Anatomical.ScalpField,frame: Basis,id: int,scale: float) -> PackedVector3Array:
	var root: Vector3 = field.positions[id]
	var q: Vector3 = (root-field.bounds.get_center())/(field.bounds.size*0.5)
	var top: float = top_weight(q,frame.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21973+id*7919
	# Broad coherent clusters plus a small independent tip variation.
	var cluster: float = sin(q.x*10.0+q.z*3.1)*cos(q.z*7.0-q.x*2.7)
	var variation: float = rng.randf_range(-1.0,1.0)
	# Low taper, not a shaved upper-side strip.
	var side_length: float = lerpf(0.0065,0.025,smoothstep(-0.88,0.55,q.y))
	side_length *= 1.0+0.07*cluster+0.03*variation
	var top_length: float = 0.055+0.008*cluster+0.0015*variation
	var length: float = lerpf(side_length,top_length,top)*scale
	var segments: int = maxi(4,ceili(length/0.004))
	var first: float = minf(Anatomical.ROOT_EDGE,length/4.0)
	var edge: float = (length-first)/(segments-1)
	var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*first])
	var inverse: Basis = frame.transposed()
	var previous: Vector3 = frame.y
	var position: Vector3 = root+frame.y*first
	var phase: float = rng.randf_range(-0.3,0.3)
	var fan: float = smoothstep(-0.25,0.85,q.z)
	var lock_phase: float = q.x*7.0+q.z*5.0
	var ridge: float = sin(lock_phase)
	for i: int in range(1,segments):
		var u: float = float(i)/float(segments-1)
		var support: Vector4 = field.support(position)
		var sampled := Vector3(support.x,support.y,support.z)
		var confidence: float = smoothstep(0.05,0.65,sampled.length())
		var normal: Vector3 = frame.y
		if confidence>0.0:
			normal = frame.y.lerp(sampled.normalized(),confidence*(1.0-0.35*top)).normalized()
		# Fan from crown into the front, then roll each correlated lock
		# across its neighbors. Do not orient every tip to one diagonal.
		var diagonal: float = lerpf(q.x*0.85,0.42+q.x*0.24,fan)+0.49*cluster+0.42*sin(TAU*u+lock_phase+phase)
		var forward := Vector3(diagonal,-0.12,lerpf(0.48,1.0,fan)+0.17*ridge)
		var fall := Vector3(0.13*q.x,-0.83,0.42+0.18*cluster)
		var heading: Vector3 = fall.lerp(forward,top)
		var tangent: Vector3 = heading.slide(normal)
		if tangent.length_squared()<0.000001:
			tangent = previous.slide(normal)
		if tangent.length_squared()<0.000001:
			tangent = frame.x
		tangent = tangent.normalized()
		var arch: float = sin(PI*u)
		var base_lift: float = lerpf(0.20,0.24+(0.30+0.18*ridge)*arch,top)
		var bend: float = top*(0.26*sin(TAU*u+lock_phase)+0.05*sin(TAU*u+phase))
		# Most locks settle toward the scalp; a minority flick upward.
		var tip_lift: float = top*(-0.40+0.49*cluster+0.08*variation)*smoothstep(0.53,1.0,u)
		var lift: float = clampf(base_lift+bend+tip_lift,-0.33,0.88)
		var desired: Vector3 = (tangent+normal*lift).normalized()
		if confidence>0.01:
			var unit: Vector3 = sampled.normalized()
			var minimum: float = clampf((0.0008-support.w)/edge,-0.8,0.65)
			desired = Anatomical._outward_limit(desired,unit,lerpf(-1.0,minimum,confidence),previous)
		var direction: Vector3 = Guide.turn_toward(previous,desired,deg_to_rad(65.0 if i==1 else 30.0))
		var step: float = edge
		if i==segments-1:
			var actual: float = 0.0
			for j: int in range(1,points.size()):
				actual += points[j].distance_to(points[j-1])
			step = length-actual
		points.append(points[-1]+(inverse*direction).normalized()*step)
		position = root+frame*points[-1]
		previous = direction
	return points
