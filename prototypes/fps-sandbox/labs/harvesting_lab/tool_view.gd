extends Node3D

signal impact

# What the player carries. In first person this node rides the eye; in third
# person it rides the right hand, so the tool never floats at head height. The
# GLB keeps its authored size (axe 72 cm, pickaxe 82 cm): only the pivot moves,
# so the hand grips a third of the way up the handle.

const ItemModels = preload("res://systems/inventory/item_models.gd")
const HAND_POSITION := Vector3(0.42, -0.30, -0.55)
const MODEL_ROTATION := Vector3(0.30, -0.78, 0.55)
# Share of the handle height between the grip and the middle of the model.
const GRIP_RAISE := 0.18

var _handle: MeshInstance3D
var _head: MeshInstance3D
var _models: Dictionary[String, Node3D] = {}
var _swing: Tween
var _swing_offset := Vector3.ZERO
var _shown_item := ""
var _rest_rotation := Vector3(0.1, 0.0, -0.3)
var _skeleton: Skeleton3D
var _wrist_bone := -1
var _first_person := true


func _ready() -> void:
	position = HAND_POSITION
	rotation = _rest_rotation
	_handle = _box(Vector3(0.04, 0.36, 0.04), Vector3(0, 0, 0), Color("8c6745"))
	_head = _box(Vector3(0.20, 0.07, 0.045), Vector3(0, 0.17, 0), Color("82939d"))
	_load_models()
	hide()


# The character skeleton drives the third person placement, the same way the
# firearm mount does.
func setup(player: Node3D) -> void:
	if player == null:
		return
	var visual := player.get_node_or_null("CharacterVisual")
	if visual == null:
		return
	_skeleton = visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skeleton != null:
		_wrist_bone = _skeleton.find_bone(&"hand_r")


func _process(_delta: float) -> void:
	if not visible:
		return
	var camera := get_parent() as Camera3D
	var first_person := camera != null and camera.current
	if first_person:
		if not _first_person:
			position = HAND_POSITION
		rotation = _rest_rotation + _swing_offset
		_first_person = true
		return
	_first_person = false
	_follow_wrist()


func _follow_wrist() -> void:
	if _skeleton == null or _wrist_bone < 0 or not _skeleton.is_inside_tree():
		return
	var wrist := _skeleton.global_transform * _skeleton.get_bone_global_pose(_wrist_bone)
	global_transform = Transform3D(wrist.basis.orthonormalized() * Basis.from_euler(_swing_offset), wrist.origin)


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


# Authored size, pivoted on the grip instead of the middle of the model.
func _fit(model: Node3D) -> void:
	var bounds := _local_bounds(model)
	if bounds.size.length() <= 0.0:
		return
	model.scale = Vector3.ONE
	model.position = -bounds.get_center() + Vector3(0.0, bounds.size.y * GRIP_RAISE, 0.0)
	model.rotation = MODEL_ROTATION


func present(item_id: String) -> void:
	if item_id == _shown_item:
		return
	_shown_item = item_id
	if _swing != null and _swing.is_running():
		_swing.kill()
	_swing_offset = Vector3.ZERO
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
	_swing = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_swing.tween_property(self, "_swing_offset", Vector3(-0.65, 0, 0.15), 0.18)
	_swing.tween_property(self, "_swing_offset", Vector3(0.8, 0, -0.15), 0.15)
	_swing.tween_callback(func() -> void: impact.emit())
	_swing.tween_property(self, "_swing_offset", Vector3.ZERO, 0.27)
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
