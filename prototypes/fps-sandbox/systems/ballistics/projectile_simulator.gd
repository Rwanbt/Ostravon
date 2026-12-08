class_name LabProjectileSimulator
extends RefCounted
## A bounded swept segment per fixed physics step. No rendering, input or RPCs.

static func cast(space: PhysicsDirectSpaceState3D, origin: Vector3, endpoint: Vector3,
		exclusions: Array[RID]) -> Dictionary:
	if origin.is_equal_approx(endpoint):
		return {}
	var query := PhysicsRayQueryParameters3D.create(origin, endpoint,
		GunplayHitscan.WORLD_AND_TARGETS, exclusions)
	query.collide_with_areas = true
	query.hit_from_inside = true
	return space.intersect_ray(query)


## Returns an empty dictionary while alive, otherwise a terminal event.
## A null space permits isolated motion tests.
static func step(state: LabProjectileState, delta: float,
		space: PhysicsDirectSpaceState3D) -> Dictionary:
	if not state.pending_obstruction.is_empty():
		var obstruction := state.pending_obstruction
		state.pending_obstruction = {}
		state.position = obstruction["position"]
		state.history.append(state.position)
		return _impact(state, obstruction)
	var remaining := state.maximum_distance - state.distance
	var dt := minf(maxf(delta, 0.0), state.maximum_age - state.age)
	if dt <= 0.0 or remaining <= 0.0:
		return _terminal(state, &"expired")
	var next_velocity := (state.velocity + state.acceleration * dt) * exp(-state.drag * dt)
	var movement := (state.velocity + next_velocity) * (dt * 0.5)
	var length := movement.length()
	var fraction := minf(1.0, remaining / length) if length > 0.000001 else 1.0
	var endpoint := state.position + movement * fraction
	var hit := cast(space, state.position, endpoint, state.exclusions) if space != null else {}
	if not hit.is_empty():
		var point: Vector3 = hit["position"]
		var travelled := state.position.distance_to(point)
		state.age += dt * fraction * clampf(travelled / maxf(movement.length() * fraction, 0.000001), 0.0, 1.0)
		state.distance += travelled
		state.position = point
		_remember(state)
		return _impact(state, hit)
	state.age += dt * fraction
	state.distance += length * fraction
	state.position = endpoint
	state.velocity = next_velocity
	_remember(state)
	if fraction < 1.0 or state.distance >= state.maximum_distance - 0.00001 or state.age >= state.maximum_age - 0.00001:
		return _terminal(state, &"expired")
	return {}


static func _remember(state: LabProjectileState) -> void:
	# Bounded diagnostic history, independent of collision accuracy.
	if state.history.size() >= 128:
		state.history.remove_at(0)
	state.history.append(state.position)


static func _terminal(state: LabProjectileState, kind: StringName) -> Dictionary:
	return {
		"projectile_id": state.id, "kind": kind, "position": state.position,
		"distance": state.distance, "flight_time": state.age,
		"visual_gain": state.config.effects_intensity,
		"audio_gain": state.config.sound_intensity,
	}


static func _impact(state: LabProjectileState, hit: Dictionary) -> Dictionary:
	var result := _terminal(state, &"impact")
	result.merge(CombatDamageResolver.resolve(hit, state.config, state.distance), true)
	return result
