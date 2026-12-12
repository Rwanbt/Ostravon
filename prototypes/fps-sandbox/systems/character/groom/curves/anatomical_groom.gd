extends RefCounted
## Opt-in initial rest style in canonical follicle coordinates.
## The sampled scalp field is a geometric proxy, not a collision solver.
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const CELL_SIZE: float = 0.035
const SUPPORT_RADIUS: float = 0.035
const ROOT_EDGE: float = 0.0025
const DEFAULT_OPTIONS: Dictionary = {
	"seed":31891,"sweep":0.55,"crown_swirl":0.45,"clearance_m":0.003,"front_lift_m":0.010,"hairline_flow":0.0,
	"part_position":0.0,"part_strength":0.0,"part_crown_preserve":0.0
}

static func generate(fitted: Dictionary, ids: Array[int], length: float, profile: int, options: Dictionary = {}) -> Dictionary:
	var settings: Dictionary = _settings(options)
	if settings.is_empty() or ids.is_empty() or not is_finite(length) or length<Set.MIN_LENGTH or length>Set.MAX_LENGTH:
		return {}
	if not _valid_fitted(fitted) or not Set.valid_profile(profile):
		return {}
	var segments: int = clampi(ceili(length/0.008),12,Set.MAX_POINTS-1)
	if profile>0:
		var max_edge: float = NaturalTexture.PERIODS[profile]/NaturalTexture.SAMPLES_PER_PERIOD
		segments = maxi(segments,ceili(length/max_edge))
		var first: float = minf(ROOT_EDGE,length/segments)
		segments = maxi(segments,1+ceili((length-first)/max_edge))
	if segments>=Set.MAX_POINTS:
		return {}
	# Tight curl/coil presets retain their existing field.
	if profile>4:
		settings.part_strength = 0.0
	var field := ScalpField.new(fitted.positions,fitted.normals,settings)
	var result: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		if id<0 or id>=fitted.positions.size() or result.has(id):
			return {}
		var points: PackedVector3Array = _guide(field,fitted.frames[id],id,length,profile,segments,settings)
		if not Set.valid_curve(id,points):
			return {}
		result[id] = points
	return result

static func _settings(options: Dictionary) -> Dictionary:
	var result: Dictionary = DEFAULT_OPTIONS.duplicate()
	for key: Variant in options:
		if not result.has(key):
			return {}
		var value: Variant = options[key]
		if key=="seed":
			if not value is int:
				return {}
		elif not (value is float or value is int) or not is_finite(float(value)):
			return {}
		elif key=="clearance_m":
			if value<0.001 or value>0.012:
				return {}
		elif key=="front_lift_m":
			if value<0.0 or value>0.020:
				return {}
		elif key in ["hairline_flow","part_strength","part_crown_preserve"]:
			if value<0.0 or value>1.0:
				return {}
		elif value<-1.0 or value>1.0:
			return {}
		result[key] = value
	return result

static func _valid_fitted(fitted: Dictionary) -> bool:
	if not fitted.get("positions") is PackedVector3Array or not fitted.get("normals") is PackedVector3Array or not fitted.get("frames") is Array:
		return false
	var count: int = fitted.positions.size()
	if count!=Set.ROOT_COUNT or fitted.normals.size()!=count or fitted.frames.size()!=count:
		return false
	for index: int in count:
		var position: Vector3 = fitted.positions[index]
		var normal: Vector3 = fitted.normals[index]
		if not position.is_finite() or not normal.is_finite() or absf(normal.length_squared()-1.0)>0.001:
			return false
		if not fitted.frames[index] is Basis:
			return false
		var frame: Basis = fitted.frames[index]
		if not frame.is_finite() or absf(frame.determinant()-1.0)>0.001 or frame.y.dot(normal)<0.999:
			return false
		if absf(frame.x.length_squared()-1.0)>0.001 or absf(frame.y.length_squared()-1.0)>0.001 or absf(frame.z.length_squared()-1.0)>0.001:
			return false
		if absf(frame.x.dot(frame.y))>0.001 or absf(frame.x.dot(frame.z))>0.001 or absf(frame.y.dot(frame.z))>0.001:
			return false
	return true

