class_name CombatDamageResolver
extends RefCounted
## One collision-to-damage boundary shared by legacy shots and lab projectiles.
## Receivers implement receive_hit(amount), through GunplayHitbox.deliver.

static func resolve(hit: Dictionary, config: GunplayConfig, distance: float,
		apply_damage: bool = true, damage_policy: Callable = Callable()) -> Dictionary:
	var collider: Object = null
	var candidate: Variant = hit.get("collider")
	if is_instance_valid(candidate):
		collider = candidate as Object
	var result := {
		"position": hit["position"], "normal": hit["normal"],
		"distance": distance, "surface": CombatSurface.identify(collider),
	}
	var box := collider as GunplayHitbox
	if not is_instance_valid(box):
		result["blocked"] = true
		result["static_surface"] = collider is StaticBody3D or collider is CSGShape3D
		# Optional world-integrity receiver; never counted as a character hit/kill.
		if apply_damage and is_instance_valid(collider) and collider.has_method("receive_surface_hit"):
			result["static_surface"] = false
			var response: Dictionary = collider.call("receive_surface_hit", maxf(0.0, config.base_damage))
			result["surface_damage"] = response.get("surface_damage", 0.0)
			result["surface_integrity"] = response.get("surface_integrity", 0.0)
			result["surface_destroyed"] = response.get("surface_destroyed", false)
		return result
	result["zone"] = box.zone
	if apply_damage:
		if damage_policy.is_valid() and not damage_policy.call(box):
			result["blocked"] = true
			return result
		result.merge(box.deliver(maxf(0.0, config.damage_at(distance, box.zone))))
		if float(result.get("damage", 0.0)) > 0.0:
			result["impact_kind"] = &"plate" if box.zone == &"plate" else &"body"
	return result
