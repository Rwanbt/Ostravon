class_name LabSwimPose
extends SkeletonModifier3D
## Original procedural alternating swim stroke; model-space +Y points toward
## the head, +Z toward the front of the imported mannequin.
var stroke_speed := 1.0
var stroke_strength := 1.0
var _phase := 0.0

func _process_modification_with_delta(delta: float) -> void:
	var rig := get_skeleton()
	_phase = fposmod(_phase + delta * stroke_speed, 1.0)
	for side in 2:
		var suffix := "_l" if side == 0 else "_r"
		var sign_x := -1.0 if side == 0 else 1.0
		var angle := TAU * (_phase + side * 0.5)
		# Alternating reach/recovery, bent elbow and flutter kick.
		var reach := cos(angle)
		var lift := sin(angle)
		_aim(rig, "upperarm" + suffix, "lowerarm" + suffix,
			Vector3(sign_x * (0.25 + 0.22 * absf(lift)), reach * stroke_strength, -0.36 * lift + 0.12).normalized())
		_aim(rig, "lowerarm" + suffix, "hand" + suffix,
			Vector3(sign_x * 0.16, reach * 0.82 + 0.14, 0.40 + 0.35 * lift).normalized())
		_aim(rig, "thigh" + suffix, "calf" + suffix, Vector3(0.04 * sign_x, -1.0, 0.15 * sin(angle * 2.0 + side * PI)))
		_aim(rig, "calf" + suffix, "foot" + suffix, Vector3(0, -1.0, 0.22 * cos(angle * 2.0 + side * PI) - 0.16))

func _aim(rig: Skeleton3D, name: String, child: String, direction: Vector3) -> void:
	var index := rig.find_bone(name)
	var next := rig.find_bone(child)
	if index < 0 or next < 0:
		return
	var pose := rig.get_bone_global_pose(index)
	var current := rig.get_bone_global_pose(next).origin - pose.origin
	if current.is_zero_approx() or direction.is_zero_approx():
		return
	pose.basis = Basis(Quaternion(current.normalized(), direction.normalized())) * pose.basis
	rig.set_bone_global_pose(index, pose)
