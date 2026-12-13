extends Node3D

# Procedural right hand carrying the grenade, plus the same grip applied to the
# character rig's real finger bones in third person. Boxes keep the hand cheap:
# the point is a readable grip, not a sculpt. The rig already ships finger
# bones (thumb/index/middle/ring/pinky _01..03_r), so third person reuses them
# instead of drawing a second hand.

const SKIN := Color("b98a68")
const SLEEVE := Color("38423c")
const PALM := Vector3(0.072, 0.088, 0.030)
const FINGER := Vector3(0.0155, 0.030, 0.017)
const FINGER_GAP := 0.0012
const CURL_PROXIMAL := 1.30
const CURL_DISTAL := 1.45
const THUMB_REST := 1.25
const THUMB_CURL := 0.85
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]

var _joints: Array[Node3D] = []
var _tips: Array[Node3D] = []
var _thumb: Node3D
var _thumb_tip: Node3D
var _grip := 0.0
var _skeleton: Skeleton3D
var _bones: Array[Dictionary] = []


func _ready() -> void:
	_build()
	set_grip(0.0)


# 0 is a flat open hand, 1 closes every joint around the grenade.
func set_grip(amount: float) -> void:
	_grip = clampf(amount, 0.0, 1.0)
	for index in range(_joints.size()):
		_joints[index].rotation.x = -CURL_PROXIMAL * _grip
		_tips[index].rotation.x = -CURL_DISTAL * _grip
	if _thumb != null:
		_thumb.rotation.z = THUMB_REST - THUMB_CURL * _grip
		_thumb_tip.rotation.x = -CURL_DISTAL * 0.8 * _grip


# The avatar's own hand is already visible in third person: pose its fingers
# instead of drawing the procedural one.
func bind(player: Node3D) -> void:
	if player == null:
		return
	var visual := player.get_node_or_null("CharacterVisual")
	if visual == null:
		return
	_skeleton = visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skeleton == null:
		return
	var names: Array[String] = FINGERS.duplicate()
	names.append("thumb")
	for finger in names:
		for index in range(1, 4):
			var bone := _skeleton.find_bone(StringName("%s_%02d_r" % [finger, index]))
			if bone < 0:
				continue
			_bones.append({"bone": bone, "base": _skeleton.get_bone_pose_rotation(bone)})


func apply_skeleton_grip(amount: float) -> void:
	if _skeleton == null or _bones.is_empty() or not _skeleton.is_inside_tree():
		return
	var curl := Quaternion(Vector3.RIGHT, -CURL_PROXIMAL * 0.85 * clampf(amount, 0.0, 1.0))
	for entry in _bones:
		var base: Quaternion = entry["base"]
		_skeleton.set_bone_pose_rotation(int(entry["bone"]), base * curl)


func _build() -> void:
	var palm := _box(PALM, Vector3.ZERO, SKIN)
	palm.name = "Palm"
	var forearm := _box(Vector3(0.058, 0.058, 0.20), Vector3(0.0, -0.030, 0.112), SLEEVE)
	forearm.name = "Forearm"
	forearm.rotation.x = 0.22
	var width := FINGER.x + FINGER_GAP
	for index in range(FINGERS.size()):
		var joint := Node3D.new()
		joint.name = "%s_joint" % FINGERS[index]
		joint.position = Vector3((index - 1.5) * width, PALM.y * 0.5, -0.004)
		add_child(joint)
		_box(FINGER, Vector3(0.0, FINGER.y * 0.5, 0.0), SKIN, joint)
		var tip := Node3D.new()
		tip.name = "%s_tip" % FINGERS[index]
		tip.position = Vector3(0.0, FINGER.y, 0.0)
		joint.add_child(tip)
		_box(Vector3(FINGER.x * 0.94, FINGER.y * 0.9, FINGER.z * 0.94),
			Vector3(0.0, FINGER.y * 0.45, 0.0), SKIN, tip)
		_joints.append(joint)
		_tips.append(tip)
	# The thumb crosses the front of the palm and closes last.
	_thumb = Node3D.new()
	_thumb.name = "thumb_joint"
	_thumb.position = Vector3(-PALM.x * 0.5, 0.012, -0.004)
	_thumb.rotation = Vector3(0.0, 0.0, THUMB_REST)
	add_child(_thumb)
	_box(Vector3(FINGER.x, FINGER.y * 1.05, FINGER.z),
		Vector3(0.0, FINGER.y * 0.52, 0.0), SKIN, _thumb)
	_thumb_tip = Node3D.new()
	_thumb_tip.name = "thumb_tip"
	_thumb_tip.position = Vector3(0.0, FINGER.y * 1.05, 0.0)
	_thumb.add_child(_thumb_tip)
	_box(Vector3(FINGER.x * 0.92, FINGER.y * 0.9, FINGER.z * 0.92),
		Vector3(0.0, FINGER.y * 0.45, 0.0), SKIN, _thumb_tip)


func _box(size: Vector3, offset: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.72
	mesh.material = material
	mesh_instance.mesh = mesh
	mesh_instance.position = offset
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if parent == null:
		add_child(mesh_instance)
	else:
		parent.add_child(mesh_instance)
	return mesh_instance
