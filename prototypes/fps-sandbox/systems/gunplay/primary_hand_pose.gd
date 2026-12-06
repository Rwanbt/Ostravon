class_name GunplayPrimaryHandPose
extends SkeletonModifier3D

var target_basis := Basis.IDENTITY


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	var wrist := skeleton.find_bone(&"hand_r")
	if wrist < 0:
		return
	var forearm := skeleton.get_bone_global_pose(skeleton.get_bone_parent(wrist))
	var parent_basis := skeleton.global_basis * forearm.basis
	var local_target := (parent_basis.inverse() * target_basis).orthonormalized()
	skeleton.set_bone_pose_rotation(wrist, local_target.get_rotation_quaternion())

