extends RefCounted
## Reference 08: structured ringlet locks, not independent random curls.
## Every canonical follicle keeps its exact root and initial edge; nearby
## follicles progressively follow a shared ringlet centerline. The lock
## guides are authored geometry, not thick rendering cards or larger radii.
const Wavy = preload("res://systems/character/groom/curves/reference_wavy.gd")
const Generator = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const LOCK_COUNT: int = 72

static func generate(fitted: Dictionary, ids: Array[int], scale: float = 1.0) -> Dictionary:
	if not is_finite(scale) or scale<0.75 or scale>1.25 or ids.is_empty() or ids.size()>Set.ROOT_COUNT or not Generator._valid_fitted(fitted):
		return {}
	var anchors: Array[int] = Distribution.select(fitted.positions,LOCK_COUNT)
	var source: Dictionary = Wavy._generate(fitted,ids,scale,true)
	var locks: Dictionary = Wavy._generate(fitted,anchors,scale,true)
	if source.size()!=ids.size() or locks.size()!=anchors.size():
		return {}
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	for p: Vector3 in fitted.positions:
		bounds = bounds.expand(p)
	var result: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		var root: Vector3 = fitted.positions[id]
		var frame: Basis = fitted.frames[id]
		var local: PackedVector3Array = source[id]
		var region: int = _region(root,bounds)
		var parent: int = -1
		var distance: float = INF
		for candidate: int in anchors:
			if _region(fitted.positions[candidate],bounds)!=region or frame.y.dot(fitted.normals[candidate])<0.62:
				continue
			var d: float = root.distance_squared_to(fitted.positions[candidate])
			if d<distance:
				distance = d
				parent = candidate
		if parent<0 or distance>0.030*0.030 or parent==id:
			result[id] = local
			continue
		var lock_root: Vector3 = fitted.positions[parent]
		var lock_frame: Basis = fitted.frames[parent]
		var master: PackedVector3Array = locks[parent]
		var offset: Vector3 = root-lock_root
		var inverse: Basis = frame.transposed()
		var curve := PackedVector3Array([local[0],local[1]])
		for i: int in range(2,local.size()):
			var t: float = float(i-1)/float(local.size()-2)
			# Shared trajectory, residual bundle cross section retained at
			# ~22% of root spacing, relaxing a little toward the free tips.
			# No modification of radius or opaque artificial mass.
			var gather: float = smoothstep(0.06,0.42,t)*0.88
			var lock_offset: Vector3 = offset*lerpf(0.22,0.32,smoothstep(0.75,1.0,t))
			var master_world: Vector3 = lock_root+lock_frame*master[i]+lock_offset
			var own_world: Vector3 = root+frame*local[i]
			curve.append(inverse*(own_world.lerp(master_world,gather)-root))
		if not Set.valid_curve(id,curve):
			return {}
		result[id] = curve
	return result

static func _region(root: Vector3,bounds: AABB) -> int:
	var q: Vector3 = (root-bounds.get_center())/(bounds.size*0.5)
	# Keep front fringe, left/right banks and posterior separate.
	if q.z>0.70 and absf(q.x)<0.40:
		return 0 if q.x<0.0 else 1
	return (2 if q.z> -0.32 else 4)+int(q.x>=0.0)
