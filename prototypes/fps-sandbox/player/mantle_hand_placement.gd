class_name MantleHandPlacement
extends TwoBoneIK3D

const HAND_SPREAD: float = 0.21
const WRIST_HEIGHT: float = 0.055

var hand_index: int = 0
var _target: Node3D
var _pole: Node3D


func _ready() -> void:
	active = false
	influence = 0.0
	setting_count = 1
	var side := "_l" if hand_index == 0 else "_r"
	set_root_bone_name(0, "upperarm" + side)
	set_middle_bone_name(0, "lowerarm" + side)
	set_end_bone_name(0, "hand" + side)
	_target = Node3D.new()
	_pole = Node3D.new()
	add_child(_target)
	add_child(_pole)
	set_target_node(0, get_path_to(_target))
	set_pole_node(0, get_path_to(_pole))


func update_ledge(contact: Transform3D, phase_weight: float) -> void:
	if phase_weight <= 0.0:
		influence = 0.0
		active = false
		return
	var skeleton := get_skeleton()
	var sign := -1.0 if hand_index == 0 else 1.0
	var point := contact.origin + contact.basis.x * (sign * HAND_SPREAD) + Vector3.UP * WRIST_HEIGHT
	_target.global_position = point
	var shoulder := _bone_position(skeleton, get_root_bone(0))
	var elbow := _bone_position(skeleton, get_middle_bone(0))
	var wrist := _bone_position(skeleton, get_end_bone(0))
	var reach := shoulder.distance_to(elbow) + elbow.distance_to(wrist)
	var distance := shoulder.distance_to(point)
	var reachable := 1.0 - smoothstep(reach * 0.94, reach * 0.995, distance)
	var elbow_height := 0.12 if shoulder.y < contact.origin.y + 0.11 else -0.21
	_pole.global_position = shoulder + contact.basis.x * (sign * 0.32) \
		+ contact.basis.z * 0.23 + Vector3.UP * elbow_height
	# Each arm can leave contact without stretching when the other is still within reach.
	influence = reachable * phase_weight * 0.98
	active = influence > 0.001


func _bone_position(skeleton: Skeleton3D, bone: int) -> Vector3:
	return skeleton.to_global(skeleton.get_bone_global_pose(bone).origin)
