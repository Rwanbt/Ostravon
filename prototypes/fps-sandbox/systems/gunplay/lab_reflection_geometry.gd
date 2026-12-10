class_name LabReflectionGeometry
extends RefCounted
## First-order specular and sampled scattered geometry. Candidate planes are sampled locally;
## both finite-surface legs must be visible. No audio playback or global state.

const SOUND_SPEED := 343.0
const EPSILON := 0.02
const HIT_TOLERANCE := 0.06
const WORLD_MASK := 1
const MAX_QUERIES := 24
const MIN_SCATTER_SEPARATION := 0.3
const DIRECTIONS: Array[Vector3] = [
	Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN,
	Vector3.FORWARD, Vector3.BACK,
]


static func mirror_point(source: Vector3, listener: Vector3,
		plane_point: Vector3, normal: Vector3) -> Dictionary:
	if normal.length_squared() < 0.99:
		return {}
	var n := normal.normalized()
	var source_side := (source - plane_point).dot(n)
	var listener_side := (listener - plane_point).dot(n)
	if source_side <= EPSILON or listener_side <= EPSILON:
		return {}
	var image := source - 2.0 * source_side * n
	var direction := image - listener
	var denominator := direction.dot(n)
	if absf(denominator) < 0.000001:
		return {}
	var t := -listener_side / denominator
	if t <= 0.0 or t >= 1.0:
		return {}
	var point := listener + direction * t
	var length := source.distance_to(point) + listener.distance_to(point)
	var direct := source.distance_to(listener)
	return {"point": point, "length_m": length, "arrival_s": length / SOUND_SPEED,
		"extra_delay_s": maxf(0.0, length - direct) / SOUND_SPEED}


## Six discovery rays, up to two specular validations and one scattered
## validation each. One sampled patch per plane; this is not exhaustive.
static func find_paths(space: PhysicsDirectSpaceState3D, source: Vector3,
		listener: Vector3, search_radius: float, excluded: Array[RID] = [],
		material_response: bool = false, cache: LabAcousticRayCache = null) -> Dictionary:
	var paths: Array[Dictionary] = []
	var planes: Array[Dictionary] = []
	var queries := 0
	if search_radius <= EPSILON or source.distance_to(listener) <= EPSILON:
		return {"paths": paths, "queries": queries}
	for direction in DIRECTIONS:
		var candidate := _ray(space, listener, listener + direction * search_radius, excluded, cache)
		queries += 1
		if candidate.is_empty() or candidate.collider is CharacterBody3D or candidate.normal.is_zero_approx():
			continue
		if material_response:
			var seen := false
			for plane in planes:
				if plane.rid == candidate.rid and plane.normal.dot(candidate.normal) > 0.98 \
						and absf((candidate.position - plane.position).dot(plane.normal)) < HIT_TOLERANCE:
					seen = true
					break
			if seen:
				continue
			planes.append(candidate)
		var surface := CombatSurface.identify(candidate.collider)
		var path := mirror_point(source, listener, candidate.position, candidate.normal)
		var specular_point := Vector3.INF
		if not path.is_empty() and listener.distance_to(path.point) <= search_radius:
			var duplicate := false
			for previous in paths:
				if previous.point.distance_to(path.point) < HIT_TOLERANCE:
					duplicate = true
					break
			if not duplicate:
				queries += 1
				if _reaches_surface(space, listener, path.point, candidate, excluded, cache):
					queries += 1
					if _reaches_surface(space, source, path.point, candidate, excluded, cache):
						path["surface"] = surface
						path["mode"] = &"specular"
						if material_response:
							path["factor"] = LabAcousticMaterial.specular_factor(surface)
							path["cutoff_hz"] = int(LabAcousticMaterial.profile(surface).y)
						paths.append(path)
						specular_point = path.point
		if not material_response:
			continue
		# The discovery ray already validates listener -> patch. Verify the
		# source leg, same finite surface, and the outward hemisphere.
		var point: Vector3 = candidate.position
		var normal: Vector3 = candidate.normal
		var incoming := point.direction_to(source)
		var outgoing := point.direction_to(listener)
		var incidence := incoming.dot(normal)
		var departure := outgoing.dot(normal)
		if incidence <= 0.01 or departure <= 0.01 or point.distance_to(specular_point) < MIN_SCATTER_SEPARATION:
			continue
		queries += 1
		if not _reaches_surface(space, source, point, candidate, excluded, cache):
			continue
		var length := source.distance_to(point) + listener.distance_to(point)
		var factor := LabAcousticMaterial.scattered_factor(surface, incidence * departure)
		paths.append({"point": point, "length_m": length, "surface": surface,
			"mode": &"scattered", "factor": factor, "cutoff_hz": int(LabAcousticMaterial.profile(surface).y),
			"arrival_s": length / SOUND_SPEED,
			"extra_delay_s": maxf(0.0, length - source.distance_to(listener)) / SOUND_SPEED})
	return {"paths": paths, "queries": queries}


static func _ray(space: PhysicsDirectSpaceState3D, start: Vector3, finish: Vector3,
		excluded: Array[RID], cache: LabAcousticRayCache) -> Dictionary:
	if cache != null:
		return cache.cast(space, start, finish, excluded)
	var query := PhysicsRayQueryParameters3D.create(start, finish, WORLD_MASK, excluded)
	query.collide_with_areas = false
	query.hit_from_inside = true
	return space.intersect_ray(query)


static func _reaches_surface(space: PhysicsDirectSpaceState3D, start: Vector3,
		point: Vector3, candidate: Dictionary, excluded: Array[RID], cache: LabAcousticRayCache) -> bool:
	var direction := start.direction_to(point)
	var hit := _ray(space, start + direction * EPSILON, point + direction * EPSILON, excluded, cache)
	return not hit.is_empty() and hit.rid == candidate.rid \
		and hit.position.distance_to(point) <= HIT_TOLERANCE \
		and hit.normal.dot(candidate.normal) > 0.98
