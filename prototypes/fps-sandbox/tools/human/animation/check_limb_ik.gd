extends SceneTree
## Standalone verification for HumanLimbIK. Builds a synthetic Skeleton3D,
## so it never touches imported human assets, the lab, or project settings.
## Run with:
##   godot --headless --path prototypes/fps-sandbox \
##     --script res://tools/human/animation/check_limb_ik.gd

const IK := preload("res://systems/character/animation/human_limb_ik.gd")
const CHAIN_BONES := [1, 2, 3]  # thigh, calf, foot; pelvis is the untouched parent
const POLE := Vector3(0.0, 0.0, 1.0)

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var skeleton := _make_skeleton(0.4, 0.4)
	_test_unchanged(skeleton)
	_test_reachable(skeleton)
	_test_near_fold(skeleton)
	_test_unreachable_outer(skeleton)
	_test_zero_target(skeleton)
	_test_deterministic(skeleton)
	_test_posed_parent(skeleton)
	_test_inner_unreachable()
	_test_malformed(skeleton)
	skeleton.queue_free()
	print("Limb IK: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures == 0 else 1)


func _test_unchanged(skeleton: Skeleton3D) -> void:
	_reset(skeleton)
	var ik := IK.new()
	_expect(ik.bind(skeleton, &"thigh", &"calf", &"foot"), "unchanged: bind")
	var before := _snapshot(skeleton)
	var target := skeleton.get_bone_global_pose(3).origin
	_expect(ik.solve(target, POLE), "unchanged: solve accepts current endpoint")
	_expect(_poses_equal(before, _snapshot(skeleton)), "unchanged target leaves every bone pose untouched")
	_expect(not ik.last_clamped, "unchanged target is not clamped")
	_expect(ik.last_reached_position.is_equal_approx(target), "unchanged target reports the reached endpoint")


func _test_reachable(skeleton: Skeleton3D) -> void:
	_reset(skeleton)
	var ik := IK.new()
	_expect(ik.bind(skeleton, &"thigh", &"calf", &"foot"), "reachable: bind")
	var hip := skeleton.get_bone_global_pose(1).origin
	var before_end := skeleton.get_bone_global_pose(3).basis
	var target := hip + Vector3(0.0, -0.42, 0.30)
	_expect(ik.solve(target, POLE), "reachable: solve")
	var end := skeleton.get_bone_global_pose(3).origin
	_expect(end.distance_to(target) < 1.0e-4, "reachable: endpoint reaches target")
	_expect(not ik.last_clamped, "reachable target is not clamped")
	_expect(ik.last_reached_position.distance_to(end) < 1.0e-4, "reachable: reported endpoint matches pose")
	_check_chain(skeleton, before_end, "reachable", 0.4, 0.4)
	var knee := skeleton.get_bone_global_pose(2).origin
	var axis := (end - hip).normalized()
	var side := (knee - hip) - axis * (knee - hip).dot(axis)
	_expect(side.dot(POLE) > 0.0, "reachable: knee bends toward the anatomical pole")


func _test_near_fold(skeleton: Skeleton3D) -> void:
	_reset(skeleton)
	var ik := IK.new()
	_expect(ik.bind(skeleton, &"thigh", &"calf", &"foot"), "near fold: bind")
	var hip := skeleton.get_bone_global_pose(1).origin
	var before_end := skeleton.get_bone_global_pose(3).basis
	var target := hip + Vector3(0.0, -0.02, 0.0)
	_expect(ik.solve(target, POLE), "near fold: solve")
	var end := skeleton.get_bone_global_pose(3).origin
	var knee := skeleton.get_bone_global_pose(2).origin
	_expect(end.distance_to(target) < 1.0e-4, "near fold: endpoint reaches target")
	_expect(not ik.last_clamped, "near-fold target is still reachable")
	_check_chain(skeleton, before_end, "near fold", 0.4, 0.4)
	var thigh_direction := (knee - hip).normalized()
	var calf_direction := (end - knee).normalized()
	_expect(thigh_direction.dot(calf_direction) < -0.95, "near fold: knee is close to fully folded")


func _test_unreachable_outer(skeleton: Skeleton3D) -> void:
	_reset(skeleton)
	var ik := IK.new()
	_expect(ik.bind(skeleton, &"thigh", &"calf", &"foot"), "unreachable outer: bind")
	var hip := skeleton.get_bone_global_pose(1).origin
	var before_end := skeleton.get_bone_global_pose(3).basis
	var target := hip + Vector3(0.0, -1.5, 0.0)
	_expect(ik.solve(target, POLE), "unreachable outer: solve returns a clamped pose")
	var end := skeleton.get_bone_global_pose(3).origin
	var expected := hip + Vector3(0.0, -0.8, 0.0)
	_expect(end.distance_to(expected) < 1.0e-4, "unreachable outer: reaches the straight-chain limit")
	_expect(ik.last_clamped, "unreachable outer: reports clamping")
	_check_chain(skeleton, before_end, "unreachable outer", 0.4, 0.4)


func _test_zero_target(skeleton: Skeleton3D) -> void:
	_reset(skeleton)
	var ik := IK.new()
	_expect(ik.bind(skeleton, &"thigh", &"calf", &"foot"), "zero target: bind")
	var hip := skeleton.get_bone_global_pose(1).origin
	var before_end := skeleton.get_bone_global_pose(3).basis
	_expect(ik.solve(hip, POLE), "zero target: solve stays finite")
	var end := skeleton.get_bone_global_pose(3).origin
	_expect(end.is_finite(), "zero target: finite endpoint")
	_expect(end.distance_to(hip) < 0.001,
		"zero target: bounded deterministic reach (distance %.6f, clamped %s)" % [end.distance_to(hip), str(ik.last_clamped)])
	_expect(ik.last_clamped, "zero target: reports clamping")
	_check_chain(skeleton, before_end, "zero target", 0.4, 0.4)


func _test_inner_unreachable() -> void:
	var skeleton := _make_skeleton(0.5, 0.3)
	var ik := IK.new()
	_expect(ik.bind(skeleton, &"thigh", &"calf", &"foot"), "unreachable inner: bind unequal links")
	var hip := skeleton.get_bone_global_pose(1).origin
	var before_end := skeleton.get_bone_global_pose(3).basis
	var target := hip + Vector3(0.0, -0.1, 0.0)
	_expect(ik.solve(target, POLE), "unreachable inner: solve returns a clamped pose")
	var end := skeleton.get_bone_global_pose(3).origin
	_expect(end.distance_to(hip + Vector3(0.0, -0.2, 0.0)) < 1.0e-4, "unreachable inner: reaches the folded-chain limit")
	_expect(ik.last_clamped, "unreachable inner: reports clamping")
	_check_chain(skeleton, before_end, "unreachable inner", 0.5, 0.3)
	skeleton.queue_free()


func _test_deterministic(skeleton: Skeleton3D) -> void:
	_reset(skeleton)
	var ik := IK.new()
	_expect(ik.bind(skeleton, &"thigh", &"calf", &"foot"), "deterministic: bind")
	var hip := skeleton.get_bone_global_pose(1).origin
	var target := hip + Vector3(0.02, -0.44, 0.27)
	_expect(ik.solve(target, POLE), "deterministic: first solve")
	var first := _snapshot(skeleton)
	_reset(skeleton)
	_expect(ik.solve(target, POLE), "deterministic: second solve")
	var second := _snapshot(skeleton)
	_expect(_poses_equal(first, second), "deterministic: identical input yields identical pose")
	var settled := _snapshot(skeleton)
	_expect(ik.solve(target, POLE), "deterministic: solved target is accepted again")
	_expect(_poses_equal(settled, _snapshot(skeleton)), "deterministic: solved target is idempotent")


func _test_posed_parent(skeleton: Skeleton3D) -> void:
	_reset(skeleton)
	skeleton.set_bone_pose_position(0, Vector3(0.25, 1.15, -0.05))
	skeleton.set_bone_pose_rotation(0, Quaternion(Vector3.UP, 0.35))
	skeleton.force_update_all_bone_transforms()
	var pelvis_before := skeleton.get_bone_pose(0)
	var ik := IK.new()
	_expect(ik.bind(skeleton, &"thigh", &"calf", &"foot"), "posed parent: bind")
	var hip := skeleton.get_bone_global_pose(1).origin
	var before_end := skeleton.get_bone_global_pose(3).basis
	var target := hip + Vector3(0.06, -0.40, 0.30)
	_expect(ik.solve(target, POLE), "posed parent: solve")
	var end := skeleton.get_bone_global_pose(3).origin
	_expect(end.distance_to(target) < 1.0e-4, "posed parent: endpoint reaches target")
	_expect(not ik.last_clamped, "posed parent: reachable target is not clamped")
	_check_chain(skeleton, before_end, "posed parent", 0.4, 0.4)
	_expect(skeleton.get_bone_pose(0).is_equal_approx(pelvis_before), "posed parent: ancestor pose untouched")


func _test_malformed(skeleton: Skeleton3D) -> void:
	_reset(skeleton)
	var ik := IK.new()
	var before := _snapshot(skeleton)
	_expect(not ik.solve(Vector3(0.0, 1.0, 0.0), POLE), "malformed: solve before bind is refused")
	_expect(_poses_equal(before, _snapshot(skeleton)), "malformed: unbound solve leaves the pose untouched")
	var empty: Skeleton3D = null
	_expect(not ik.bind(empty, &"thigh", &"calf", &"foot"), "malformed: null skeleton is refused")
	_expect(not ik.bind(skeleton, &"thigh", &"calf", &"missing"), "malformed: missing end bone is refused")
	_expect(not ik.bind(skeleton, &"calf", &"thigh", &"foot"), "malformed: reversed hierarchy is refused")
	_expect(not ik.bind(skeleton, &"thigh", &"calf", &"calf"), "malformed: duplicated end/middle bone is refused")
	var zero := _make_skeleton(0.0, 0.4)
	_expect(not ik.bind(zero, &"thigh", &"calf", &"foot"), "malformed: zero-length link is refused")
	zero.queue_free()
	var wrong_parent := _make_skeleton(0.4, 0.4, 1)
	_expect(not ik.bind(wrong_parent, &"thigh", &"calf", &"foot"), "malformed: non-direct end hierarchy is refused")
	wrong_parent.queue_free()


func _make_skeleton(link1: float, link2: float, foot_parent: int = 2) -> Skeleton3D:
	var skeleton := Skeleton3D.new()
	skeleton.name = "LimbIKTest"
	root.add_child(skeleton)
	skeleton.add_bone("pelvis")
	skeleton.set_bone_rest(0, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, 0.0)))
	skeleton.add_bone("thigh")
	skeleton.set_bone_parent(1, 0)
	skeleton.set_bone_rest(1, Transform3D(Basis.IDENTITY, Vector3(0.1, -0.05, 0.0)))
	skeleton.add_bone("calf")
	skeleton.set_bone_parent(2, 1)
	skeleton.set_bone_rest(2, Transform3D(Basis(Vector3.RIGHT, 0.20), Vector3(0.0, -link1, 0.0)))
	skeleton.add_bone("foot")
	skeleton.set_bone_parent(3, foot_parent)
	skeleton.set_bone_rest(3, Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0.0, -link2, 0.0)))
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	return skeleton