static func _guide(field: ScalpField, frame: Basis, id: int, length: float, profile: int, segments: int, settings: Dictionary) -> PackedVector3Array:
	var root: Vector3 = field.positions[id]
	var inverse: Basis = frame.transposed()
	# Keep float32 accumulation within the document's strict outer bounds.
	var authored_length: float = clampf(length,Set.MIN_LENGTH+0.0000002,Set.MAX_LENGTH-0.0000002)
	var first_edge: float = minf(ROOT_EDGE,authored_length/segments)
	var edge: float = (authored_length-first_edge)/(segments-1)
	var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*first_edge])
	var position: Vector3 = root+frame.y*first_edge
	var axis: Vector3 = field.flow(root,frame.y)
	var side: Vector3 = frame.y.cross(axis).normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(settings.seed)+id
	var phase: float = rng.randf_range(0.0,TAU)
	var arc: float = first_edge
	var clearance: float = float(settings.clearance_m)
	var front_lift: float = float(settings.front_lift_m)*field.front_weight(root,frame.y)
	for index: int in range(1,segments):
		var support: Vector4 = field.support(position)
		var normal := Vector3(support.x,support.y,support.z)
		var influence: float = smoothstep(0.0,0.65,normal.length())
		var active_lift: float = front_lift*(1.0-smoothstep(0.030,0.065,arc))
		var next_axis: Vector3 = _drape_axis(field,position,axis,normal,support.w,influence,arc,clearance,profile,active_lift)
		side = (Quaternion(axis,next_axis)*side).slide(next_axis).normalized()
		if side.length_squared()<0.5:
			side = _side(next_axis)
		axis = next_axis
		var tangent: Vector3 = _texture_tangent(axis,side,profile,arc,length,phase)
		if influence>0.01:
			# Limit inward motion against the sampled local plane; no mesh claim.
			var unit_normal: Vector3 = normal.normalized()
			var minimum: float = clampf((clearance*0.35-support.w)/edge,-0.95,0.75)
			tangent = _outward_limit(tangent,unit_normal,lerpf(-1.0,minimum,influence),axis)
		var step_length: float = edge
		if index==segments-1:
			# Recover float32 polyline rounding on the final edge only.
			var actual: float = 0.0
			for sample: int in range(1,points.size()):
				actual += points[sample].distance_to(points[sample-1])
			step_length = authored_length-actual
		var next_point: Vector3 = points[-1]+(inverse*tangent).normalized()*step_length
		points.append(next_point)
		position = root+frame*next_point
		arc += edge
	return points

static func _drape_axis(field: ScalpField, position: Vector3, previous: Vector3, normal: Vector3, gap: float, influence: float, arc: float, clearance: float, profile: int, front_lift: float) -> Vector3:
	var desired := Vector3.DOWN
	if influence>0.01:
		var unit_normal: Vector3 = normal.normalized()
		var flow: Vector3 = field.flow(position,unit_normal)
		var transported: Vector3 = previous.slide(unit_normal).normalized()
		if transported.length_squared()>0.5 and transported.dot(flow)>-0.1:
			flow = transported.lerp(flow,0.32).normalized()
		var target_gap: float = clearance+float(profile)*0.0007+front_lift
		var lift: float = clampf((target_gap-gap)/0.014,-0.22,0.45+front_lift*35.0)
		lift = lerpf(0.60+front_lift*55.0,lift,smoothstep(0.0,0.014,arc))
		var surface_axis: Vector3 = (flow+unit_normal*lift).normalized()
		desired = Vector3.DOWN.lerp(surface_axis,influence).normalized()
		if desired.length_squared()<0.5:
			desired = surface_axis
	if previous.dot(desired)<-0.95:
		return previous.rotated(_side(previous),PI/4.0).normalized()
	return previous.lerp(desired,0.65).normalized()

