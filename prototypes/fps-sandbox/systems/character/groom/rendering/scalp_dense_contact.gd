extends RefCounted
## Static rest-body contact correction for free dense strands in body space.
## Exact root and first edge are immutable. Failure is explicit (empty).
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const SEARCH_M: float = Clearance.SEARCH_M
const MARGIN_M: float = Clearance.QUERY_MARGIN_M
const MIN_EDGE_M: float = 0.000001
const MAX_KNOTS: int = 64
const GRID_CELL_M: float = 0.0025
const MAX_GRID_CELLS: int = 65536

static func correct(points: PackedVector3Array,surface: Surface) -> PackedVector3Array:
	return correct_with_stats(points,surface).get("points",PackedVector3Array())

## A caller can share this bounded cache across one fixed rest-body review.
## Cached distances are lower bounds only; they never replace contact normals.
static func create_cache(surface: Surface) -> Dictionary:
	if surface==null or not surface.is_rest_pose() or not surface.prepare_contacts():
		return {}
	return {"surface_id":surface.get_instance_id(),"revision":surface.geometry_revision(),"cells":{}}

static func correct_with_stats(points: PackedVector3Array,surface: Surface,cache: Dictionary = {}) -> Dictionary:
	if surface==null or not surface.is_rest_pose() or not surface.prepare_contacts() or points.size()<4 or points.size()>MAX_KNOTS:
		return {}
	var lengths: PackedFloat64Array = _lengths(points)
	if lengths.is_empty():
		return {}
	var revision: int = surface.geometry_revision()
	if not cache.is_empty() and (cache.get("surface_id")!=surface.get_instance_id() or cache.get("revision")!=revision or not cache.get("cells") is Dictionary):
		return {}
	var stats: Dictionary = {"fast_edges":0,"tested_edges":0,"corrected_edges":0,"nearest_queries":0,"ray_queries":0,"grid_hits":0,"grid_misses":0,"grid_certified_edges":0}
	var start_contact: Dictionary = _nearest(surface,points[1],stats)
	if Clearance._inward(start_contact,Clearance.PIN_TOLERANCE) or Clearance._inward(_nearest(surface,points[0].lerp(points[1],0.5),stats),Clearance.PIN_TOLERANCE):
		return {}
	var result := PackedVector3Array([points[0],points[1]])
	var lower: float = start_contact.get("distance",SEARCH_M)
	for i: int in range(2,points.size()):
		var previous: Vector3 = (result[-1]-result[-2]).normalized()
		var original: Vector3 = (points[i]-points[i-1]).normalized()
		var desired: Vector3 = original
		var length: float = lengths[i-1]
		if result[-1]!=points[i-1]:
			var target: Vector3 = points[i]-result[-1]
			if target.length_squared()>MIN_EDGE_M*MIN_EDGE_M:
				desired = original.lerp(target.normalized(),0.55).normalized()
		var raw_turn: float = (points[i-1]-points[i-2]).angle_to(original)
		var limit: float = maxf(deg_to_rad(35.0),raw_turn+deg_to_rad(8.0))
		desired = Guide.turn_toward(previous,desired,limit)
		var endpoint: Vector3 = points[i] if result[-1]==points[i-1] else result[-1]+desired*length
		var trial: Dictionary = _check(surface,result[-1],endpoint,lower,start_contact,stats,cache)
		if not trial.valid:
			# Shared rest-surface solver handles concave contacts and bounded
			# turns. Identity frame means the coordinates are body-local.
			var choice: Dictionary = Clearance._select_edge(Transform3D.IDENTITY,result[-1],length,desired,previous,trial.start_contact,surface,limit+0.001)
			if choice.is_empty():
				choice = Clearance._select_edge(Transform3D.IDENTITY,result[-1],length,desired,previous,trial.start_contact,surface,maxf(limit,PI*0.5))
			if choice.is_empty():
				return {}
			endpoint = choice.local
			trial = {"valid":true,"end_contact":choice.end_contact,"lower":choice.end_contact.get("distance",SEARCH_M)}
			stats.corrected_edges += 1
		if not endpoint.is_finite() or absf(endpoint.distance_to(result[-1])-length)>Clearance.LENGTH_TOLERANCE:
			return {}
		result.append(endpoint)
		start_contact = trial.end_contact
		lower = trial.lower
	if surface.geometry_revision()!=revision:
		return {}
	stats.points = result
	return stats

