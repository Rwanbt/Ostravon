extends RefCounted
## Reference 07: shoulder-length layered S-waves. The large-scale
## silhouette is independently authored rather than a texture on a drape.
const Generator = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")

static func generate(fitted: Dictionary, ids: Array[int], scale: float = 1.0) -> Dictionary:
	if not is_finite(scale) or scale<0.75 or scale>1.25 or ids.is_empty() or ids.size()>Set.ROOT_COUNT or not Generator._valid_fitted(fitted):
		return {}
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	for point: Vector3 in fitted.positions:
		bounds = bounds.expand(point)
	if not bounds.has_volume():
		return {}
	# Stable groups independent of requested subset. A guide's lock has
	# spatially coherent shape, but maintains a small separate cross section.
	var anchors: Array[int] = Distribution.select(fitted.positions,160)
	var locks: Dictionary = {}
	for id: int in anchors:
		locks[id] = _wave_path(bounds,fitted.positions[id],fitted.frames[id],id,scale)
	var result: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		if id<0 or id>=Set.ROOT_COUNT or result.has(id):
			return {}
		var root: Vector3 = fitted.positions[id]
		var frame: Basis = fitted.frames[id]
		var own: PackedVector3Array = _wave_path(bounds,root,frame,id,scale)
		var parent: int = -1
		var distance: float = 0.024*0.024
		for candidate: int in anchors:
			if _wave_bank(bounds,root)!=_wave_bank(bounds,fitted.positions[candidate]) or frame.y.dot(fitted.frames[candidate].y)<0.70:
				continue
			var d: float = root.distance_squared_to(fitted.positions[candidate])
			if d<distance:
				parent = candidate
				distance = d
		var inverse: Basis = frame.transposed()
		var curve := PackedVector3Array([Vector3.ZERO,Vector3.UP*0.0025])
		for i: int in range(2,own.size()):
			var point: Vector3 = own[i]
			if parent>=0 and parent!=id:
				var t: float = float(i-1)/float(own.size()-2)
				var offset: Vector3 = root-fitted.positions[parent]
				var lock: PackedVector3Array = locks[parent]
				var gather: float = smoothstep(0.18,0.65,t)*0.83
				point = point.lerp(lock[i]+offset*lerpf(0.26,0.48,smoothstep(0.82,1.0,t)),gather)
			curve.append(inverse*(point-root))
		if not Set.valid_curve(id,curve):
			return {}
		result[id] = curve
	return result

static func _wave_bank(bounds: AABB,root: Vector3) -> int:
	var q: Vector3 = (root-bounds.get_center())/(bounds.size*0.5)
	return (0 if q.z> -0.22 else 2)+int(q.x>=0.025)

