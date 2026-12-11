extends SceneTree
## Isolated anatomy-only wrist orientation experiment on the real V8 human.
##
## For every exact probe morphology and both arms:
##   1. solve position-only hand IK (world-preserved endpoint orientation);
##   2. record the endpoint and hand basis;
##   3. replace the hand local rotation with the forearm-relative rest rotation;
##   4. verify the endpoint did not move and measure the angular wrist change.
##
## No lab, gameplay, weapon, runtime file or shared contract is touched.

const DNA := preload("res://systems/character/human_dna.gd")
const Appearance := preload("res://systems/character/human_appearance.gd")
const LimbIK := preload("res://systems/character/animation/human_limb_ik.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")

const VARIANTS := [
	{"name": "neutral", "values": {}},
	{"name": "short_feminine", "values": {"gender": -0.55, "height": -0.65, "weight": 0.45}},
	{"name": "tall_muscular", "values": {"height": 0.55, "muscle": 0.7, "shoulders": 0.5}},
	{"name": "tall_extreme", "values": {"height": 1.0}},
]
const SIDES := {
	"left": {"root": &"upperarm_l", "middle": &"lowerarm_l", "end": &"hand_l"},
	"right": {"root": &"upperarm_r", "middle": &"lowerarm_r", "end": &"hand_r"},
}
const TARGET_FRACTION := 0.6
const EPSILON := 0.00001
const ANGLE_EPSILON_DEG := 0.01

var checks: int = 0
var failures: int = 0
var _appearance: RefCounted
var _model: Node3D
var _skeleton: Skeleton3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_appearance = Appearance.new()
	_model = MODEL.instantiate()
	root.add_child(_model)
	if not _appearance.bind_model(_model):
		_fail("cannot bind the canonical human")
		return
	_skeleton = _appearance.adaptive_rig.skeleton
	for variant: Dictionary in VARIANTS:
		var dna: RefCounted = DNA.new()
		for key: String in variant["values"]:
			dna.set_morph(key, variant["values"][key])
		if not _appearance.apply(dna):
			_expect(false, variant["name"] + ": morphology applies")
			continue
		_reset_rest()
		print("WRIST variant=", variant["name"], " height=", variant["values"].get("height", 0.0))
		for side: String in SIDES:
			_test_side(side, variant["name"])
	print("Wrist orientation: %d passed, %d failed" % [checks - failures, failures])
	_cleanup()
	quit(0 if failures == 0 else 1)


func _test_side(side: String, variant_name: String) -> void:
	_reset_rest()
	var chain := _chain_indices(side)
	var ik: RefCounted = LimbIK.new()
	var chain_names: Dictionary = SIDES[side]
	if not ik.bind(_skeleton, chain_names["root"], chain_names["middle"], chain_names["end"]):
		_expect(false, variant_name + " " + side + ": IK chain binds")
		return
	var shoulder := _skeleton.get_bone_global_pose(chain[0]).origin
	var elbow := _skeleton.get_bone_global_pose(chain[1]).origin
	var hand := _skeleton.get_bone_global_pose(chain[2]).origin
	var direction := (hand - shoulder).normalized()
	var reach: float = ik.link_lengths().x + ik.link_lengths().y
	var target := shoulder + direction * reach * TARGET_FRACTION
	var before := _snapshot()
	var before_hand_basis: Basis = _skeleton.get_bone_global_pose(chain[2]).basis
	var label := variant_name + " " + side
	_expect(ik.solve(target, elbow - shoulder), label + ": position-only IK solves")
	_expect(not ik.last_clamped, label + ": target is reachable")
	var endpoint_a := _skeleton.get_bone_global_pose(chain[2]).origin
	var basis_a: Basis = _skeleton.get_bone_global_pose(chain[2]).basis
	_expect(endpoint_a.distance_to(target) < EPSILON, label + ": endpoint reaches the marker")
	_expect(_bases_close(basis_a, before_hand_basis), label + ": world hand orientation is preserved")
	_check_chain_rest_and_isolation(chain, before, label + " after position-only IK")
	var rest_local := _skeleton.get_bone_rest(chain[2])
	var parent := _skeleton.get_bone_parent(chain[2])
	var parent_global := _skeleton.get_bone_global_pose(parent)
	var expected_basis := (parent_global * rest_local).basis
	_skeleton.set_bone_pose_position(chain[2], rest_local.origin)
	_skeleton.set_bone_pose_rotation(chain[2], rest_local.basis.get_rotation_quaternion())
	_skeleton.set_bone_pose_scale(chain[2], Vector3.ONE)
	_skeleton.force_update_all_bone_transforms()
	var endpoint_b := _skeleton.get_bone_global_pose(chain[2]).origin
	var basis_b: Basis = _skeleton.get_bone_global_pose(chain[2]).basis
	var endpoint_delta := endpoint_a.distance_to(endpoint_b)
	_expect(endpoint_delta < EPSILON, label + ": orientation change does not move the endpoint")
	_expect(_bases_close(basis_b, expected_basis), label + ": hand takes forearm-relative rest orientation")
	_check_chain_rest_and_isolation(chain, before, label + " after rest wrist")
	var angle := _angle_deg(basis_a, basis_b)
	_expect(is_finite(angle) and angle >= 0.0 and angle <= 180.0, label + ": wrist angle is valid")
	_expect(angle >= ANGLE_EPSILON_DEG, label + ": wrist orientation comparison is non-degenerate")
	print("WRIST ", label,
		" endpoint_delta_m=", snappedf(endpoint_delta, 0.000000001),
		" wrist_angle_deg=", snappedf(angle, 0.001),
		" reach_m=", snappedf(reach, 0.000001))


func _check_chain_rest_and_isolation(chain: Array[int], before: Array[Transform3D], label: String) -> void:
	for bone: int in chain:
		_expect(_skeleton.get_bone_pose_position(bone).is_equal_approx(_skeleton.get_bone_rest(bone).origin),
			label + ": local rest offset preserved")
	for bone: int in _skeleton.get_bone_count():
		if chain.has(bone):
			continue
		_expect(_skeleton.get_bone_pose(bone).is_equal_approx(before[bone]),
			label + ": isolated bone " + str(bone))


func _chain_indices(side: String) -> Array[int]:
	var names: Dictionary = SIDES[side]
	return [
		_skeleton.find_bone(names["root"]),
		_skeleton.find_bone(names["middle"]),
		_skeleton.find_bone(names["end"]),
	]


func _snapshot() -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	for bone: int in _skeleton.get_bone_count():
		poses.append(_skeleton.get_bone_pose(bone))
	return poses


func _bases_close(first: Basis, second: Basis) -> bool:
	return first.x.distance_to(second.x) < EPSILON \
		and first.y.distance_to(second.y) < EPSILON \
		and first.z.distance_to(second.z) < EPSILON


func _angle_deg(first: Basis, second: Basis) -> float:
	var a := first.get_rotation_quaternion().normalized()
	var b := second.get_rotation_quaternion().normalized()
	var dot := clampf(absf(a.dot(b)), 0.0, 1.0)
	return rad_to_deg(2.0 * acos(dot))


func _reset_rest() -> void:
	_skeleton.reset_bone_poses()
	_skeleton.force_update_all_bone_transforms()


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: ", message)


func _fail(message: String) -> void:
	printerr("ERROR: ", message)
	quit(1)


func _cleanup() -> void:
	if is_instance_valid(_model):
		_model.queue_free()
