class_name GunplayHitscan
extends RefCounted

const WORLD_AND_TARGETS: int = 1 | GunplayHitbox.HIT_LAYER
const SHOULDER_PITCH := -11.0

var _camera_probe := SphereShape3D.new()


func _init() -> void:
	_camera_probe.radius = 0.15


static func shoulder_offset(aim: float, stance: GunplayHandling.Stance, armed: bool) -> Vector3:
	var prone := float(stance == GunplayHandling.Stance.PRONE)
	var sliding := float(stance == GunplayHandling.Stance.SLIDE)
	if not armed:
		return Vector3(0, 0.38, 0)
	return Vector3(lerpf(0.62, 0.48, aim) + 0.25 * prone, 0.38 + 0.45 * prone + 0.17 * sliding, 0)


static func shoulder_distance(aim: float) -> float:
	return lerpf(3.2, 1.92, aim)


func shoulder_target(space: PhysicsDirectSpaceState3D, pivot: Transform3D, recoil: Vector2,
		aim: float, stance: GunplayHandling.Stance, reach: float, exclusions: Array[RID]) -> Vector3:
	var origin := pivot * shoulder_offset(aim, stance, true)
	var rearward := pivot.basis.z * shoulder_distance(aim)
	var sweep := PhysicsShapeQueryParameters3D.new()
	sweep.shape = _camera_probe
	sweep.transform = Transform3D(Basis.IDENTITY, origin)
	sweep.motion = rearward
	sweep.collision_mask = 1
	sweep.exclude = exclusions
	var result := space.cast_motion(sweep)
	if result.size() == 2:
		origin += rearward * result[0]
	var rotation := Vector3(deg_to_rad(SHOULDER_PITCH + recoil.x), deg_to_rad(recoil.y), 0)
	var direction := -(pivot.basis * Basis.from_euler(rotation)).z
	var end := origin + direction * (reach + rearward.length())
	return _cast(space, origin, end, exclusions).get("position", end)


func resolve(space: PhysicsDirectSpaceState3D, eye: Vector3, direction: Vector3,
		muzzle: Vector3, excluded: RID, config: GunplayConfig, extra_excluded: Array[RID] = [],
		apply_damage: bool = true) -> Dictionary:
	var exclusions := extra_excluded.duplicate()
	exclusions.append(excluded)
	var end := eye + direction * (config.weapon_range + eye.distance_to(muzzle))
	var aim := _cast(space, eye, end, exclusions)
	var point: Vector3 = aim.get("position", end)
	# Near cover can hide a target from the weapon even when the camera sees it.
	var obstruction := _cast(space, eye, muzzle, exclusions)
	if not obstruction.is_empty():
		return _impact(obstruction, muzzle, config, apply_damage)
	var bearing := muzzle.direction_to(point)
	if bearing.dot(direction) <= 0.0:
		return {"position": point}
	var distance := minf(muzzle.distance_to(point) + 0.025, config.weapon_range)
	var hit := _cast(space, muzzle, muzzle + bearing * distance, exclusions)
	return _impact(hit, muzzle, config, apply_damage) if not hit.is_empty() else {"position": muzzle + bearing * distance}


func _cast(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, excluded: Array[RID]) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_AND_TARGETS, excluded)
	query.collide_with_areas = true
	query.hit_from_inside = true
	return space.intersect_ray(query)


func _impact(hit: Dictionary, muzzle: Vector3, config: GunplayConfig, apply_damage: bool) -> Dictionary:
	var point: Vector3 = hit["position"]
	var distance := muzzle.distance_to(point)
	var box := hit["collider"] as GunplayHitbox
	if box == null:
		return {"position": point, "normal": hit["normal"], "blocked": true, "distance": distance}
	var result := box.deliver(config.damage_at(distance, box.zone)) if apply_damage else {}
	result.merge({"position": point, "normal": hit["normal"], "distance": distance, "zone": box.zone})
	return result
