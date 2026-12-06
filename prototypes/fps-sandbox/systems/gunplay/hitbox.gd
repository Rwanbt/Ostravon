class_name GunplayHitbox
extends Area3D

const HIT_LAYER: int = 2

var zone: StringName = &"plate"
var receiver: Node


func _init() -> void:
	collision_layer = HIT_LAYER
	collision_mask = 0
	monitoring = false
	monitorable = false


func deliver(damage: float) -> Dictionary:
	if is_instance_valid(receiver):
		return receiver.receive_hit(damage)
	return {"damage": damage, "health": -1.0, "killed": false, "target": get_instance_id()}
