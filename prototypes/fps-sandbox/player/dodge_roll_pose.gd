class_name DodgeRollPose
extends RefCounted
## Presentation-only tuck for the dodge roll. The roll has no authored clip:
## this helper curls the mannequin into a ball so the somersault reads as a body
## rolling on the ground instead of a standing body spinning. The character
## visual owns the rotation and the grounded pivot height and calls apply() right
## after advancing the animation, so the curl lands on top of the animated pose.
##
## Skeleton space is the mannequin's own: +Y toward the head, +Z out of the
## chest. Directions are absolute aims for the bone's child, applied parent
## first so each aim sees the already-curled parent.

const MIN_WEIGHT: float = 0.001

## Sagittal tuck targets, from the hips to the head and down the legs.
const TUCK_AIMS: Array[Dictionary] = [
	{"bone": &"spine_01", "child": &"spine_02", "direction": Vector3(0.0, 0.82, 0.57)},
	{"bone": &"spine_02", "child": &"spine_03", "direction": Vector3(0.0, 0.48, 0.88)},
	{"bone": &"spine_03", "child": &"neck_01", "direction": Vector3(0.0, 0.22, 0.98)},
	{"bone": &"neck_01", "child": &"Head", "direction": Vector3(0.0, -0.20, 0.98)},
	{"bone": &"thigh_l", "child": &"calf_l", "direction": Vector3(0.0, 0.26, 0.97)},
	{"bone": &"calf_l", "child": &"foot_l", "direction": Vector3(0.0, 0.62, -0.78)},
	{"bone": &"foot_l", "child": &"ball_l", "direction": Vector3(0.0, -0.30, -0.95)},
	{"bone": &"thigh_r", "child": &"calf_r", "direction": Vector3(0.0, 0.26, 0.97)},
	{"bone": &"calf_r", "child": &"foot_r", "direction": Vector3(0.0, 0.62, -0.78)},
	{"bone": &"foot_r", "child": &"ball_r", "direction": Vector3(0.0, -0.30, -0.95)},
]

## Arm curl directions in skeleton space, mirrored by the rig's own side sign.
## The imported left shoulder is +X, so the inward component is -sign.
const UPPER_ARM_AIM := Vector3(-0.25, -0.75, 0.60)
const LOWER_ARM_AIM := Vector3(-0.25, -0.85, -0.45)

static func apply(rig: Skeleton3D, weight: float) -> void:
	if rig == null or weight <= MIN_WEIGHT:
		return
	for aim in TUCK_AIMS:
		_aim(rig, aim.bone, aim.child, aim.direction, weight)
	var chest := rig.find_bone(&"spine_03")
	if chest < 0:
		return
	for side in 2:
		var suffix := "_l" if side == 0 else "_r"
		var shoulder := rig.find_bone("upperarm" + suffix)
		if shoulder < 0:
			continue
		# The imported left shoulder is +X, so the sign comes from the pose.
		var sign_x := signf(rig.get_bone_global_pose(shoulder).origin.x
			- rig.get_bone_global_pose(chest).origin.x)
		if is_zero_approx(sign_x):
			sign_x = 1.0
		var upper := Vector3(UPPER_ARM_AIM.x * sign_x, UPPER_ARM_AIM.y, UPPER_ARM_AIM.z)
		var lower := Vector3(LOWER_ARM_AIM.x * sign_x, LOWER_ARM_AIM.y, LOWER_ARM_AIM.z)
		_aim(rig, "upperarm" + suffix, "lowerarm" + suffix, upper, weight)
		_aim(rig, "lowerarm" + suffix, "hand" + suffix, lower, weight)
		# The hand follows the forearm so the fingers do not splay out of the ball.
		_aim(rig, "hand" + suffix, "middle_01" + suffix, lower, weight)


static func _aim(rig: Skeleton3D, bone: StringName, child: StringName,
		direction: Vector3, weight: float) -> void:
	var index := rig.find_bone(bone)
	var next := rig.find_bone(child)
	if index < 0 or next < 0:
		return
	var pose := rig.get_bone_global_pose(index)
	var current := rig.get_bone_global_pose(next).origin - pose.origin
	if current.is_zero_approx() or direction.is_zero_approx():
		return
	var target := Basis(Quaternion(current.normalized(), direction.normalized())) * pose.basis
	var blended := pose.basis.get_rotation_quaternion().slerp(
		target.get_rotation_quaternion(), weight)
	rig.set_bone_global_pose(index, Transform3D(Basis(blended), pose.origin))