static func _wave_path(bounds: AABB,root: Vector3,frame: Basis,id: int,scale: float) -> PackedVector3Array:
	var center: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var q: Vector3 = (root-center)/half
	var side: float = -1.0 if q.x<0.025 else 1.0
	var front: bool = q.z> -0.22
	var bank: float = 1.0-smoothstep(-0.22,0.94,q.z)
	var depth: float = smoothstep(0.0,0.85,q.y)
	var lane: float = sin(q.z*9.2+q.x*5.7)
	var phase: float = 1.25*sin(q.z*7.5+q.x*10.0)+0.75*lane+0.38*side+0.28*sin(id*2.399963)
	var wave_start: float = lerpf(0.13,0.25,0.5+0.5*sin(q.z*8.0-q.x*6.0))
	var side_x: float = lerpf(half.x*0.87,half.x+0.021,bank) if front else absf(q.x)*half.x*1.10+0.016
	var front_z: float = half.z+0.010+0.010*bank if front else -half.z-0.017
	# Layers: anterior locks sweep near cheek then settle into front
	# shoulder banks; rear layers curve separately behind the neck.
	var hem_x: float = lerpf(half.x*0.91,half.x+0.035,bank) if front else side_x*1.12
	var hem_y: float = bounds.end.y-(0.291-0.063*depth+0.022*lane)
	var hem_z: float = center.z+front_z+(0.006 if front else -0.016)
	# Fill the side/ear lane before directing the lower waves to either
	# side of the shoulder. Do not send all lateral roots immediately
	# forward or backward; that produced a visible shaved-looking gap.
	var bridge: float = smoothstep(0.15,0.58,absf(q.x))*(1.0-smoothstep(0.30,0.88,absf(q.z+0.22)))
	var lane_z: float = lerpf(-half.z-0.014,half.z+0.010,smoothstep(-0.75,0.30,q.z))
	var cap_z: float = lerpf(front_z,lane_z,bridge)
	# Intermediate lateral locks descend over the ear before spreading at the shoulder.
	var shoulder_bridge: float = bridge*(1.0-smoothstep(0.15,0.50,absf(q.z+0.22)))
	hem_z = lerpf(hem_z,center.z+lane_z+0.022,shoulder_bridge*0.82)
	var cap_x: float = lerpf(side_x,half.x+0.028,bridge)
	hem_x = lerpf(hem_x,half.x+0.044,shoulder_bridge)
	var start: Vector3 = root+frame.y*0.0025
	var lift: Vector3 = root+frame.y*(0.020+0.009*depth)+Vector3(side*0.013,0,0)
	var cap: Vector3 = Vector3(center.x+side*(cap_x+0.009),maxf(root.y-0.025,bounds.end.y-0.065),center.z+cap_z)
	var cheek: Vector3 = Vector3(center.x+side*(cap_x+0.009),bounds.end.y-0.115,center.z+cap_z)
	var end: Vector3 = Vector3(center.x+side*hem_x,hem_y,hem_z)
	lift = root+(lift-root)*scale
	cap = root+(cap-root)*scale
	cheek = root+(cheek-root)*scale
	end = root+(end-root)*scale
	# Cap and lower drape have distinct longitudinal tangents. Use a
	# continuous two-piece cubic; a wave starts while leaving the crown
	# and relaxes at the ends. Large front-facing S curves have depth,
	# not just planar offsets.
	var join_tangent: Vector3 = Vector3(side*0.005,-0.038,-0.003 if front else -0.004)*scale
	var control2: Vector3 = cheek-join_tangent
	var low_control: Vector3 = cheek+join_tangent*1.35
	var low_end_control: Vector3 = end+Vector3.UP*0.047*scale
	var result := PackedVector3Array([root,start])
	const SEGMENTS: int = 60
	for i: int in range(1,SEGMENTS+1):
		var t: float = float(i)/SEGMENTS
		var position: Vector3
		if t<0.42:
			# Cap control follows the main side part rather than uniform radial lift.
			position = start.bezier_interpolate(lift,cap.lerp(control2,0.45),cheek,t/0.42)
		else:
			position = cheek.bezier_interpolate(low_control,low_end_control,end,(t-0.42)/0.58)
		var wave_t: float = maxf(0.0,(t-wave_start)/(1.0-wave_start))
		var envelope: float = smoothstep(0.0,0.30,wave_t)*(1.0-0.52*smoothstep(0.80,1.0,wave_t))
		var turn: float = TAU*(1.55+0.32*depth+0.13*lane)*wave_t+phase
		var amplitude: float = (0.016+0.005*lane)*envelope*scale
		var wave_x: float = sin(turn)*amplitude
		if front and t>0.20:
			# Preserve the cheek/eye opening as the inner forelock swings
			# inward. Limit only the inward displacement, not the whole S.
			var room: float = maxf(0.0,side*(position.x-center.x)-half.x*0.82)
			wave_x = maxf(wave_x,-room)
		position.x += side*wave_x
		position.z += sin(turn+0.85)*amplitude*0.78
		result.append(position)
	return result
