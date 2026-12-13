extends Node3D

# Grenade carried in the right hand. The draw raises the arm and closes the
# fingers on the grenade, the throw winds it back before releasing it, and the
# empty hand drops out of view. This node animates the view and never owns the
# stack: the inventory decides when a grenade is consumed.

signal released

const ItemModels = preload("res://systems/inventory/item_models.gd")
const GrenadeHand = preload("res://ui/inventory/grenade_hand.gd")
const LabThrow = preload("res://systems/inventory/lab_throw.gd")

const ITEM_IDS: Array[String] = ["lab_frag_grenade", "lab_smoke_grenade"]
# Fallback for the hand view: the catalogue may not know the grenades yet, but
# the authored GLBs are already versioned next to the other lab objects.
const MODEL_PATHS: Dictionary = {
	"lab_frag_grenade": "res://assets/objects/lab_frag_grenade.glb",
	"lab_smoke_grenade": "res://assets/objects/lab_smoke_grenade.glb",
}
## Visual height of a carried grenade in metres (Godot unit = one metre).
const TARGET_HEIGHT := 0.13
const HAND_POSITION := Vector3(0.26, -0.26, -0.44)
const REST_ROTATION := Vector3(0.10, -0.30, 0.16)
const STOWED_OFFSET := Vector3(0.02, -0.42, 0.10)
const MODEL_ROTATION := Vector3(0.0, 1.2, 0.35)
const GRIP_OFFSET := Vector3(-0.027, 0.034, -0.045)
const DRAW_TIME := 0.38
const THROW_WINDUP := 0.16
const THROW_RELEASE := 0.13
const THROW_RETURN := 0.24

var _models: Dictionary[String, Node3D] = {}
var _shown := ""
var _offset := Vector3.ZERO
var _spin := Vector3.ZERO
var _grip := 0.0
var _tween: Tween
var _hand: GrenadeHand
var _grip_anchor: Node3D
var _camera: Camera3D
var _skeleton: Skeleton3D
var _wrist_bone := -1
var _idle_time := 0.0


func _ready() -> void:
	position = HAND_POSITION + STOWED_OFFSET
	rotation = REST_ROTATION
	_build_hand()
	_bind_rig()
	_load_models()
	hide()


func _process(delta: float) -> void:
	if not visible:
		return
	_idle_time += delta
	var first_person := _camera == null or _camera.current
	if first_person:
		# A slow breathing offset keeps the hand from looking welded to the eye.
		var bob := Vector3(0.0, sin(_idle_time * 2.2) * 0.004, 0.0)
		position = HAND_POSITION + _offset + bob
		rotation = REST_ROTATION + _spin
		_hand.visible = true
		_hand.set_grip(_grip)
		return
	_hand.visible = false
	_follow_wrist()
	_hand.apply_skeleton_grip(_grip)


# What the player carries, chosen by the inventory. An empty id empties the hand.
func present(item_id: String) -> void:
	if item_id == _shown:
		return
	_stop()
	_shown = item_id
	_offset = Vector3.ZERO
	_spin = Vector3.ZERO
	_grip = 0.0
	var model := _models.get(item_id) as Node3D
	for id: String in _models:
		_models[id].visible = _models[id] == model
	if _hand != null:
		_hand.visible = true
		_hand.set_grip(0.0)
	if model == null:
		hide()
		return
	show()


