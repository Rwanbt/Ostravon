extends "res://tests/human_groom_dynamics_test.gd"
## Permanent regression for the four-guide studio demonstration: settle, then yaw.
func _initialize() -> void:
	_studio_fixture = true
	_motion_fixture = true
	_settle_before_motion = true
	super._initialize()
