class_name GunplayMelee
extends RefCounted

## Close-range strike: a single cone-limited trace from the centre of the view.
##
## WHY it lives beside the hitscan resolver instead of inside it: a melee strike
## ignores spread, per-weapon range and ammunition, so sharing the ballistic
## pipeline would mean threading exceptions through every branch of it.

const RANGE: float = 1.9
## Half-angle of the strike, in degrees. Tight enough that aiming matters,
## wide enough that a target the crosshair grazes is still hit.
const CONE_DEGREES: float = 32.0
const DAMAGE: float = 42.0
const COOLDOWN_SECONDS: float = 0.65

const WORLD_AND_TARGETS: int = 1 | GunplayHitbox.HIT_LAYER


## Returns the impact of a strike aimed along `direction`, shaped like a shot
## result so the presentation layer can treat both identically. An empty
## dictionary means nothing was within reach.
static func resolve(space: PhysicsDirectSpaceState3D, origin: Vector3, direction: Vector3,
		excluded: Array[RID], damage_policy: Callable = Callable()) -> Dictionary:
	var target := _cone_target(space, origin, direction, excluded)
	if target.is_empty():
		return {}
	var point: Vector3 = target["position"]
	var hitbox := target.get("collider") as GunplayHitbox
	if hitbox == null:
		return {"position": point, "distance": origin.distance_to(point)}
	# A target standing against a wall must not swallow the strike.
	var clear := _cast(space, origin, point, excluded)
	if not clear.is_empty() and clear["collider"] != hitbox:
		return {"position": clear["position"], "distance": origin.distance_to(clear["position"])}
	var result := {"blocked": true} if damage_policy.is_valid() and not damage_policy.call(hitbox) \
		else hitbox.deliver(DAMAGE)
	result.merge({"position": point, "distance": origin.distance_to(point), "zone": hitbox.zone,
		"melee": true})
	return result


static func has_reachable_target(space: PhysicsDirectSpaceState3D, origin: Vector3,
		direction: Vector3, excluded: Array[RID]) -> bool:
	var target := _cone_target(space, origin, direction, excluded)
	if target.is_empty():
		return false
	var clear := _cast(space, origin, target["position"], excluded)
	return clear.is_empty() or clear["collider"] == target["collider"]


## Traces the centre line first, then a small fan, so a target just off the
## crosshair is still reachable while a target behind the player never is.
static func _cone_target(space: PhysicsDirectSpaceState3D, origin: Vector3, direction: Vector3,
		excluded: Array[RID]) -> Dictionary:
	var rays: Array[Vector3] = [direction]
	var ring := deg_to_rad(CONE_DEGREES)
	var basis := Basis.looking_at(direction, Vector3.UP)
	for index in 4:
		var angle := TAU * float(index) / 4.0
		var offset := basis.x * cos(angle) * sin(ring * 0.5) + basis.y * sin(angle) * sin(ring * 0.5)
		rays.append((direction + offset).normalized())
	var best := {}
	var best_distance := INF
	for ray in rays:
		var hit := _cast(space, origin, origin + ray * RANGE, excluded)
		if hit.is_empty() or not hit["collider"] is GunplayHitbox:
			continue
		var distance := origin.distance_to(hit["position"])
		if distance < best_distance:
			best = hit
			best_distance = distance
	return best


static func _cast(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3,
		excluded: Array[RID]) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_AND_TARGETS, excluded)
	query.collide_with_areas = true
	query.hit_from_inside = true
	return space.intersect_ray(query)
