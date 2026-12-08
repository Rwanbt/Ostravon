class_name ProjectileProfile
extends Resource
## Authored game data; an independent resource reusable by different weapons.
## Values are fictional gameplay parameters, not firearm measurements.

const MIN_SPEED := 5.0
const MAX_SPEED := 1000.0
const MAX_DISTANCE := 250.0
const MAX_LIFETIME := 8.0

@export_range(5.0, 1000.0, 5.0) var initial_speed := 400.0
@export_range(0.0, 25.0, 0.01) var gravity := 9.81
@export_range(0.0, 2.0, 0.01) var damping := 0.12
@export_range(1.0, 250.0, 1.0) var maximum_distance := 100.0
@export_range(0.1, 8.0, 0.1) var maximum_age := 8.0


func snapshot() -> ProjectileProfile:
	var result := duplicate() as ProjectileProfile
	result.initial_speed = clampf(initial_speed, MIN_SPEED, MAX_SPEED)
	result.gravity = clampf(gravity, 0.0, 25.0)
	result.damping = clampf(damping, 0.0, 2.0)
	result.maximum_distance = clampf(maximum_distance, 1.0, MAX_DISTANCE)
	result.maximum_age = clampf(maximum_age, 0.1, MAX_LIFETIME)
	return result
