class_name InteractionTarget
extends StaticBody3D

@export var target_id: int = 0
@export var display_name: String = "Composant"

@onready var collision: CollisionShape3D = $CollisionShape3D


func set_carried(carried: bool) -> void:
	visible = not carried
	collision_layer = 0 if carried else 1
