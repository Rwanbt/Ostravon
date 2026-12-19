extends "res://labs/construction_lab/construction_world_p015.gd"

## P0.1.6 experimental roof world adapter.
##
## Keeps the P0.1.5 axis-2m wall/perimeter presentation and P0.1.4 placement
## rules. Adds convex roof collision queries and bounded roof joint tolerances
## without touching the base world used by earlier labs.

const ROOF_ROLES: Array[String] = ["roof_slope", "roof_overhang", "roof_ridge",
	"roof_gable", "roof_rafter", "roof_ridge_beam"]
const CONVEX_QUERY_INSET: float = 0.003
const ROOF_JOINT_MAX_VOLUME: float = 0.08
const ROOF_JOINT_BAND: float = 0.12
const GABLE_SLOPE_JOINT_BAND: float = 0.16
const GABLE_SLOPE_JOINT_MAX_VOLUME: float = 0.60


func _overlap_hits(space: PhysicsDirectSpaceState3D, profile: Dictionary,
		candidate: Transform3D, mask: int) -> Array[Dictionary]:
	var convex_sets := ConstructionPieceFactory.convex_colliders(profile)
	if convex_sets.is_empty():
		return super._overlap_hits(space, profile, candidate, mask)
	var hits: Array[Dictionary] = []
	for raw_points: PackedVector3Array in convex_sets:
		var shape := ConvexPolygonShape3D.new()
		shape.points = _inset_convex_points(raw_points, CONVEX_QUERY_INSET)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = Transform3D(candidate.basis, candidate.origin)
		query.collision_mask = mask
		query.collide_with_bodies = true
		query.collide_with_areas = false
		for result: Dictionary in space.intersect_shape(query, 16):
			hits.append(result)
	return hits


func _inset_convex_points(points: PackedVector3Array, inset: float) -> PackedVector3Array:
	if points.is_empty() or inset <= 0.0:
		return points
	var centroid := Vector3.ZERO
	for point: Vector3 in points:
		centroid += point
	centroid /= float(points.size())
	var radius := 0.0
	for point: Vector3 in points:
		radius = maxf(radius, point.distance_to(centroid))
	if radius <= 0.001:
		return points
	var factor := clampf(1.0 - inset / radius, 0.9, 1.0)
	var result := PackedVector3Array()
	for point: Vector3 in points:
		result.append(centroid + (point - centroid) * factor)
	return result


func _joint_overlap_allowed(candidate_role: String, existing_role: String,
		candidate_profile: Dictionary, candidate_transform: Transform3D,
		existing_profile: Dictionary, existing_transform: Transform3D) -> bool:
	if not ROOF_ROLES.has(candidate_role) and not ROOF_ROLES.has(existing_role):
		return super._joint_overlap_allowed(candidate_role, existing_role,
			candidate_profile, candidate_transform, existing_profile, existing_transform)
	var extents := _aabb_overlap_extents(candidate_profile, candidate_transform,
		existing_profile, existing_transform)
	var volume := extents.x * extents.y * extents.z
	var min_horizontal := minf(extents.x, extents.z)
	var gable_slope := (candidate_role == "roof_gable" and existing_role == "roof_slope") \
		or (existing_role == "roof_gable" and candidate_role == "roof_slope")
	if gable_slope:
		# A gable wall centreline shares the wall axis with the roof end; its
		# half-thickness is hidden under the roof panel edge like wall-in-post.
		return min_horizontal <= GABLE_SLOPE_JOINT_BAND \
			and volume <= GABLE_SLOPE_JOINT_MAX_VOLUME
	return min_horizontal <= ROOF_JOINT_BAND and volume <= ROOF_JOINT_MAX_VOLUME