func _reset(skeleton: Skeleton3D) -> void:
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()


func _check_chain(skeleton: Skeleton3D, expected_end_basis: Basis, label: String, link1: float, link2: float) -> void:
	for bone: int in CHAIN_BONES:
		_expect(skeleton.get_bone_pose_position(bone).is_equal_approx(skeleton.get_bone_rest(bone).origin),
			label + ": local rest offset preserved for bone " + str(bone))
	var hip := skeleton.get_bone_global_pose(1).origin
	var knee := skeleton.get_bone_global_pose(2).origin
	var end := skeleton.get_bone_global_pose(3).origin
	_expect(absf((knee - hip).length() - link1) < 1.0e-4, label + ": thigh length preserved")
	_expect(absf((end - knee).length() - link2) < 1.0e-4, label + ": calf length preserved")
	_expect(_basis_close(expected_end_basis, skeleton.get_bone_global_pose(3).basis),
		label + ": endpoint world orientation preserved")
	_expect(hip.is_finite() and knee.is_finite() and end.is_finite(), label + ": finite joints")


func _snapshot(skeleton: Skeleton3D) -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	for bone: int in skeleton.get_bone_count():
		poses.append(skeleton.get_bone_pose(bone))
	return poses


func _poses_equal(a: Array[Transform3D], b: Array[Transform3D]) -> bool:
	if a.size() != b.size():
		return false
	for index: int in a.size():
		if not a[index].is_equal_approx(b[index]):
			return false
	return true


func _basis_close(a: Basis, b: Basis) -> bool:
	return a.x.distance_to(b.x) < 1.0e-4 and a.y.distance_to(b.y) < 1.0e-4 and a.z.distance_to(b.z) < 1.0e-4


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: ", message)
