class_name LabIndirectGeometry
extends RefCounted
## Bounded, single-waypoint approximation of a diffracted path.
## A valid free-space route is not proof of a physical diffraction solution.

const MAX_QUERIES := 34
const OFFSETS := [0.75, 1.5, 3.0, 6.0]
const ENDPOINT_MARGIN := 0.02
const MIN_LENGTH := 0.15


static func find_path(space: PhysicsDirectSpaceState3D, source: Vector3,
		listener: Vector3, excluded: Array[RID] = [], budget: int = MAX_QUERIES, cache: LabAcousticRayCache = null) -> Dictionary:
	var result := {"paths": [], "queries": 0}
	var distance := source.distance_to(listener)
	if distance < MIN_LENGTH or budget < 1:
		return result
	var forward := listener.direction_to(source)
	var first := _ray(space, listener, source, excluded, true, cache)
	result.queries += 1
	if first.is_empty() or first.collider is CharacterBody3D or first.normal.is_zero_approx():
		return result
	# When both faces belong to the same body, sample halfway through its
	# direct intersection. Never exclude the obstruction from validation.
	var center: Vector3 = first.position
	if result.queries < budget:
		var reverse := _ray(space, source, listener, excluded, true, cache)
		result.queries += 1
		if not reverse.is_empty() and reverse.rid == first.rid:
			center = (center + reverse.position) * 0.5
	var right := forward.cross(Vector3.UP).normalized()
	if right.is_zero_approx():
		right = Vector3.RIGHT
	var up := right.cross(forward).normalized()
	# Nearest valid offset wins, with shortest route among equal offsets.
	# Cardinal sampling is incomplete: narrow openings may be missed.
	for radius: float in OFFSETS:
		var best: Dictionary = {}
		for direction: Vector3 in [right, -right, up, -up]:
			if result.queries + 2 > mini(budget, MAX_QUERIES):
				break
			var waypoint := center + direction * radius
			if waypoint.distance_to(listener) < MIN_LENGTH or waypoint.distance_to(source) < MIN_LENGTH:
				continue
			result.queries += 1
			if not _ray(space, listener, waypoint, excluded, false, cache).is_empty():
				continue
			result.queries += 1
			if not _ray(space, source, waypoint, excluded, false, cache).is_empty():
				continue
			var length := listener.distance_to(waypoint) + source.distance_to(waypoint)
			var bend := (waypoint - source).normalized().angle_to((listener - waypoint).normalized())
			if not best.is_empty() and length >= float(best.length_m):
				continue
			# Heuristic: larger bends lose more energy and more treble.
			# No measured diffraction coefficients or wave solver claimed.
			var factor := lerpf(0.35, 0.12, clampf(bend / PI, 0.0, 1.0))
			var cutoff := 3500 if bend < 0.45 else (2200 if bend < 0.95 else 1200)
			best = {"kind": &"detour", "point": waypoint, "length_m": length,
				"extra_delay_s": maxf(0.0, length - distance) / LabReflectionGeometry.SOUND_SPEED,
				"arrival_s": length / LabReflectionGeometry.SOUND_SPEED,
				"surface": CombatSurface.identify(first.collider), "bend_rad": bend,
				"factor": factor, "cutoff_hz": cutoff}
		if not best.is_empty():
			result.paths.append(best)
			break
	return result


static func _ray(space: PhysicsDirectSpaceState3D, start: Vector3, finish: Vector3,
		excluded: Array[RID], trim_finish: bool, cache: LabAcousticRayCache) -> Dictionary:
	var direction := start.direction_to(finish)
	var from := start + direction * ENDPOINT_MARGIN
	var to := finish - direction * ENDPOINT_MARGIN if trim_finish else finish + direction * ENDPOINT_MARGIN
	if cache != null:
		return cache.cast(space, from, to, excluded)
	var query := PhysicsRayQueryParameters3D.create(from, to, LabReflectionGeometry.WORLD_MASK, excluded)
	query.collide_with_areas = false
	query.hit_from_inside = true
	return space.intersect_ray(query)