static func _texture_tangent(axis: Vector3, side: Vector3, profile: int, arc: float, length: float, phase: float) -> Vector3:
	if profile==0:
		return axis
	var turn: float = TAU*arc/NaturalTexture.PERIODS[profile]+phase
	var envelope: float = smoothstep(ROOT_EDGE,minf(NaturalTexture.PERIODS[profile]*0.5+ROOT_EDGE,length*0.5+ROOT_EDGE),arc)
	var angle: float = deg_to_rad(NaturalTexture.DEVIATIONS[profile])*envelope
	if profile<4:
		return axis.rotated(axis.cross(side).normalized(),angle*sin(turn))
	var radial: Vector3 = side*cos(turn)+axis.cross(side).normalized()*sin(turn)
	return (axis*cos(angle)+radial*sin(angle)).normalized()

static func _outward_limit(tangent: Vector3, normal: Vector3, minimum: float, fallback: Vector3) -> Vector3:
	if tangent.dot(normal)>=minimum:
		return tangent
	var lateral: Vector3 = tangent.slide(normal).normalized()
	if lateral.length_squared()<0.5:
		lateral = fallback.slide(normal).normalized()
	if lateral.length_squared()<0.5:
		lateral = _side(normal)
	return (lateral*sqrt(maxf(0.0,1.0-minimum*minimum))+normal*minimum).normalized()

static func _side(axis: Vector3) -> Vector3:
	return axis.cross(Vector3.RIGHT if absf(axis.x)<0.8 else Vector3.UP).normalized()

