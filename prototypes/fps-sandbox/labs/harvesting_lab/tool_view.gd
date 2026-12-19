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
const AXE_ID := "lab_axe"
const PRIMITIVE_AXE_ID := "primitive_axe"
const PRIMITIVE_PICKAXE_ID := "primitive_pickaxe"
const CONTACT_ROTATION := Vector3(-1.16, -0.02, -0.58)
const CONTACT_REACH := 1.15

var _handle: MeshInstance3D
var _head: MeshInstance3D
var _models: Dictionary[String, Node3D] = {}
var _swing: Tween
var _swing_offset := Vector3.ZERO
var _swing_position := Vector3.ZERO
var _shown_item := ""
var _rest_rotation := Vector3(0.1, 0.0, -0.3)
var _skeleton: Skeleton3D
var _wrist_bone := -1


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
		position = HAND_POSITION + _swing_position
		rotation = _rest_rotation + _swing_offset
		return
	_follow_wrist()


func _follow_wrist() -> void:
	if _skeleton == null or _wrist_bone < 0 or not _skeleton.is_inside_tree():
		return
	var wrist := _skeleton.global_transform * _skeleton.get_bone_global_pose(_wrist_bone)
	var swing_ratio := 0.24 if _is_axe_item(_shown_item) else 1.0
	var tool_basis := wrist.basis.orthonormalized() * Basis.from_euler(_swing_offset * swing_ratio)
	global_transform = Transform3D(tool_basis, wrist.origin)


func _load_models() -> void:
	for item_id: String in ItemModels.HANDHELD_IDS:
		var scene := ItemModels.scene_for(item_id)
		if scene == null:
			continue
		var model := scene.instantiate() as Node3D
		if model == null:
			continue
		model.name = item_id
		add_child(model)
		_fit(model, item_id)
		model.visible = false
		_models[item_id] = model


# Authored size, pivoted on the grip instead of the middle of the model.
func _fit(model: Node3D, item_id: String) -> void:
	var bounds := _local_bounds(model)
	if bounds.size.length() <= 0.0:
		return
	var authored_scale := ItemModels.scale_for(item_id)
	model.scale = Vector3.ONE * authored_scale
	model.rotation = MODEL_ROTATION
	if item_id == AXE_ID:
		model.position = Vector3.ZERO
		return
	# A marker is the authoritative grip: the hand goes where the asset says it
	# should, whatever the authored pivot is.
	var grip := ItemModels.grip_for(item_id)
	if grip != Vector3.ZERO:
		model.position = -grip * authored_scale
		return
	model.position = -bounds.get_center() + Vector3(0.0, bounds.size.y * GRIP_RAISE, 0.0)


func present(item_id: String) -> void:
	if item_id == _shown_item:
		return
	_shown_item = item_id
	if _swing != null and _swing.is_running():
		_swing.kill()
	_swing_offset = Vector3.ZERO
	_swing_position = Vector3.ZERO
	rotation = _rest_rotation
	var model := _models.get(item_id) as Node3D
	for id: String in _models:
		_models[id].visible = _models[id] == model
	if model != null:
		_handle.hide()
		_head.hide()
		show()
		return
	if item_id == AXE_ID or item_id == PRIMITIVE_AXE_ID:
		_head.mesh = _mesh(Vector3(0.14, 0.10, 0.04), Color("82939d"))
		_head.position.x = 0.045
	elif item_id == "lab_pickaxe" or item_id == PRIMITIVE_PICKAXE_ID:
		_head.mesh = _mesh(Vector3(0.27, 0.045, 0.04), Color("82939d"))
		_head.position.x = 0
	else:
		hide()
		return
	_handle.show()
	_head.show()
	show()


func swing(contact := {}) -> bool:
	if not visible or (_swing != null and _swing.is_running()):
		return false
	_swing = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	if _is_axe_item(_shown_item):
		_axe_swing(contact)
		return true
	_swing.tween_property(self, "_swing_offset", Vector3(-0.65, 0, 0.15), 0.18)
	_swing.tween_property(self, "_swing_offset", Vector3(0.8, 0, -0.15), 0.15)
	_swing.tween_callback(func() -> void: impact.emit())
	_swing.tween_property(self, "_swing_offset", Vector3.ZERO, 0.27)
	return true


func _axe_swing(contact: Dictionary) -> void:
	var target := Vector3(0.0, -0.03, -CONTACT_REACH)
	var camera := get_parent() as Camera3D
	if camera != null and camera.current and not contact.is_empty():
		target = camera.to_local(contact["point"])
	var windup := Vector3(0.17, 0.24, 0.18)
	_swing.tween_property(self, "_swing_offset", Vector3(0.43, -0.44, 0.54), 0.19) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_swing.parallel().tween_property(self, "_swing_position", windup, 0.19) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_swing.tween_property(self, "_swing_offset", CONTACT_ROTATION, 0.135) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_swing.parallel().tween_property(self, "_swing_position",
		_grip_for_edge(target), 0.135) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_swing.tween_callback(func() -> void: impact.emit())
	_swing.tween_interval(0.047)
	_swing.tween_property(self, "_swing_offset", Vector3.ZERO, 0.235) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_swing.parallel().tween_property(self, "_swing_position", Vector3.ZERO, 0.235) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)


func confirm_contact(world_point: Vector3) -> void:
	var camera := get_parent() as Camera3D
	if not _is_axe_item(_shown_item) or camera == null or not camera.current:
		return
	_swing_position = _grip_for_edge(camera.to_local(world_point))
	rotation = _rest_rotation + CONTACT_ROTATION
	position = HAND_POSITION + _swing_position


func _grip_for_edge(target: Vector3) -> Vector3:
	var model := _models.get(_shown_item) as Node3D
	var local_edge := ItemModels.edge_for(_shown_item)
	var edge := model.transform * local_edge if model != null and local_edge != Vector3.ZERO \
		else _head.position
	var contact_pose := Basis.from_euler(_rest_rotation + CONTACT_ROTATION)
	return target - contact_pose * edge - HAND_POSITION


# Both axes share one swing animation; only their model differs.
func _is_axe_item(item_id: String) -> bool:
	return item_id == AXE_ID or item_id == PRIMITIVE_AXE_ID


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