# Raises the arm and closes the fingers on the grenade.
func play_draw() -> void:
	if not visible:
		return
	_stop()
	_offset = STOWED_OFFSET
	_spin = Vector3(-0.55, 0.10, -0.35)
	_grip = 0.0
	_hand.set_grip(0.0)
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.set_parallel(true)
	_tween.tween_property(self, "_offset", Vector3.ZERO, DRAW_TIME) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "_spin", Vector3.ZERO, DRAW_TIME) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	# The hand closes only once the grenade has reached the palm.
	_tween.tween_property(self, "_grip", 1.0, DRAW_TIME * 0.7) \
		.set_delay(DRAW_TIME * 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


# Windup, release, then the empty hand returns to rest. `released` fires at the
# release instant so the inventory removes the stack exactly then.
func play_throw() -> bool:
	if not visible or (_tween != null and _tween.is_running()):
		return false
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.tween_property(self, "_offset", Vector3(0.02, 0.09, 0.16), THROW_WINDUP) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(self, "_spin", Vector3(0.75, 0.0, 0.25), THROW_WINDUP)
	_tween.parallel().tween_property(self, "_grip", 1.0, THROW_WINDUP)
	_tween.tween_property(self, "_offset", Vector3(-0.06, 0.02, -0.30), THROW_RELEASE) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.parallel().tween_property(self, "_spin", Vector3(-0.45, 0.15, -0.30), THROW_RELEASE)
	_tween.parallel().tween_property(self, "_grip", 0.0, THROW_RELEASE)
	_tween.tween_callback(_release)
	_tween.tween_property(self, "_offset", STOWED_OFFSET, THROW_RETURN) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(self, "_spin", Vector3.ZERO, THROW_RETURN)
	_tween.tween_callback(hide)
	return true


# Spawns the thrown body from the visible model. The duplicate keeps the model's
# rotation and scale, so the grenade leaves the hand at its carried size. Safe to
# call again: a model already released is hidden and refuses a second spawn.
func launch() -> bool:
	var model := _models.get(_shown) as Node3D
	if model == null or not model.visible or not model.is_inside_tree():
		return false
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return false
	if not LabThrow.spawn(camera, model, _shown):
		return false
	model.hide()
	_shown = ""
	return true


func _release() -> void:
	var model := _models.get(_shown) as Node3D
	released.emit()
	if _shown.is_empty():
		model.hide()
	else:
		play_draw()


func _stop() -> void:
	if _tween != null and _tween.is_running():
		_tween.kill()


func _build_hand() -> void:
	_hand = GrenadeHand.new()
	_hand.name = "Hand"
	add_child(_hand)
	_grip_anchor = Node3D.new()
	_grip_anchor.name = "Grip"
	_grip_anchor.position = GRIP_OFFSET
	add_child(_grip_anchor)


# The character rig already drives third-person placement: the view rides the
# right wrist and the real fingers close on the grenade.
func _bind_rig() -> void:
	_camera = get_parent() as Camera3D
	if _camera == null:
		return
	var actor: Node = _camera.get_parent()
	while actor != null and not actor is CharacterBody3D:
		actor = actor.get_parent()
	if actor == null:
		return
	var character := actor as Node3D
	var visual := character.get_node_or_null("CharacterVisual")
	if visual == null:
		return
	_skeleton = visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skeleton != null:
		_wrist_bone = _skeleton.find_bone(&"hand_r")
	_hand.bind(character)


func _follow_wrist() -> void:
	if _skeleton == null or _wrist_bone < 0 or not _skeleton.is_inside_tree():
		return
	var wrist := _skeleton.global_transform * _skeleton.get_bone_global_pose(_wrist_bone)
	global_transform = Transform3D(wrist.basis.orthonormalized(), wrist.origin)


func _load_models() -> void:
	for item_id: String in ITEM_IDS:
		var scene := _scene_for(item_id)
		if scene == null:
			continue
		var glb := scene.instantiate() as Node3D
		if glb == null:
			continue
		# The spawn helper duplicates this node and zeroes its position, so the
		# wrapper is centred on its own origin and carries only rotation and size.
		var wrapper := Node3D.new()
		wrapper.name = item_id
		wrapper.rotation = MODEL_ROTATION
		wrapper.add_child(glb)
		_fit(glb)
		_grip_anchor.add_child(wrapper)
		wrapper.visible = false
		_models[item_id] = wrapper


func _scene_for(item_id: String) -> PackedScene:
	var scene := ItemModels.scene_for(item_id)
	if scene != null:
		return scene
	var path := str(MODEL_PATHS.get(item_id, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as PackedScene


# Centre the authored model on its wrapper and scale it to a carried size. The
# authored root keeps its own scale, so the imported transforms stay untouched.
func _fit(glb: Node3D) -> void:
	var bounds := _local_bounds(glb)
	var base := glb.scale
	var height := maxf(bounds.size.y * base.y, 0.0001)
	glb.scale = base * (TARGET_HEIGHT / height)
	glb.position = -bounds.get_center() * glb.scale


# Bounds in the model's own space: the node is not necessarily in a tree while
# it is being fitted.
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
