extends RefCounted
## Diagnostic contact against a fitted, unskinned triangle surface. The
## nearest sign is local only; distant or ambiguous points are not certified.
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const SEARCH_M: float = 0.03
const CLEARANCE_M: float = 0.0002
const MAX_CORRECTION_M: float = 0.003
const CROSSING_EPSILON_M: float = 0.00001
## Margin covers float rounding in the body-local nearest-point calculation.
const QUERY_MARGIN_M: float = 0.000005
var surface: Surface
## Reference switch for regression/benchmark comparisons.
var use_query_cache: bool = true
var _query_points: PackedVector3Array
var _query_valid: PackedByteArray
var _query_contacts: Array[Dictionary] = []
var _query_distances: PackedFloat64Array
var last_nearest_queries: int = 0
var last_segment_queries: int = 0
var last_nearest_skipped: int = 0
var last_segment_skipped: int = 0


func bind(candidate: Surface) -> bool:
	if candidate == null or not candidate.prepare_contacts():
		return false
	surface = candidate
	begin_step(0)
	return true


func ready() -> bool:
	return surface != null and surface.prepare_contacts()


## Per guide/substep only: no certificates survive refits, resets, or another
## guide. Measurements deliberately bypass this solver-only cache.
func begin_step(count: int) -> void:
	_query_points.resize(count)
	_query_valid.resize(count)
	_query_valid.fill(0)
	_query_contacts.resize(count)
	_query_distances.resize(count)
	last_nearest_queries = 0
	last_segment_queries = 0
	last_nearest_skipped = 0
	last_segment_skipped = 0


func _cached(index: int) -> bool:
	return use_query_cache and index >= 0 and index < _query_valid.size() and _query_valid[index] != 0


## Unsigned distance to a closed set is 1-Lipschitz. A no-result query proves
## only that no triangle lies within its search radius, not exterior sign.
func _distance_lower_bound(index: int, point: Vector3) -> float:
	if not _cached(index):
		return 0.0
	return maxf(0.0, _query_distances[index] - _query_points[index].distance_to(point) - QUERY_MARGIN_M)


func _solve_nearest(index: int, point: Vector3) -> Dictionary:
	var radius: float = SEARCH_M
	if _cached(index):
		if _query_points[index] == point:
			last_nearest_skipped += 1
			return _query_contacts[index]
		# A point outside the local sign band cannot produce a reliable
		# projection; retain its certificate for segment rejection.
		if _distance_lower_bound(index, point) > Surface.SIGN_BAND:
			last_nearest_skipped += 1
			return {}
		var previous: Dictionary = _query_contacts[index]
		if not previous.is_empty():
			# The prior nearest point is still on the same static mesh; its
			# distance gives a rigorous upper bound on the new nearest.
			radius = minf(radius, point.distance_to(previous.point) + QUERY_MARGIN_M)
	last_nearest_queries += 1
	var result: Dictionary = surface.nearest_contact(point, radius)
	if result.is_empty() and radius < SEARCH_M:
		# Numerical/degenerate-feature fallback: never narrow into a miss.
		last_nearest_queries += 1
		result = surface.nearest_contact(point, SEARCH_M)
	if use_query_cache and index >= 0 and index < _query_valid.size():
		_query_points[index] = point
		_query_valid[index] = 1
		_query_contacts[index] = result
		_query_distances[index] = SEARCH_M if result.is_empty() else result.distance
	return result


func _solve_segment(a: Vector3, b: Vector3, index_a: int, index_b: int) -> Dictionary:
	# Any intersection X on AB must satisfy d(A,S)+d(B,S)<=|AB|.
	# These are conservative lower bounds at the CURRENT endpoints, so
	# earlier contact corrections cannot make the rejection stale.
	if use_query_cache and _distance_lower_bound(index_a, a) + _distance_lower_bound(index_b, b) > a.distance_to(b) + QUERY_MARGIN_M:
		last_segment_skipped += 1
		return {}
	last_segment_queries += 1
	return surface.segment_contact(a, b)


## Apply bounded local unilateral corrections. Callback receives the dynamic
## point index, normal, correction length and friction, as in capsule contacts.
func project(points: PackedVector3Array, pinned: int, apply: Callable, friction: float) -> void:
	for i: int in range(pinned, points.size()):
		var contact: Dictionary = _solve_nearest(i, points[i])
		if _reliable(contact) and contact.signed_distance < CLEARANCE_M:
			apply.call(i, contact.normal, minf(MAX_CORRECTION_M, CLEARANCE_M - contact.signed_distance), friction)
	for i: int in range(pinned - 1, points.size() - 1):
		_project_crossing(points, i, pinned, apply, friction)


