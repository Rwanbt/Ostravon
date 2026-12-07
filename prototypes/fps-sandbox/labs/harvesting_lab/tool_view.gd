extends Node3D

var _handle: MeshInstance3D
var _head: MeshInstance3D
var _swing: Tween
var _rest_rotation := Vector3(0.1, 0.0, -0.3)


func _ready() -> void:
	position = Vector3(0.25, -0.24, -0.55)
	rotation = _rest_rotation
	_handle = _box(Vector3(0.04, 0.36, 0.04), Vector3(0, 0, 0), Color("8c6745"))
	_head = _box(Vector3(0.20, 0.07, 0.045), Vector3(0, 0.17, 0), Color("82939d"))
	hide()


func present(item_id: String) -> void:
	if _swing != null and _swing.is_running():
		_swing.kill()
	rotation = _rest_rotation
	if item_id == "lab_axe":
		_head.mesh = _mesh(Vector3(0.14, 0.10, 0.04), Color("82939d"))
		_head.position.x = 0.045
	elif item_id == "lab_pickaxe":
		_head.mesh = _mesh(Vector3(0.27, 0.045, 0.04), Color("82939d"))
		_head.position.x = 0
	else:
		hide()
		return
	show()


func swing() -> bool:
	if not visible or (_swing != null and _swing.is_running()):
		return false
	_swing = create_tween()
	_swing.tween_property(self, "rotation", _rest_rotation + Vector3(-0.65, 0, 0.15), 0.18)
	_swing.tween_property(self, "rotation", _rest_rotation + Vector3(0.8, 0, -0.15), 0.15)
	_swing.tween_property(self, "rotation", _rest_rotation, 0.27)
	return true


func _box(size: Vector3, offset: Vector3, color: Color) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = _mesh(size, color)
	visual.position = offset
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	return visual


func _mesh(size: Vector3, color: Color) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	return mesh
