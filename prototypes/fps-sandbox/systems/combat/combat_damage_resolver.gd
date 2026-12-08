class_name CombatDamageResolver
extends RefCounted
## One collision-to-damage boundary shared by legacy shots and lab projectiles.
## Receivers implement receive_hit(amount), through GunplayHitbox.deliver.

static func resolve(hit: Dictionary, config: GunplayConfig, distance: float,
		apply_damage: bool = true) -> Dictionary:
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
		return result
	result["zone"] = box.zone
	if apply_damage:
		result.merge(box.deliver(maxf(0.0, config.damage_at(distance, box.zone))))
	return result
