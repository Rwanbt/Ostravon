class_name InteractionGeometry
extends RefCounted

const State = preload("res://systems/interaction/interaction_state.gd")
const Target = preload("res://systems/interaction/interaction_target.gd")
const WORLD_LAYER: int = 1
const PLACEMENT_CLEARANCE: float = 0.025


static func ray(space: PhysicsDirectSpaceState3D, origin: Vector3, destination: Vector3,
		excluded: Array[RID]) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(origin, destination, WORLD_LAYER, excluded)
	query.hit_from_inside = true
	return space.intersect_ray(query)


static func find_target_hit(space: PhysicsDirectSpaceState3D, origin: Vector3, direction: Vector3,
		excluded: Array[RID]) -> Dictionary:
	var hit := ray(space, origin, origin + direction.normalized() * State.MAX_REACH_METERS, excluded)
	return hit if hit.get("collider") is Target else {}


static func find_placement(space: PhysicsDirectSpaceState3D, origin: Vector3, direction: Vector3,
		target: Target, actor: RID) -> Dictionary:
	var hit := ray(space, origin, origin + direction.normalized() * State.MAX_REACH_METERS, [actor])
	if hit.is_empty() or hit.get("collider") is Target:
		return {}
	var normal: Vector3 = hit["normal"]
	if normal.y < 0.95:
		return {}
	var shape := target.collision.shape as BoxShape3D
	if shape == null:
		return {}
	var surface: Vector3 = hit["position"]
	var center := surface + Vector3.UP * (shape.size.y * 0.5 + PLACEMENT_CLEARANCE)
	if origin.distance_to(center) > State.MAX_REACH_METERS:
		return {}
	if not ray(space, origin, center, [actor]).is_empty():
		return {}
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = WORLD_LAYER
	query.margin = 0.005
	# Include the player: placement must not intersect the actor's body.
	if not space.intersect_shape(query, 1).is_empty():
		return {}
	return {"position": center}
