extends SkeletonModifier3D

var accent := Vector3.ZERO
var pose_basis := Basis.IDENTITY
var support_shift := Vector3.ZERO


func _process_modification_with_delta(_delta: float) -> void:
	if accent.is_zero_approx():
		return
	var skeleton := get_skeleton()
	var frame := skeleton.global_basis.inverse() * pose_basis
	if not support_shift.is_zero_approx():
		_shift_support(skeleton, frame * support_shift)
	for bone_name: StringName in [&"spine_01", &"spine_02", &"spine_03"]:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var parent := skeleton.get_bone_parent(bone)
		var parent_basis := skeleton.get_bone_global_pose(parent).basis.orthonormalized()
		var offset := frame * Basis.from_euler(accent / 3.0) * frame.inverse()
		var local := (parent_basis.inverse() * offset * parent_basis).orthonormalized()
		skeleton.set_bone_pose_rotation(bone,
			local.get_rotation_quaternion() * skeleton.get_bone_pose_rotation(bone))


func _shift_support(skeleton: Skeleton3D, shift: Vector3) -> void:
	var pelvis := skeleton.find_bone(&"pelvis")
	var left := skeleton.find_bone(&"foot_l")
	var right := skeleton.find_bone(&"foot_r")
	var left_pose := skeleton.get_bone_global_pose(left)
	var right_pose := skeleton.get_bone_global_pose(right)
	var pelvis_pose := skeleton.get_bone_global_pose(pelvis)
	pelvis_pose.origin += shift
	skeleton.set_bone_global_pose(pelvis, pelvis_pose)
	_pin_foot(skeleton, left, left_pose)
	_pin_foot(skeleton, right, right_pose)


func _pin_foot(skeleton: Skeleton3D, foot: int, goal: Transform3D) -> void:
	var calf := skeleton.get_bone_parent(foot)
	var thigh := skeleton.get_bone_parent(calf)
	var hip := skeleton.get_bone_global_pose(thigh).origin
	var knee := skeleton.get_bone_global_pose(calf).origin
	var ankle := skeleton.get_bone_global_pose(foot).origin
	var upper := hip.distance_to(knee)
	var lower := knee.distance_to(ankle)
	var axis := hip.direction_to(goal.origin)
	var distance := clampf(hip.distance_to(goal.origin), absf(upper - lower) + 0.001, upper + lower - 0.001)
	var bend := knee - hip
	bend = (bend - axis * bend.dot(axis)).normalized()
	if bend.is_zero_approx():
		return
	var along := (upper * upper - lower * lower + distance * distance) / (2.0 * distance)
	var solved_knee := hip + axis * along + bend * sqrt(maxf(0.0, upper * upper - along * along))
	_aim_bone(skeleton, thigh, knee - hip, solved_knee - hip)
	var new_knee := skeleton.get_bone_global_pose(calf).origin
	var new_ankle := skeleton.get_bone_global_pose(foot).origin
	_aim_bone(skeleton, calf, new_ankle - new_knee, hip + axis * distance - new_knee)
	goal.origin = skeleton.get_bone_global_pose(foot).origin
	skeleton.set_bone_global_pose(foot, goal)


func _aim_bone(skeleton: Skeleton3D, bone: int, from: Vector3, to: Vector3) -> void:
	var pose := skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(Quaternion(from.normalized(), to.normalized())) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)
