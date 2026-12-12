extends RefCounted
## Per-avatar equipment attachment values from the FINAL fitted pose frame.
## Offsets are authored in bone-local coordinates, NOT neutral body-local
## coordinates like HumanPoseSocket. No equipment nodes or IK are owned.
const PoseFrame = preload("res://systems/character/human_pose_frame.gd")
const BONES: Dictionary[StringName,StringName] = {
	&"hand_l":&"hand_l", &"hand_r":&"hand_r", &"head":&"head",
	&"pelvis":&"pelvis", &"spine":&"spine_02", &"back":&"spine_03",
	&"spine_01":&"spine_01", &"spine_02":&"spine_02", &"spine_03":&"spine_03",
	&"neck":&"neck_01", &"shoulder_l":&"clavicle_l", &"shoulder_r":&"clavicle_r"}
const MAX_OFFSET_M: float = 1.0
const RIGID_TOLERANCE: float = 0.0001

var _offsets: Dictionary[StringName,Transform3D] = {}
var _body: Dictionary[StringName,Transform3D] = {}
var _world: Dictionary[StringName,Transform3D] = {}

func names() -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(BONES.keys())
	return result

func bone(name: StringName) -> StringName:
	return BONES.get(name,&"")

func offset(name: StringName) -> Variant:
	if not BONES.has(name):
		return null
	return _offsets.get(name,Transform3D.IDENTITY)

## A successful edit invalidates all published values until update().
## Rejected edits leave the existing configuration and snapshot unchanged.
func set_offset(name: StringName, value: Transform3D) -> bool:
	if not BONES.has(name) or not _rigid_offset(value):
		return false
	_offsets[name] = value
	clear()
	return true

func reset_offsets() -> void:
	_offsets.clear()
	clear()

func clear() -> void:
	_body.clear()
	_world.clear()

func is_valid() -> bool:
	return _body.size()==BONES.size() and _world.size()==BONES.size()

func has_socket(name: StringName) -> bool:
	return is_valid() and _body.has(name)

## Missing/invalid snapshots never return an identity fallback or old pose.
func body_transform(name: StringName) -> Variant:
	return _body.get(name) if is_valid() else null

func world_transform(name: StringName) -> Variant:
	return _world.get(name) if is_valid() else null

## Transactional output: either every named socket is available or none.
## Copy values rather than retaining a mutable PoseFrame reference.
func update(frame: PoseFrame) -> bool:
	clear()
	if frame==null or not _valid_transform(frame.body_world_transform):
		return false
	var body: Dictionary[StringName,Transform3D] = {}
	var world: Dictionary[StringName,Transform3D] = {}
	for name: StringName in BONES:
		var joint: StringName = BONES[name]
		if not frame.pose.has(joint) or not _valid_transform(frame.pose[joint]):
			return false
		var local: Transform3D = frame.pose[joint]*_offsets.get(name,Transform3D.IDENTITY)
		var global: Transform3D = frame.body_world_transform*local
		if not _valid_transform(local) or not _valid_transform(global):
			return false
		body[name] = local
		world[name] = global
	_body = body
	_world = world
	return true

static func _valid_transform(value: Transform3D) -> bool:
	var determinant: float = value.basis.determinant()
	return value.is_finite() and is_finite(determinant) and absf(determinant)>0.00000001

static func _rigid_offset(value: Transform3D) -> bool:
	if not _valid_transform(value) or value.origin.length()>MAX_OFFSET_M:
		return false
	var basis: Basis = value.basis
	return absf(basis.determinant()-1.0)<=RIGID_TOLERANCE and absf(basis.x.length_squared()-1.0)<=RIGID_TOLERANCE and absf(basis.y.length_squared()-1.0)<=RIGID_TOLERANCE and absf(basis.z.length_squared()-1.0)<=RIGID_TOLERANCE and absf(basis.x.dot(basis.y))<=RIGID_TOLERANCE and absf(basis.x.dot(basis.z))<=RIGID_TOLERANCE and absf(basis.y.dot(basis.z))<=RIGID_TOLERANCE
