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
var exclusions: Array[RID] = []
var pending_obstruction: Dictionary = {}
var history: PackedVector3Array = PackedVector3Array()


func setup(ordinal: int, origin: Vector3, direction: Vector3, definition: GunplayConfig,
		ignored: Array[RID]) -> void:
	id = ordinal
	position = origin
	config = definition.duplicate() as GunplayConfig
	if definition.falloff_curve != null:
		config.falloff_curve = definition.falloff_curve.duplicate() as Curve
	velocity = direction.normalized() * clampf(config.lab_projectile_speed, 5.0, 200.0)
	acceleration = Vector3.DOWN * clampf(config.lab_projectile_gravity, 0.0, 25.0)
	drag = clampf(config.lab_projectile_drag, 0.0, 2.0)
	maximum_distance = clampf(config.weapon_range, 1.0, 200.0)
	maximum_age = 8.0
	exclusions.assign(ignored)
	history.append(origin)