class ScalpField:
	var positions: PackedVector3Array
	var normals: PackedVector3Array
	var grid: Dictionary = {}
	var bounds: AABB
	var sweep: float
	var crown_swirl: float
	var hairline_flow: float
	var part_position: float
	var part_strength: float
	var part_crown_preserve: float

	func _init(source: PackedVector3Array, source_normals: PackedVector3Array, settings: Dictionary) -> void:
		positions = source
		normals = source_normals
		sweep = settings.sweep
		crown_swirl = settings.crown_swirl
		hairline_flow = settings.hairline_flow
		part_position = settings.part_position
		part_strength = settings.part_strength
		part_crown_preserve = settings.get("part_crown_preserve",0.0)
		bounds = AABB(positions[0],Vector3.ZERO)
		for id: int in positions.size():
			bounds = bounds.expand(positions[id])
			var cell: Vector3i = _cell(positions[id])
			if not grid.has(cell):
				grid[cell] = PackedInt32Array()
			grid[cell].append(id)

	func _cell(point: Vector3) -> Vector3i:
		return Vector3i((point/CELL_SIZE).floor())

	func front_weight(point: Vector3, normal: Vector3) -> float:
		var z: float = (point.z-bounds.get_center().z)/maxf(bounds.size.z*0.5,0.001)
		return smoothstep(0.25,0.8,z)*smoothstep(0.0,0.35,normal.y)

	func flow(point: Vector3, normal: Vector3) -> Vector3:
		var center: Vector3 = bounds.get_center()
		var x: float = clampf((point.x-center.x)/maxf(bounds.size.x*0.5,0.001),-1.0,1.0)
		var z: float = clampf((point.z-center.z)/maxf(bounds.size.z*0.5,0.001),-1.0,1.0)
		var top: float = smoothstep(0.25,0.85,normal.y)
		var front: float = smoothstep(0.1,0.65,z)
		var lateral: float = x*0.45+sweep*(0.2+top*0.75)
		var swept := Vector3(lateral,-0.55,-0.8)
		# A front-up sweep follows the forehead away from the face.
		swept.y = lerpf(swept.y,0.65,front)
		var fall := Vector3(x*0.16,-1.0,-0.18)
		var desired: Vector3 = fall.lerp(swept,maxf(front,top))
		var crown_offset := Vector3(x-0.15,0.0,z+0.25)
		var swirl: Vector3 = Vector3.UP.cross(crown_offset)
		var crown_weight: float = top*(1.0-smoothstep(0.0,0.85,crown_offset.length()))
		desired += swirl*crown_swirl*crown_weight*1.6
		if hairline_flow>0.0:
			desired = _hairline_direction(desired,x,z,normal)
		if part_strength>0.0:
			desired = _part_direction(desired,x,z,normal)
		var tangent: Vector3 = desired.slide(normal)
		if tangent.length_squared()<0.000001:
			tangent = Vector3(1.0,0.0,-0.5).slide(normal)
		return tangent.normalized() if tangent.length_squared()>0.000001 else normal.cross(Vector3.RIGHT if absf(normal.x)<0.8 else Vector3.UP).normalized()

	## Explicit part: at the part itself the flow is backward, not zero.
	## Smooth signed divergence on the upper scalp; gravity takes over at
	## the sides and nape. Projection by flow() keeps this direction tangent.
	func _part_direction(original: Vector3,x: float,z: float,normal: Vector3) -> Vector3:
		var distance: float = x-part_position
		var lateral: float = signf(distance)*smoothstep(0.0,0.35,absf(distance))
		var upper: float = smoothstep(0.12,0.78,normal.y)
		upper *= smoothstep(-0.95,-0.35,z)
		var across := Vector3(1.45*lateral,-0.15,-0.65)
		var fall := Vector3(0.0,-1.0,-0.12)
		var target: Vector3 = fall.lerp(across,upper)
		# The original sweep and new part are both backward-biased. Blend
		# before tangent projection to avoid switching at a hard seam.
		var strength: float = part_strength
		if part_crown_preserve>0.0:
			# Canonical highest scalp root is near normalized z=0.086;
			# crown swirl is centered at z=-0.25. Preserve the upper
			# vertex while allowing the anterior temples a longer sweep.
			var temple: float = smoothstep(0.45,0.65,absf(x))
			var front_mask: float = smoothstep(lerpf(0.15,-0.20,temple),lerpf(0.60,0.40,temple),z)
			strength *= lerpf(1.0,front_mask,part_crown_preserve)
		return original.lerp(target,strength)

	## Blend a shifted soft part into the frontal and temporal field. Fade
	## through the part and toward the crown/nape, avoiding a sign discontinuity.
	func _hairline_direction(original: Vector3, x: float, z: float, normal: Vector3) -> Vector3:
		var part_distance: float = clampf((x+sweep*0.50)/0.42,-1.0,1.0)
		var region: float = smoothstep(0.10,0.65,z)*smoothstep(-0.15,0.25,normal.y)
		region *= smoothstep(0.05,0.55,absf(part_distance))
		var front: float = smoothstep(0.35,0.80,z)
		var target := Vector3(part_distance*1.4,lerpf(-0.18,0.30,front),-0.18)
		# Lateral projection on a sloped temple can otherwise turn sharply
		# downward. Recover a gentle uphill component within its tangent plane.
		target = target.slide(normal)
		var uphill: Vector3 = Vector3.UP.slide(normal)
		var uphill_squared: float = uphill.length_squared()
		if uphill_squared>0.05:
			var correction: float = maxf(0.0,0.16-target.y)/uphill_squared
			target += uphill*correction*smoothstep(0.05,0.25,uphill_squared)
		return original.lerp(target,hairline_flow*region)

	## xyz: weighted surface normal scaled by support confidence; w: signed
	## local plane gap in metres. Sparse boundary roots fade into free drape.
	func support(point: Vector3) -> Vector4:
		var cell: Vector3i = _cell(point)
		var weighted_normal := Vector3.ZERO
		var weighted_gap: float = 0.0
		var total: float = 0.0
		var nearest: float = SUPPORT_RADIUS
		for x: int in range(-1,2):
			for y: int in range(-1,2):
				for z: int in range(-1,2):
					var bucket: Vector3i = cell+Vector3i(x,y,z)
					if not grid.has(bucket):
						continue
					for id: int in grid[bucket]:
						var delta: Vector3 = point-positions[id]
						var distance: float = delta.length()
						if distance>=SUPPORT_RADIUS:
							continue
						var weight: float = pow(1.0-distance/SUPPORT_RADIUS,4.0)
						weighted_normal += normals[id]*weight
						weighted_gap += delta.dot(normals[id])*weight
						total += weight
						nearest = minf(nearest,distance)
		if total<=0.000001 or weighted_normal.length_squared()<0.000000000001:
			return Vector4.ZERO
		var confidence: float = 1.0-smoothstep(0.012,SUPPORT_RADIUS,nearest)
		var normal: Vector3 = weighted_normal.normalized()*confidence
		return Vector4(normal.x,normal.y,normal.z,weighted_gap/total)
