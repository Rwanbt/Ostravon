class_name GunplaySupportHandPose
extends TwoBoneIK3D

var side: StringName = &"l"
var _target: Node3D
var _pole: Node3D


func _ready() -> void:
	active = false
	influence = 0.0
	setting_count = 1
	set_root_bone_name(0, StringName("upperarm_" + side))
	set_middle_bone_name(0, StringName("lowerarm_" + side))
	set_end_bone_name(0, StringName("hand_" + side))
	_target = Node3D.new()
	_pole = Node3D.new()
	add_child(_target)
	add_child(_pole)
	set_target_node(0, get_path_to(_target))
	set_pole_node(0, get_path_to(_pole))


## Keep the punch inside the IK solver's full-influence reach.
func punch(direction: Vector3, pole: Vector3, extension: float, weight: float) -> void:
	track(punch_target(direction, extension), pole, weight)


func punch_target(direction: Vector3, extension: float) -> Vector3:
	var skeleton := get_skeleton()
	var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(get_root_bone(0)).origin)
	var elbow := skeleton.to_global(skeleton.get_bone_global_pose(get_middle_bone(0)).origin)
	var wrist := skeleton.to_global(skeleton.get_bone_global_pose(get_end_bone(0)).origin)
	var reach := shoulder.distance_to(elbow) + elbow.distance_to(wrist)
	return shoulder + direction.normalized() * reach * extension


func track(point: Vector3, pole: Vector3, weight: float) -> void:
	var skeleton := get_skeleton()
	var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(get_root_bone(0)).origin)
	var elbow := skeleton.to_global(skeleton.get_bone_global_pose(get_middle_bone(0)).origin)
	var wrist := skeleton.to_global(skeleton.get_bone_global_pose(get_end_bone(0)).origin)
	var reach := shoulder.distance_to(elbow) + elbow.distance_to(wrist)
	var reachable := 1.0 - smoothstep(reach * 0.92, reach * 0.995, shoulder.distance_to(point))
	_target.global_position = point
	_pole.global_position = pole
	influence = reachable * weight
	active = influence > 0.001
