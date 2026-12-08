class_name LabReactiveTarget
extends GunplayHitbox

const RESPAWN_DELAY := 1.5
var _remaining := 0.0

func deliver(damage: float) -> Dictionary:
	if _remaining > 0.0 or damage <= 0.0:
		return {"damage": 0.0, "health": -1.0, "killed": false, "target": get_instance_id()}
	_remaining = RESPAWN_DELAY
	(get_parent() as Node3D).hide()
	set_deferred("collision_layer", 0)
	return {"damage": damage, "health": -1.0, "killed": false, "target": get_instance_id()}

func _physics_process(delta: float) -> void:
	if _remaining <= 0.0:
		return
	_remaining = maxf(0.0, _remaining - delta)
	if _remaining == 0.0:
		reset_target()

func reset_target() -> void:
	_remaining = 0.0
	(get_parent() as Node3D).show()
	set_deferred("collision_layer", HIT_LAYER)
