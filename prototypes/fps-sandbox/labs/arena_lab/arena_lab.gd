extends Node3D

@export var solo_spawn: Marker3D

@onready var _player: FpsController = $Player
@onready var _local_input: LocalFpsInput = $Player/LocalInput


func _ready() -> void:
	_player.set_spawn_transform(solo_spawn.global_transform)
	_local_input.activate()
