extends Node3D

@export var player_weapon: GunplayWeapon

func _ready() -> void:
	if player_weapon:
		for node in get_children():
			if node is GunplayDummy:
				node.config = player_weapon.config
	for marker in $Targets.get_children():
		var plate := GunplayHitbox.new()
		marker.add_child(plate)
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.29
		shape.shape = sphere
		plate.add_child(shape)
