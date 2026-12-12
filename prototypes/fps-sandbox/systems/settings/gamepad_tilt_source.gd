class_name GamepadTiltSource
extends RefCounted

## Thin adapter over the engine's joypad motion-sensor API.
##
## WHY an adapter: Input is a singleton, so the runtime cannot be exercised in a
## headless suite without a physical sensor pad. The runtime depends on this
## object instead, and tests substitute a subclass with scripted readings. Every
## method mirrors the documented Godot 4.7 API and nothing else: sensors must be
## enabled explicitly, and reading a pad without sensors returns zeros.

func pads() -> Array[int]:
	return Input.get_connected_joypads()


func has_sensors(device: int) -> bool:
	return Input.has_joy_motion_sensors(device)


func set_enabled(device: int, enabled: bool) -> void:
	Input.set_joy_motion_sensors_enabled(device, enabled)


func is_enabled(device: int) -> bool:
	return Input.is_joy_motion_sensors_enabled(device)


func gravity(device: int) -> Vector3:
	return Input.get_joy_gravity(device)


func gyroscope(device: int) -> Vector3:
	return Input.get_joy_gyroscope(device)


func rate(device: int) -> float:
	return Input.get_joy_motion_sensors_rate(device)


func name_of(device: int) -> String:
	return Input.get_joy_name(device)
