class_name LabProjectileState
extends RefCounted
## Immutable-at-launch configuration and mutable simulation state, in game units.

var id: int
var position: Vector3
var velocity: Vector3
var acceleration: Vector3
var drag: float
var maximum_distance: float
var maximum_age: float
var age: float = 0.0
var distance: float = 0.0
var config: GunplayConfig
var profile: ProjectileProfile
var collision_queries := 0
var exclusions: Array[RID] = []
var pending_obstruction: Dictionary = {}
var damage_policy: Callable
var history: PackedVector3Array = PackedVector3Array()
var history_times := PackedFloat32Array()
var finished := false


func setup(ordinal: int, origin: Vector3, direction: Vector3, definition: GunplayConfig,
		ignored: Array[RID], policy: Callable = Callable()) -> void:
	id = ordinal
	position = origin
	age = 0.0
	distance = 0.0
	finished = false
	pending_obstruction.clear()
	history.clear()
	history_times.clear()
	collision_queries = 0
	config = definition.duplicate() as GunplayConfig
	if definition.falloff_curve != null:
		config.falloff_curve = definition.falloff_curve.duplicate() as Curve
	profile = definition.projectile_profile.snapshot()
	config.projectile_profile = profile
	velocity = direction.normalized() * profile.initial_speed
	acceleration = Vector3.DOWN * profile.gravity
	drag = profile.damping
	maximum_distance = profile.maximum_distance
	maximum_age = profile.maximum_age
	exclusions.assign(ignored)
	damage_policy = policy
	history.append(origin)
	history_times.append(0.0)
