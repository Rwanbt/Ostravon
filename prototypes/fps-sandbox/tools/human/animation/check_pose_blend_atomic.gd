extends SceneTree
## Focused atomicity check for HumanPoseBlend.
##
## Reproduces the same-size wrong-key failure: a frame carries the expected
## number of pose entries but one required bone name is absent and replaced by
## an unrelated key. apply() must return false before mutating any bone.
## Also covers a non-finite transform and a non-finite weight, plus a valid
## blend sanity case.
##
## No lab, asset, retarget or groom dependency. Run:
##   godot --headless --path prototypes/fps-sandbox \
##     --script res://tools/human/animation/check_pose_blend_atomic.gd

const PoseFrame = preload("res://systems/character/human_pose_frame.gd")
const PoseBlend = preload("res://systems/character/animation/human_pose_blend.gd")

const BONE_NAMES: Array[StringName] = [&"root", &"middle", &"tip"]

var checks: int = 0
var failures: int = 0
var _skeleton: Skeleton3D
var _body: MeshInstance3D
var _blend: RefCounted


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_skeleton = Skeleton3D.new()
	for index: int in BONE_NAMES.size():
		_skeleton.add_bone(BONE_NAMES[index])
		_skeleton.set_bone_rest(index, Transform3D(Basis.IDENTITY,
			Vector3(0.0, 0.0 if index == 0 else 1.0, 0.0)))
		if index > 0:
			_skeleton.set_bone_parent(index, index - 1)
	_skeleton.reset_bone_poses()
	root.add_child(_skeleton)
	_body = MeshInstance3D.new()
	_body.name = "Body"
	root.add_child(_body)
	_skeleton.global_transform = Transform3D.IDENTITY
	_body.global_transform = Transform3D.IDENTITY
	_blend = PoseBlend.new()

	_check_valid_blend()
	_check_wrong_key(true)
	_check_wrong_key(false)
	_check_non_finite_transform()
	_check_non_finite_weight()

	print("Pose blend atomic: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures == 0 else 1)


func _check_valid_blend() -> void:
	_set_distinct_pose()
	var before := _snapshot()
	var frame_a := _pose_frame(1.0)
	var frame_b := _pose_frame(2.0)
	var applied: bool = _blend.apply(_skeleton, _body, frame_a, frame_b, 0.5)
	_expect(applied, "valid: complete frames apply")
	var after := _snapshot()
	_expect(_poses_finite(after), "valid: applied poses are finite")
	_expect(not _poses_equal(before, after), "valid: blend changes the pose")


func _check_wrong_key(frame_a_is_broken: bool) -> void:
	var frame_a := _pose_frame(1.0)
	var frame_b := _pose_frame(2.0)
	var broken: RefCounted = frame_a if frame_a_is_broken else frame_b
	var missing: StringName = &"middle"
	var replacement: StringName = &"unexpected_bone"
	var value: Transform3D = broken.pose[missing]
	broken.pose.erase(missing)
	broken.pose[replacement] = value
	_expect(frame_a.pose.size() == BONE_NAMES.size() and frame_b.pose.size() == BONE_NAMES.size(),
		"same-size wrong key: both frames keep the expected entry count")

	_set_distinct_pose()
	var before := _snapshot()
	var applied: bool = _blend.apply(_skeleton, _body, frame_a, frame_b, 0.5)
	var label := "frame_a" if frame_a_is_broken else "frame_b"
	_expect(not applied, label + " same-size wrong key: apply returns false")
	_expect(_poses_equal(before, _snapshot()),
		label + " same-size wrong key: failed apply leaves every bone untouched")


func _check_non_finite_transform() -> void:
	var frame_a := _pose_frame(1.0)
	var frame_b := _pose_frame(2.0)
	frame_b.pose[&"middle"] = Transform3D(Basis.IDENTITY, Vector3(INF, 0.0, 0.0))

	_set_distinct_pose()
	var before := _snapshot()
	var applied: bool = _blend.apply(_skeleton, _body, frame_a, frame_b, 0.5)
	_expect(not applied, "non-finite transform: apply returns false")
	_expect(_poses_equal(before, _snapshot()),
		"non-finite transform: failed apply leaves every bone untouched")


func _check_non_finite_weight() -> void:
	var frame_a := _pose_frame(1.0)
	var frame_b := _pose_frame(2.0)

	_set_distinct_pose()
	var before := _snapshot()
	var applied: bool = _blend.apply(_skeleton, _body, frame_a, frame_b, NAN)
	_expect(not applied, "non-finite weight: apply returns false")
	_expect(_poses_equal(before, _snapshot()),
		"non-finite weight: failed apply leaves every bone untouched")


func _pose_frame(seed: float) -> RefCounted:
	var frame := PoseFrame.new()
	var root_pose := Transform3D(
		Basis.from_euler(Vector3(0.21 * seed, -0.17 * seed, 0.09 * seed)),
		Vector3(0.02 * seed, 0.0, -0.01 * seed))
	var middle_pose := root_pose * Transform3D(
		Basis.from_euler(Vector3(-0.31 * seed, 0.12 * seed, 0.0)),
		Vector3(0.0, 1.0, 0.0))
	var tip_pose := middle_pose * Transform3D(
		Basis.from_euler(Vector3(0.14 * seed, 0.23 * seed, -0.06 * seed)),
		Vector3(0.0, 1.0, 0.0))
	frame.pose[&"root"] = root_pose
	frame.pose[&"middle"] = middle_pose
	frame.pose[&"tip"] = tip_pose
	return frame


func _set_distinct_pose() -> void:
	_skeleton.reset_bone_poses()
	_skeleton.set_bone_pose_position(0, Vector3(0.1, 0.2, -0.1))
	_skeleton.set_bone_pose_rotation(0, Quaternion(Vector3.UP, 0.6))
	_skeleton.set_bone_pose_rotation(1, Quaternion(Vector3.RIGHT, -0.4))
	_skeleton.force_update_all_bone_transforms()


func _snapshot() -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	for index: int in _skeleton.get_bone_count():
		poses.append(_skeleton.get_bone_pose(index))
	return poses


func _poses_equal(first: Array[Transform3D], second: Array[Transform3D]) -> bool:
	if first.size() != second.size():
		return false
	for index: int in first.size():
		if not first[index].is_equal_approx(second[index]):
			return false
	return true


func _poses_finite(poses: Array[Transform3D]) -> bool:
	for pose: Transform3D in poses:
		if not pose.origin.is_finite():
			return false
		if not pose.basis.x.is_finite() or not pose.basis.y.is_finite() \
				or not pose.basis.z.is_finite():
			return false
	return true


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)
