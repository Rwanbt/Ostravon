extends Node3D

# What the player carries: the original GLB when the catalogue item has one, the
# provisional boxes otherwise. This node lives on the first person camera, so
# position, scale and rotation are tuned for that view.

const MODEL_LENGTH := 0.44
const MODEL_ROTATION := Vector3(0.30, -0.78, 0.55)
const HAND_POSITION := Vector3(0.42, -0.34, -0.62)

var _handle: MeshInstance3D
var _head: MeshInstance3D
var _models: Dictionary[String, Node3D] = {}
var _swing: Tween
var _rest_rotation := Vector3(0.1, 0.0, -0.3)


func _ready() -> void:
	position = HAND_POSITION
	rotation = _rest_rotation
	_handle = _box(Vector3(0.04, 0.36, 0.04), Vector3(0, 0, 0), Color("8c6745"))
	_head = _box(Vector3(0.20, 0.07, 0.045), Vector3(0, 0.17, 0), Color("82939d"))
	_load_models()
	hide()


func _load_models() -> void:
	for item_id: String in ItemModels.PATH_BY_ID:
		var scene := ItemModels.scene_for(item_id)
		if scene == null:
			continue
		var model := scene.instantiate() as Node3D
		if model == null:
			continue
		model.name = item_id
		add_child(model)
		_fit(model)
		model.visible = false
		_models[item_id] = model


# Sized from its own bounds so every tool reads at the same length in hand, then
# centred on its origin so the tilt rotates around the middle of the model.
func _fit(model: Node3D) -> void:
	var bounds := _local_bounds(model)
	var largest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	if largest <= 0.0:
		return
	var factor := MODEL_LENGTH / largest
	model.scale = Vector3.ONE * factor
	model.position = -bounds.get_center() * factor
	model.rotation = MODEL_ROTATION


func present(item_id: String) -> void:
	if _swing != null and _swing.is_running():
		_swing.kill()
	rotation = _rest_rotation
	var model := _models.get(item_id) as Node3D
	for id: String in _models:
		_models[id].visible = _models[id] == model
	if model != null:
		_handle.hide()
		_head.hide()
		show()
		return
	if item_id == "lab_axe":
		_head.mesh = _mesh(Vector3(0.14, 0.10, 0.04), Color("82939d"))
		_head.position.x = 0.045
	elif item_id == "lab_pickaxe":
		_head.mesh = _mesh(Vector3(0.27, 0.045, 0.04), Color("82939d"))
		_head.position.x = 0
	else:
		hide()
		return
	_handle.show()
	_head.show()
	show()


func swing() -> bool:
	if not visible or (_swing != null and _swing.is_running()):
		return false
	_swing = create_tween()
	_swing.tween_property(self, "rotation", _rest_rotation + Vector3(-0.65, 0, 0.15), 0.18)
	_swing.tween_property(self, "rotation", _rest_rotation + Vector3(0.8, 0, -0.15), 0.15)
	_swing.tween_property(self, "rotation", _rest_rotation, 0.27)
	return true


# Bounds in the model's own space: the node's transform is applied afterwards,
# and the node is not necessarily in a tree while it is being fitted.
func _local_bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var node: Node = entry[0]
		var transform: Transform3D = entry[1]
		if node is MeshInstance3D:
			var local := transform * (node as MeshInstance3D).get_aabb()
			if first:
				box = local
				first = false
			else:
				box = box.merge(local)
		for child in node.get_children():
			if child is Node3D:
				stack.append([child, transform * (child as Node3D).transform])
	return box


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
