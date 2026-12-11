extends RefCounted
## Read-only-by-contract snapshot, in the unskinned HumanBody node's local
## coordinate space, metres, Godot Y-up. Never contains Skeleton3D or nodes.
## Fresh snapshot after animation/IK; zero dt = resample/reset without physics.
var delta_seconds: float = 0.0
var body_world_transform: Transform3D = Transform3D.IDENTITY
var rest: Dictionary[StringName, Transform3D] = {}
var pose: Dictionary[StringName, Transform3D] = {}

func capture(skeleton: Skeleton3D, body: MeshInstance3D, dt: float) -> void:
	delta_seconds = maxf(dt,0.0) if is_finite(dt) else 0.0
	body_world_transform = body.global_transform
	rest.clear()
	pose.clear()
	var to_body: Transform3D = body.global_transform.affine_inverse()*skeleton.global_transform
	for i: int in skeleton.get_bone_count():
		var name: StringName = skeleton.get_bone_name(i)
		rest[name] = to_body*skeleton.get_bone_global_rest(i)
		pose[name] = to_body*skeleton.get_bone_global_pose(i)

func skin_transform(bone: StringName) -> Transform3D:
	if not rest.has(bone) or not pose.has(bone):
		return Transform3D.IDENTITY
	return pose[bone]*rest[bone].affine_inverse()