static func _nearest(surface: Surface,point: Vector3,stats: Dictionary) -> Dictionary:
	stats.nearest_queries += 1
	return surface.nearest_contact(point,SEARCH_M)

static func _check(surface: Surface,a: Vector3,b: Vector3,lower: float,start_contact: Dictionary,stats: Dictionary,cache: Dictionary) -> Dictionary:
	var length: float = a.distance_to(b)
	# Distance to a closed set is 1-Lipschitz. Reuse a conservative
	# distance bound over successive short edges without a BVH traversal.
	if lower>length+MARGIN_M and not Clearance._inward(start_contact):
		stats.fast_edges += 1
		return {"valid":true,"end_contact":{},"lower":lower-length}
	if not cache.is_empty() and not Clearance._inward(start_contact):
		var midpoint: Vector3 = a.lerp(b,0.5)
		var bound: float = _grid_lower(surface,midpoint,stats,cache)
		if bound>length*0.5+MARGIN_M:
			stats.grid_certified_edges += 1
			return {"valid":true,"end_contact":{},"lower":bound-length*0.5}
	stats.tested_edges += 1
	var end_contact: Dictionary = _nearest(surface,b,stats)
	var end_distance: float = end_contact.get("distance",SEARCH_M)
	var hit: Dictionary = {}
	if lower+end_distance<=length+MARGIN_M:
		stats.ray_queries += 1
		hit = surface.segment_contact(a,b)
	# A segment from an exterior anchor without a crossing cannot
	# enter the body, but check reliable local signs near contact.
	var middle_contact: Dictionary = {}
	if lower+end_distance<=length+0.002:
		middle_contact = _nearest(surface,a.lerp(b,0.5),stats)
	var valid: bool = hit.is_empty() and not Clearance._inward(end_contact) and not Clearance._inward(middle_contact)
	if not valid and start_contact.is_empty():
		start_contact = _nearest(surface,a,stats)
	return {"valid":valid,"end_contact":end_contact,"lower":end_distance,"start_contact":start_contact}

static func _grid_lower(surface: Surface,point: Vector3,stats: Dictionary,cache: Dictionary) -> float:
	var key := Vector3i(floori(point.x/GRID_CELL_M),floori(point.y/GRID_CELL_M),floori(point.z/GRID_CELL_M))
	var center: Vector3 = (Vector3(key)+Vector3.ONE*0.5)*GRID_CELL_M
	var cells: Dictionary = cache.cells
	var distance: float = 0.0
	if cells.has(key):
		stats.grid_hits += 1
		distance = cells[key]
	else:
		stats.grid_misses += 1
		var contact: Dictionary = _nearest(surface,center,stats)
		# Only certify a ball around a reliably exterior point.
		# An unsigned or inward center is never a certificate.
		if contact.get("sign_reliable",false) and contact.signed_distance>0.0:
			distance = contact.distance
		if cells.size()<MAX_GRID_CELLS:
			cells[key] = distance
	return maxf(0.0,distance-center.distance_to(point)-MARGIN_M)

static func _lengths(points: PackedVector3Array) -> PackedFloat64Array:
	var lengths := PackedFloat64Array()
	var total: float = 0.0
	if not points[0].is_finite():
		return lengths
	for i: int in range(1,points.size()):
		var length: float = points[i].distance_to(points[i-1])
		if not points[i].is_finite() or not is_finite(length) or length<MIN_EDGE_M:
			return PackedFloat64Array()
		total += length
		lengths.append(length)
	return lengths if total>=0.001 and total<=1.000002 else PackedFloat64Array()
