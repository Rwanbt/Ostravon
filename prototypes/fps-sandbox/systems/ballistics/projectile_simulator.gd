class_name LabProjectileSimulator
extends RefCounted
## Logical game projectiles with gravity and linear damping. Collision uses the
## swept chord of each physics tick; positions and velocities use the analytic
## constant-acceleration / linear-damping solution rather than frame-based drag.

static func cast(space: PhysicsDirectSpaceState3D, origin: Vector3, endpoint: Vector3,
		exclusions: Array[RID]) -> Dictionary:
	if origin.is_equal_approx(endpoint):
		return {}
	var query := PhysicsRayQueryParameters3D.create(origin, endpoint,
		GunplayHitscan.WORLD_AND_TARGETS, exclusions)
	query.collide_with_areas = true
	query.hit_from_inside = true
	return space.intersect_ray(query)


static func velocity_after(state: LabProjectileState, time: float) -> Vector3:
	if state.drag < 0.0001:
		return state.velocity + state.acceleration * time
	var decay := exp(-state.drag * time)
	return state.velocity * decay + state.acceleration * ((1.0 - decay) / state.drag)


static func displacement(state: LabProjectileState, time: float) -> Vector3:
	if state.drag < 0.0001:
		return state.velocity * time + state.acceleration * (0.5 * time * time)
	var weight := (1.0 - exp(-state.drag * time)) / state.drag
	return state.velocity * weight + state.acceleration * ((time - weight) / state.drag)


## Returns empty while alive or already retired; otherwise exactly one terminal
## event. A null space permits isolated motion tests.
static func step(state: LabProjectileState, delta: float,
		space: PhysicsDirectSpaceState3D) -> Dictionary:
	if state.finished or delta <= 0.0:
		return {}
	if not state.pending_obstruction.is_empty():
		var obstruction := state.pending_obstruction
		state.pending_obstruction = {}
		state.position = obstruction["position"]
		_remember(state)
		return _impact(state, obstruction)
	var remaining := state.maximum_distance - state.distance
	var dt := minf(delta, state.maximum_age - state.age)
	if dt <= 0.0 or remaining <= 0.0:
		return _terminal(state, &"expired")
	var movement := displacement(state, dt)
	var length := movement.length()
	var fraction := minf(1.0, remaining / length) if length > 0.000001 else 1.0
	var endpoint := state.position + movement * fraction
	var hit := {}
	if space != null and not state.position.is_equal_approx(endpoint):
		state.collision_queries += 1
		hit = cast(space, state.position, endpoint, state.exclusions)
	if not hit.is_empty():
		var point: Vector3 = hit["position"]
		var travelled := state.position.distance_to(point)
		var hit_time := dt * fraction * clampf(travelled / maxf(length * fraction, 0.000001), 0.0, 1.0)
		state.velocity = velocity_after(state, hit_time)
		state.age += hit_time
		state.distance += travelled
		state.position = point
		_remember(state)
		return _impact(state, hit)
	state.velocity = velocity_after(state, dt * fraction)
	state.age += dt * fraction
	state.distance += length * fraction
	state.position = endpoint
	_remember(state)
	if fraction < 1.0 or state.distance >= state.maximum_distance - 0.00001 or state.age >= state.maximum_age - 0.00001:
		return _terminal(state, &"expired")
	return {}


static func _remember(state: LabProjectileState) -> void:
	if state.history.size() >= 512:
		state.history.remove_at(0)
		state.history_times.remove_at(0)
	state.history.append(state.position)
	state.history_times.append(state.age)


static func _terminal(state: LabProjectileState, kind: StringName) -> Dictionary:
	state.finished = true
	return {
		"projectile_id": state.id, "kind": kind, "position": state.position,
		"distance": state.distance, "flight_time": state.age,
		"arrival_speed": state.velocity.length(),
		"visual_gain": state.config.effects_intensity,
		"audio_gain": state.config.sound_intensity,
	}


static func _impact(state: LabProjectileState, hit: Dictionary) -> Dictionary:
	var result := _terminal(state, &"impact")
	result.merge(CombatDamageResolver.resolve(hit, state.config, state.distance, true, state.damage_policy), true)
	return result
