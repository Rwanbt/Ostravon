class_name LabBreakableProp
extends StaticBody3D
## Generic fictional game integrity; independent of physical material ratings.

signal integrity_changed(value: float)
const MAX_INTEGRITY := 60.0
var integrity := MAX_INTEGRITY
var _view: MeshInstance3D


func _ready() -> void:
	set_meta(CombatSurface.META, &"wood")
	physics_material_override = CombatSurface.physics_material(&"wood")
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.2, 1.2, 1.2)
	collision.shape = shape
	add_child(collision)
	_view = MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = shape.size
	mesh.material = CombatSurface.visual_material(&"wood")
	_view.mesh = mesh
	add_child(_view)


func receive_surface_hit(amount: float) -> Dictionary:
	var before := integrity
	integrity = maxf(0.0, integrity - maxf(amount, 0.0))
	if integrity != before:
		integrity_changed.emit(integrity)
	if integrity <= 0.0:
		_view.hide()
		set_deferred("collision_layer", 0)
	return {"surface_damage": before - integrity, "surface_integrity": integrity,
		"surface_destroyed": before > 0.0 and integrity <= 0.0}


func reset_integrity() -> void:
	integrity = MAX_INTEGRITY
	_view.show()
	set_deferred("collision_layer", 1)
	integrity_changed.emit(integrity)