func _project_crossing(points: PackedVector3Array, index: int, pinned: int, apply: Callable, friction: float) -> void:
	var a: Vector3 = points[index]
	var b: Vector3 = points[index + 1]
	var hit: Dictionary = _solve_segment(a, b, index, index + 1)
	if hit.is_empty() or not hit.sign_reliable:
		return
	var reverse: Dictionary = _solve_segment(b, a, index + 1, index)
	if _pinned_exit(index, pinned, a, hit, reverse, true):
		return
	# A segment that exits first can still be projected using the reverse
	# entering contact. An ambiguous sign is never used for correction.
	var fraction: float = hit.fraction
	var normal: Vector3 = hit.normal
	var plane: Vector3 = hit.point
	var sample_fraction: float
	if hit.entering:
		var end_fraction: float = 1.0
		if not reverse.is_empty() and reverse.sign_reliable and reverse.entering:
			end_fraction = 1.0 - reverse.fraction
		sample_fraction = lerpf(fraction, maxf(fraction, end_fraction), 0.5)
	elif not reverse.is_empty() and reverse.sign_reliable and reverse.entering:
		fraction = 1.0 - reverse.fraction
		normal = reverse.normal
		plane = reverse.point
		sample_fraction = fraction * 0.5
	else:
		return
	# The chord may cross a thin object with both endpoints outside. Resolve
	# a point between the entry and exit, not merely the vertices or the hit.
	var sample: Vector3 = a.lerp(b, sample_fraction)
	var depth: float = CLEARANCE_M - (sample - plane).dot(normal)
	# Prefer the nearest reliable interior surface over the entry plane:
	# a shallow chord crossing a thin body should slide to its nearby side,
	# not be forced back along its own length.
	var nearest: Dictionary = _solve_nearest(-1, sample)
	if _reliable(nearest) and nearest.signed_distance < 0.0:
		normal = nearest.normal
		depth = CLEARANCE_M - nearest.signed_distance
	if depth <= 0.0:
		depth = CLEARANCE_M
	var wa: float = 0.0 if index < pinned else 1.0 - sample_fraction
	var wb: float = sample_fraction
	var denominator: float = wa * wa + wb * wb
	if denominator <= 0.00000001:
		return
	var correction: float = minf(depth / denominator, MAX_CORRECTION_M / maxf(wa, wb))
	if wa > 0.0:
		apply.call(index, normal, correction * wa, friction)
	if wb > 0.0:
		apply.call(index + 1, normal, correction * wb, friction)


func _pinned_exit(index: int, pinned: int, start: Vector3, hit: Dictionary, reverse: Dictionary, cached: bool = false) -> bool:
	if index != pinned - 1 or not hit.sign_reliable or hit.entering:
		return false
	if reverse.is_empty() or not reverse.sign_reliable or not reverse.entering or hit.point.distance_to(reverse.point) > CROSSING_EPSILON_M:
		return false
	var nearest: Dictionary = _solve_nearest(index, start) if cached else surface.nearest_contact(start, SEARCH_M)
	return _reliable(nearest) and nearest.signed_distance <= 0.0


static func _reliable(contact: Dictionary) -> bool:
	return not contact.is_empty() and contact.sign_reliable and is_finite(contact.signed_distance)


## Measures current state, not contacts attempted during projection.
## Unknown means no reliable sign, and no-nearest includes both distant
## exterior and possible deep interior. Crossings are counted independently.
func measure(points: PackedVector3Array, pinned: int) -> Dictionary:
	var result: Dictionary = {
		"valid": ready(), "free_depth_m": 0.0, "pinned_depth_m": 0.0,
		"free_penetrating_points": 0, "pinned_penetrating_points": 0,
		"free_unknown_sign": 0, "pinned_unknown_sign": 0,
		"free_beyond_sign_band": 0, "pinned_beyond_sign_band": 0,
		"free_no_nearest": 0, "pinned_no_nearest": 0,
		"free_crossings": 0, "pinned_crossings": 0,
		"free_unknown_crossings": 0, "pinned_unknown_crossings": 0
	}
	if not result.valid:
		return result
	for i: int in points.size():
		var prefix: String = "pinned_" if i < pinned else "free_"
		var nearest: Dictionary = surface.nearest_contact(points[i], SEARCH_M)
		if nearest.is_empty():
			result[prefix + "no_nearest"] += 1
		elif _reliable(nearest):
			var depth: float = maxf(0.0, -float(nearest.signed_distance))
			result[prefix + "depth_m"] = maxf(result[prefix + "depth_m"], depth)
			result[prefix + "penetrating_points"] += int(depth > 0.0)
		elif nearest.distance > Surface.SIGN_BAND:
			result[prefix + "beyond_sign_band"] += 1
		else:
			result[prefix + "unknown_sign"] += 1
	for i: int in points.size() - 1:
		var hit: Dictionary = surface.segment_contact(points[i], points[i + 1])
		if hit.is_empty():
			continue
		var exempt: bool = i < pinned - 1
		if i == pinned - 1 and hit.sign_reliable and not hit.entering:
			exempt = _pinned_exit(i, pinned, points[i], hit, surface.segment_contact(points[i + 1], points[i]))
		var prefix: String = "pinned_" if exempt else "free_"
		result[prefix + "crossings"] += 1
		if not hit.sign_reliable:
			result[prefix + "unknown_crossings"] += 1
	return result


func converged(points: PackedVector3Array, pinned: int, tolerance: float) -> bool:
	# Early exit requires no observed reliable violation or unresolved crossing.
	# Distant/no-sign queries are exposed by metrics rather than guessed inside.
	for i: int in range(pinned, points.size()):
		var nearest: Dictionary = _solve_nearest(i, points[i])
		if _reliable(nearest) and nearest.signed_distance < -tolerance:
			return false
	for i: int in range(pinned - 1, points.size() - 1):
		var hit: Dictionary = _solve_segment(points[i], points[i + 1], i, i + 1)
		if not hit.is_empty() and not _pinned_exit(i, pinned, points[i], hit, _solve_segment(points[i + 1], points[i], i + 1, i), true):
			return false
	return true
