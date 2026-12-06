class_name GunplayLookPose
extends SkeletonModifier3D

var pitch: float = 0.0
var world_right := Vector3.RIGHT


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	var bone := skeleton.find_bone(&"spine_03")
	if bone < 0:
		return
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone))
	var axis := (skeleton.global_basis * parent.basis).inverse() * world_right
	var orientation := Quaternion(axis.normalized(), pitch)
	skeleton.set_bone_pose_rotation(bone, orientation * skeleton.get_bone_pose_rotation(bone))
