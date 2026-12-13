extends RefCounted
## Pure world-space exposure and atmosphere sampling. No scene or renderer state.

const MAX_MARGIN := 1000.0
const MAX_EXPOSURE_EV := 4.0
const MAX_FOG_MULTIPLIER := 4.0
const MAX_RATE := 20.0


static func neutral() -> Dictionary:
	return {"weight": 0.0, "exposure_ev": 0.0, "fog_multiplier": 1.0}


## Full influence in the closed inner box, cubic falloff over the outer margin (metres).
static func weight_at(position: Vector3, bounds: AABB, margin: float) -> float:
	if not position.is_finite() or not bounds.position.is_finite() or not bounds.size.is_finite():
		return 0.0
	if not bounds.end.is_finite() or bounds.size.x <= 0.0 or bounds.size.y <= 0.0 or bounds.size.z <= 0.0:
		return 0.0
	if not is_finite(margin) or margin < 0.0:
		return 0.0
	var nearest := position.clamp(bounds.position, bounds.end)
	if position == nearest:
		return 1.0
	if margin == 0.0:
		return 0.0
	var distance := position.distance_to(nearest)
	var fraction := clampf(distance / minf(margin, MAX_MARGIN), 0.0, 1.0)
	return 1.0 - fraction * fraction * (3.0 - 2.0 * fraction)


## Higher priorities smoothly overlay lower ones. Equal priorities share influence
## proportionally to their weights; max coverage prevents stacked duplicates amplifying it.
## Invalid zones are ignored; finite profile values are bounded before blending.
static func sample(position: Vector3, zones: Array) -> Dictionary:
	var layers: Dictionary = {}
	for entry: Variant in zones:
		if not entry is Dictionary:
			continue
		var zone: Dictionary = entry
		if not _valid_zone(zone):
			continue
		var influence := weight_at(position, zone["bounds"], float(zone.get("margin", 0.0)))
		if influence <= 0.0:
			continue
		var priority: int = zone.get("priority", 0)
		var layer: Dictionary = layers.get(priority, {"coverage": 0.0, "sum": 0.0, "ev": 0.0, "fog": 0.0})
		layer["coverage"] = maxf(layer["coverage"], influence)
		layer["sum"] += influence
		layer["ev"] += influence * clampf(float(zone.get("exposure_ev", 0.0)), -MAX_EXPOSURE_EV, MAX_EXPOSURE_EV)
		layer["fog"] += influence * clampf(float(zone.get("fog_multiplier", 1.0)), 0.0, MAX_FOG_MULTIPLIER)
		layers[priority] = layer
	var priorities: Array = layers.keys()
	priorities.sort()
	var result := neutral()
	for priority: int in priorities:
		var layer: Dictionary = layers[priority]
		var coverage: float = layer["coverage"]
		result["weight"] = lerpf(result["weight"], 1.0, coverage)
		result["exposure_ev"] = lerpf(result["exposure_ev"], layer["ev"] / layer["sum"], coverage)
		result["fog_multiplier"] = lerpf(result["fog_multiplier"], layer["fog"] / layer["sum"], coverage)
	return result


## Rates are inverse seconds, with separate rates for positive and negative EV changes.
## Invalid time or rates hold the sanitized current state; zero rate explicitly freezes it.
static func transition(current: Dictionary, target: Dictionary, delta: float, brighten_rate: float = 2.0, darken_rate: float = 1.0) -> Dictionary:
	var start := _bounded_state(current)
	var goal := _bounded_state(target)
	if not is_finite(delta) or delta <= 0.0:
		return start
	var rate := brighten_rate if goal["exposure_ev"] >= start["exposure_ev"] else darken_rate
	if not is_finite(rate) or rate <= 0.0:
		return start
	var alpha := 1.0 - exp(-minf(rate, MAX_RATE) * delta)
	return {
		"weight": lerpf(start["weight"], goal["weight"], alpha),
		"exposure_ev": lerpf(start["exposure_ev"], goal["exposure_ev"], alpha),
		"fog_multiplier": lerpf(start["fog_multiplier"], goal["fog_multiplier"], alpha),
	}


static func _valid_zone(zone: Dictionary) -> bool:
	var margin: Variant = zone.get("margin", 0.0)
	return (
		zone.get("bounds") is AABB
		and _finite_number(margin) and float(margin) >= 0.0
		and zone.get("priority", 0) is int
		and _finite_number(zone.get("exposure_ev", 0.0))
		and _finite_number(zone.get("fog_multiplier", 1.0))
	)


static func _finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


static func _bounded_number(value: Variant, fallback: float, lower: float, upper: float) -> float:
	return clampf(float(value), lower, upper) if _finite_number(value) else fallback


static func _bounded_state(state: Dictionary) -> Dictionary:
	return {
		"weight": _bounded_number(state.get("weight"), 0.0, 0.0, 1.0),
		"exposure_ev": _bounded_number(state.get("exposure_ev"), 0.0, -MAX_EXPOSURE_EV, MAX_EXPOSURE_EV),
		"fog_multiplier": _bounded_number(state.get("fog_multiplier"), 1.0, 0.0, MAX_FOG_MULTIPLIER),
	}
