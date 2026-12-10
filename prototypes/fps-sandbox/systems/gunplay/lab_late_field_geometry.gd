class_name LabLateFieldGeometry
extends RefCounted
## Sparse reverse-ray sampling of two-bounce paths. A diffuse second
## reflection connects to the source only when its surface leg is visible.
## The resulting energy drives a wet-only native tail, not separate echoes.

const DIRECTIONS: Array[Vector3] = [
	Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN,
	Vector3.FORWARD, Vector3.BACK,
]
const MAX_QUERIES := 18
const RADIUS := 30.0
const EPSILON := 0.04
const MIN_DELAY_S := 0.05
const MAX_DELAY_S := 0.25
const MAX_AMPLITUDE := 0.15
const BUSES: Array[StringName] = [&"AcousticLateShort", &"AcousticLateMedium", &"AcousticLateLong"]


static func estimate(space: PhysicsDirectSpaceState3D, source: Vector3,
		listener: Vector3, profile: Dictionary, excluded: Array[RID] = [], cache: LabAcousticRayCache = null) -> Dictionary:
	var queries := 0
	var first_hits := 0
	var second_hits := 0
	var connected := 0
	var energy := 0.0
	var weighted_length := 0.0
	var weighted_retention := 0.0
	var sampled_segment_length := 0.0
	for direction in DIRECTIONS:
		var first := _ray(space, listener, listener + direction * RADIUS, excluded, cache)
		queries += 1
		if not _surface(first):
			continue
		first_hits += 1
		var a: Vector3 = first.position
		sampled_segment_length += listener.distance_to(a)
		var reflected := direction.bounce(first.normal).normalized()
		var second := _ray(space, a + reflected * EPSILON, a + reflected * RADIUS, excluded, cache)
		queries += 1
		if not _surface(second):
			continue
		second_hits += 1
		var b: Vector3 = second.position
		sampled_segment_length += a.distance_to(b)
		var normal: Vector3 = second.normal
		var to_source := b.direction_to(source)
		var to_first := b.direction_to(a)
		var weight := to_source.dot(normal) * to_first.dot(normal)
		if to_source.dot(normal) <= 0.01 or to_first.dot(normal) <= 0.01:
			continue
		var hit := _ray(space, source + source.direction_to(b) * EPSILON,
			b - to_source * EPSILON, excluded, cache)
		queries += 1
		if hit.is_empty() or hit.rid != second.rid or hit.position.distance_to(b) > EPSILON * 2.0:
			continue
		if hit.normal.dot(normal) < 0.98:
			continue
		var length := listener.distance_to(a) + a.distance_to(b) + b.distance_to(source)
		var delay := maxf(MIN_DELAY_S, (length - source.distance_to(listener)) / LabReflectionGeometry.SOUND_SPEED)
		if length >= float(profile.max_distance) or delay > MAX_DELAY_S:
			continue
		connected += 1
		var first_material := CombatSurface.identify(first.collider)
		var second_material := CombatSurface.identify(second.collider)
		var factor := LabAcousticMaterial.specular_factor(first_material)
		factor *= LabAcousticMaterial.scattered_factor(second_material, weight)
		factor *= minf(1.0, float(profile.unit_size) / maxf(length, EPSILON))
		factor *= clampf(1.0 - length / float(profile.max_distance), 0.0, 1.0)
		var contribution := factor * factor / float(DIRECTIONS.size())
		energy += contribution
		weighted_length += contribution * length
		weighted_retention += contribution * (
			pow(LabAcousticMaterial.profile(first_material).x, 2)
			+ pow(LabAcousticMaterial.profile(second_material).x, 2)) * 0.5
	var openness := 1.0 - float(first_hits + second_hits) / (2.0 * DIRECTIONS.size())
	var result := {"queries": queries, "openness": openness, "connected": connected, "path": {}}
	if energy <= 0.0:
		return result
	var length := weighted_length / energy
	# Escape and absorption both shorten the proxy. This is a bucket
	# selection heuristic, not a measured RT60 or a full room simulation.
	var retention := clampf(weighted_retention / energy * (1.0 - openness), 0.0001, 0.99)
	# Count escaped (and unsampled continuation) segments as zero in the
	# length proxy, avoiding a long surviving ray bias in open spaces.
	var effective_segment := sampled_segment_length / (2.0 * DIRECTIONS.size())
	var decay_proxy := -6.0 * log(10.0) * effective_segment / (
		LabReflectionGeometry.SOUND_SPEED * log(retention))
	var bucket := 0 if decay_proxy < 0.10 else (1 if decay_proxy < 0.25 else 2)
	var amplitude := minf(MAX_AMPLITUDE, sqrt(energy) * (1.0 - openness))
	result.path = {"kind": &"late", "point": listener, "length_m": length,
		"extra_delay_s": maxf(MIN_DELAY_S, (length - source.distance_to(listener)) / LabReflectionGeometry.SOUND_SPEED),
		"amplitude": amplitude, "bus": BUSES[bucket], "decay_proxy_s": decay_proxy}
	return result


static func _surface(hit: Dictionary) -> bool:
	return not hit.is_empty() and not hit.collider is CharacterBody3D and not hit.normal.is_zero_approx()


static func _ray(space: PhysicsDirectSpaceState3D, start: Vector3, finish: Vector3,
		excluded: Array[RID], cache: LabAcousticRayCache) -> Dictionary:
	if cache != null:
		return cache.cast(space, start, finish, excluded)
	var query := PhysicsRayQueryParameters3D.create(start, finish, LabReflectionGeometry.WORLD_MASK, excluded)
	query.collide_with_areas = false
	query.hit_from_inside = true
	return space.intersect_ray(query)
