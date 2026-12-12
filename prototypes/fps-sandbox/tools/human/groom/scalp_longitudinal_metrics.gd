extends RefCounted
## Matched source-arc parameter, not a nearest-point distance or a spline.
## Both paths are piecewise linear. The maximum correspondence error occurs
## at a knot of either path; squared error is integrated exactly per interval.
const EPS: float = 0.000000001

static func arc_fractions(points: PackedVector3Array) -> PackedFloat64Array:
	var arc := PackedFloat64Array([0.0])
	for i: int in range(1,points.size()):
		arc.append(arc[-1]+points[i].distance_to(points[i-1]))
	if points.size()<2 or not is_finite(arc[-1]) or arc[-1]<=EPS:
		return PackedFloat64Array()
	var length: float = arc[-1]
	for i: int in arc.size():
		arc[i] /= length
	return arc

static func length_m(points: PackedVector3Array) -> float:
	var result: float = 0.0
	for i: int in range(1,points.size()):
		result += points[i].distance_to(points[i-1])
	return result

static func turn_rad(points: PackedVector3Array) -> float:
	var result: float = 0.0
	for i: int in range(1,points.size()-1):
		var a: Vector3 = points[i]-points[i-1]
		var b: Vector3 = points[i+1]-points[i]
		if a.length_squared()>EPS*EPS and b.length_squared()>EPS*EPS:
			result += a.angle_to(b)
	return result

static func _valid(points: PackedVector3Array, fractions: PackedFloat64Array) -> bool:
	if points.size()<2 or points.size()>72 or points.size()!=fractions.size() or fractions[0]!=0.0 or fractions[-1]!=1.0:
		return false
	for i: int in points.size():
		if not points[i].is_finite() or not is_finite(fractions[i]) or (i>0 and (fractions[i]<=fractions[i-1] or points[i].distance_to(points[i-1])<=EPS)):
			return false
	return true

static func _extent(points: PackedVector3Array) -> Vector3:
	var bounds := AABB(points[0],Vector3.ZERO)
	for point: Vector3 in points:
		bounds = bounds.expand(point)
	return bounds.size

static func measure(source: PackedVector3Array, rendered: PackedVector3Array, fractions: PackedFloat64Array) -> Dictionary:
	var arc: PackedFloat64Array = arc_fractions(source)
	if not _valid(source,arc) or not _valid(rendered,fractions):
		return {}
	var a: int = 1
	var b: int = 1
	var t: float = 0.0
	var last: Vector3 = rendered[0]-source[0]
	var maximum: float = last.length()
	var integral: float = 0.0
	while t<1.0:
		var next: float = minf(arc[a],fractions[b])
		var p: Vector3 = source[a-1].lerp(source[a],(next-arc[a-1])/(arc[a]-arc[a-1]))
		var q: Vector3 = rendered[b-1].lerp(rendered[b],(next-fractions[b-1])/(fractions[b]-fractions[b-1]))
		var delta: Vector3 = q-p
		integral += (next-t)*(last.length_squared()+last.dot(delta)+delta.length_squared())/3.0
		maximum = maxf(maximum,delta.length())
		t = next
		last = delta
		if a<arc.size()-1 and arc[a]<=t:
			a += 1
		if b<fractions.size()-1 and fractions[b]<=t:
			b += 1
	var original_length: float = length_m(source)
	var rendered_length: float = length_m(rendered)
	var original_turn: float = turn_rad(source)
	var rendered_turn: float = turn_rad(rendered)
	var original_extent: Vector3 = _extent(source)
	var rendered_extent: Vector3 = _extent(rendered)
	return {"source_points":source.size(),"rendered_points":rendered.size(),
		"max_error_m":maximum,"rms_error_m":sqrt(maxf(0.0,integral)),
		"root_error_m":source[0].distance_to(rendered[0]),"tip_error_m":source[-1].distance_to(rendered[-1]),
		"source_length_m":original_length,"length_retained":rendered_length/original_length,
		"source_turn_rad":original_turn,"rendered_turn_rad":rendered_turn,
		"turn_retained":rendered_turn/original_turn if original_turn>0.0001 else null,
		"extent_error_m":(original_extent-rendered_extent).abs().length(),
		"extent_retained":rendered_extent.length()/original_extent.length()}
