class_name ArenaJumpPad
extends Node3D

const GROUP: StringName = &"arena_jump_pad"

@export var footprint := Vector2(1.7, 1.7)
@export_range(0.0, 20.0) var vertical_speed := 10.1
@export_range(0.0, 12.0) var forward_speed := 4.2
@export var direction := Vector3.FORWARD
@export_range(0.0, 5.0) var cooldown := 0.8
@export var launch_sound: AudioStream
@export var flash_energy := 1.8

@onready var _light: OmniLight3D = $Indicator
@onready var _sound: AudioStreamPlayer3D = $LaunchSound


func contains_column(feet: Vector3) -> bool:
	var relative := to_local(feet)
	return absf(relative.x) <= footprint.x * 0.5 and absf(relative.z) <= footprint.y * 0.5


func can_launch(feet: Vector3) -> bool:
	return contains_column(feet) and absf(to_local(feet).y) <= 0.22


func launch(velocity: Vector3) -> Vector3:
	var heading := global_basis * direction
	heading.y = 0.0
	var momentum := Vector3(velocity.x, 0.0, velocity.z) * 0.8
	return (momentum + heading.normalized() * forward_speed).limit_length(10.0) + Vector3.UP * vertical_speed


func present_launch() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_light.light_energy = flash_energy
	create_tween().tween_property(_light, "light_energy", 0.0, 0.23)
	if launch_sound != null:
		_sound.stream = launch_sound
		_sound.play()
