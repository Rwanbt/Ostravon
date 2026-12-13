extends RefCounted
## Center-parted medium wavy locks: raised roots, broad outward sweep,
## descending S-shaped forelocks and a shorter nape. +Z is anterior.
## Follicle-local authored curves; caller applies AnatomicalClearance.
const Anatomical = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const MIN_SCALE: float = 0.75
const MAX_SCALE: float = 1.25

static func generate(fitted: Dictionary,ids: Array[int],scale: float = 1.0) -> Dictionary:
	if not is_finite(scale) or scale<MIN_SCALE or scale>MAX_SCALE or ids.is_empty() or ids.size()>Set.ROOT_COUNT or not Anatomical._valid_fitted(fitted):
		return {}
	var field := Anatomical.ScalpField.new(fitted.positions,fitted.normals,Anatomical.DEFAULT_OPTIONS)
	if minf(field.bounds.size.x,minf(field.bounds.size.y,field.bounds.size.z))<0.001:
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

static func _guide(field: Anatomical.ScalpField,frame: Basis,id: int,scale: float) -> PackedVector3Array:
	var root: Vector3 = field.positions[id]
	var center: Vector3 = field.bounds.get_center()
	var half: Vector3 = field.bounds.size*0.5
	var q: Vector3 = (root-center)/half
	var rng := RandomNumberGenerator.new()
	rng.seed = 41161+id*7919
	var variation: float = rng.randf_range(-1.0,1.0)
	var cluster: float = sin(q.x*8.0+q.z*4.0)*cos(q.z*6.0-q.x*3.0)
	var upper: float = smoothstep(0.0,0.85,q.y)
	var front: float = smoothstep(-0.35,0.65,q.z)
	var forelock: float = front*smoothstep(-0.45,0.40,q.y)
	var side_layer: float = smoothstep(0.42,0.85,absf(q.x))*smoothstep(-0.72,-0.05,q.y)
	var length: float = (lerpf(0.072,0.158,upper)+0.044*forelock+0.032*side_layer+0.007*cluster+0.003*variation)*scale
	var segments: int = maxi(5,ceili(length/0.0045))
	var first: float = minf(0.0025,length/4.0)
	var edge: float = (length-first)/(segments-1)
	var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*first])
	var inverse: Basis = frame.transposed()
	var previous: Vector3 = frame.y
	var position: Vector3 = root+frame.y*first
	var side: float = -1.0 if q.x<0.0 else 1.0
	var part: float = smoothstep(0.0,0.09,absf(q.x))
	var phase: float = cluster*0.42+variation*0.08
	var anterior: float = front*smoothstep(-0.65,-0.05,q.y)
	var frontal_wave: float = maxf(anterior,forelock*0.94)
	for i: int in range(1,segments):
		var u: float = float(i)/float(segments-1)
		var rise: float = 1.0-smoothstep(0.15,0.41,u)
		var fall: float = smoothstep(0.20,0.48,u)
		var flare: float = smoothstep(0.73,0.99,u)
		# Explicit S tangent envelope in the frontal plane. First arch
		# sideways and up, then bend inward at the temple, then curl out.
		# Position feedback bounds the inward waist outside the eye lane.
		var outward: float = side*(position.x-center.x)/half.x
		var safe_lane: float = lerpf(0.70,0.82,anterior)
		var outer_lane: float = 1.05+0.14*cluster+0.12*side_layer
		var medial: float = 1.0-smoothstep(safe_lane-0.18,safe_lane,outward)
		var crest: float = clampf((outer_lane-outward)*1.55,-0.55,0.85)
		var waist: float = -0.92*sin(PI*smoothstep(0.32,0.78,u)+phase)
		var lateral: float = lerpf(crest,waist,fall)+0.92*flare
		lateral = lerpf(lateral,maxf(lateral,0.94),medial*anterior)
		var vertical: float = lerpf(1.12*rise,-1.0,fall)
		vertical += flare*(1.18+0.24*cluster)*anterior
		vertical = lerpf(vertical,maxf(vertical,0.04),medial*anterior)
		var depth: float = lerpf(-0.40,0.48,front)*rise+0.22*frontal_wave*fall
		depth += 0.35*sin(TAU*u+phase)*frontal_wave-0.35*(1.0-part)*rise
		var heading := Vector3(side*lateral,vertical,depth)
		# The short back follows gravity and turns softly at the nape.
		var rear := Vector3(side*(0.22*sin(TAU*u+phase)+0.30*flare),-1.0+0.88*flare,-0.28*rise+0.32*flare)
		heading = rear.lerp(heading,maxf(frontal_wave,side_layer*0.90))
		# Only near the scalp, project into a lifted tangent. Farther away,
		# retain gravity and the authored wave rather than snapping to roots.
		var support: Vector4 = field.support(position)
		var sampled := Vector3(support.x,support.y,support.z)
		var confidence: float = smoothstep(0.05,0.65,sampled.length())
		var desired: Vector3 = heading.normalized()
		if confidence>0.01:
			var normal: Vector3 = sampled.normalized()
			var tangent: Vector3 = heading.slide(normal)
			if tangent.length_squared()<0.000001:
				tangent = previous.slide(normal)
			if tangent.length_squared()<0.000001:
				tangent = frame.x
			var gap_target: float = lerpf(0.005,0.033,maxf(upper*rise,side_layer*0.75))
			var lift: float = clampf((gap_target-support.w)/0.020,-0.12,0.85)
			var surface_axis: Vector3 = (tangent.normalized()+normal*lift).normalized()
			desired = desired.lerp(surface_axis,confidence).normalized()
			if desired.length_squared()<0.5:
				desired = surface_axis
			var minimum: float = clampf((0.001-support.w)/edge,-0.85,0.65)
			desired = Anatomical._outward_limit(desired,normal,lerpf(-1.0,minimum,confidence),previous)
		var direction: Vector3 = Guide.turn_toward(previous,desired,deg_to_rad(65.0 if i==1 else 28.0))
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
