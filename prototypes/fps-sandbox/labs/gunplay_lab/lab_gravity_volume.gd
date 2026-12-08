class_name LabGravityVolume
extends Area3D
## The same authored box drives Godot body gravity and logical lab projectiles.

const GROUP := &"lab_gravity_volumes"
@export var size := Vector3(6, 4, 5)


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	gravity_space_override = Area3D.SPACE_OVERRIDE_REPLACE
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	add_child(collision)
	add_to_group(GROUP)


func contains_point(point: Vector3) -> bool:
	var local := to_local(point).abs()
	var half := size * 0.5
	return local.x <= half.x and local.y <= half.y and local.z <= half.z


func acceleration_at(point: Vector3, fallback: Vector3) -> Vector3:
	return gravity_direction.normalized() * gravity if contains_point(point) else fallback
