class_name GunplayHitscan
extends RefCounted

const WORLD_AND_TARGETS: int = 1 | GunplayHitbox.HIT_LAYER


func resolve(space: PhysicsDirectSpaceState3D, eye: Vector3, direction: Vector3,
		muzzle: Vector3, excluded: RID, config: GunplayConfig, extra_excluded: Array[RID] = []) -> Dictionary:
	var exclusions := extra_excluded.duplicate()
	exclusions.append(excluded)
	var end := eye + direction * (config.weapon_range + eye.distance_to(muzzle))
	var aim := _cast(space, eye, end, exclusions)
	var point: Vector3 = aim.get("position", end)
	# Near cover can hide a target from the weapon even when the camera sees it.
	var obstruction := _cast(space, eye, muzzle, exclusions)
	if not obstruction.is_empty():
		return _impact(obstruction, muzzle, config)
	var bearing := muzzle.direction_to(point)
	if bearing.dot(direction) <= 0.0:
		return {"position": point}
	var distance := minf(muzzle.distance_to(point) + 0.025, config.weapon_range)
	var hit := _cast(space, muzzle, muzzle + bearing * distance, exclusions)
	return _impact(hit, muzzle, config) if not hit.is_empty() else {"position": muzzle + bearing * distance}


func _cast(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, excluded: Array[RID]) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_AND_TARGETS, excluded)
	query.collide_with_areas = true
	query.hit_from_inside = true
	return space.intersect_ray(query)


func _impact(hit: Dictionary, muzzle: Vector3, config: GunplayConfig) -> Dictionary:
	var point: Vector3 = hit["position"]
	var distance := muzzle.distance_to(point)
	var box := hit["collider"] as GunplayHitbox
	if box == null:
		return {"position": point, "normal": hit["normal"], "blocked": true, "distance": distance}
	var result := box.deliver(config.damage_at(distance, box.zone))
	result.merge({"position": point, "normal": hit["normal"], "distance": distance, "zone": box.zone})
	return result
