extends RefCounted
## Local-pose crossfade between two HumanPoseFrame snapshots.
##
## The frames are body-local snapshots; this module converts them to skeleton-local
## poses, blends the local origin (lerp) and local rotation (shortest-arc slerp), and
## applies the result to the existing Skeleton3D. Blending locally keeps every bone's
## rest offset instead of stretching limbs that a global-space interpolation would
## produce. Scale is fixed to one, matching the retarget contract.
##
## No retarget, clip, contact or sole logic lives here. Callers publish the final pose
## through HumanAppearance after this returns true.

const MIN_WEIGHT := 0.0
const MAX_WEIGHT := 1.0


## Blends frame_a (weight 0) toward frame_b (weight 1) and applies the result.
## Returns false without touching the skeleton for invalid frames, a missing
## bone or parent transform, a non-finite transform, or a non-finite weight.
## Every required transform is checked before the first bone is written.
func apply(skeleton: Skeleton3D, body: MeshInstance3D, frame_a: RefCounted,
		frame_b: RefCounted, weight: float) -> bool:
	if skeleton == null or body == null or frame_a == null or frame_b == null:
		return false
	if not is_instance_valid(skeleton) or not is_instance_valid(body):
		return false
	if not is_finite(weight):
		return false
	var bone_count := skeleton.get_bone_count()
	if bone_count <= 0:
		return false
	var pose_a: Dictionary = frame_a.pose
	var pose_b: Dictionary = frame_b.pose
	if pose_a.size() != bone_count or pose_b.size() != bone_count:
		return false
	var to_skeleton := skeleton.global_transform.affine_inverse() * body.global_transform
	var local_a: Array[Transform3D] = []
	var local_b: Array[Transform3D] = []
	for index: int in bone_count:
		var name := skeleton.get_bone_name(index)
		if not pose_a.has(name) or not pose_b.has(name):
			return false
		var frame_a_transform: Transform3D = pose_a[name]
		var frame_b_transform: Transform3D = pose_b[name]
		if not _transform_is_finite(frame_a_transform) or not _transform_is_finite(frame_b_transform):
			return false
		var parent := skeleton.get_bone_parent(index)
		if parent >= 0:
			var parent_name := skeleton.get_bone_name(parent)
			if not pose_a.has(parent_name) or not pose_b.has(parent_name):
				return false
			var parent_a_transform: Transform3D = pose_a[parent_name]
			var parent_b_transform: Transform3D = pose_b[parent_name]
			if not _transform_is_finite(parent_a_transform) \
					or not _transform_is_finite(parent_b_transform):
				return false
		local_a.append(_local_pose(pose_a, name, parent, skeleton, to_skeleton))
		local_b.append(_local_pose(pose_b, name, parent, skeleton, to_skeleton))
	var clamped := clampf(weight, MIN_WEIGHT, MAX_WEIGHT)
	for index: int in bone_count:
		var local := local_a[index].interpolate_with(local_b[index], clamped)
		skeleton.set_bone_pose_position(index, local.origin)
		skeleton.set_bone_pose_rotation(index, local.basis.get_rotation_quaternion())
		skeleton.set_bone_pose_scale(index, Vector3.ONE)
	skeleton.force_update_all_bone_transforms()
	return true


func _local_pose(pose: Dictionary, name: StringName, parent: int,
		skeleton: Skeleton3D, to_skeleton: Transform3D) -> Transform3D:
	var global: Transform3D = to_skeleton * (pose[name] as Transform3D)
	if parent < 0:
		return global
	var parent_name := skeleton.get_bone_name(parent)
	var parent_global: Transform3D = to_skeleton * (pose[parent_name] as Transform3D)
	return parent_global.affine_inverse() * global


func _transform_is_finite(value: Transform3D) -> bool:
	return value.origin.is_finite() and value.basis.x.is_finite() \
		and value.basis.y.is_finite() and value.basis.z.is_finite()
