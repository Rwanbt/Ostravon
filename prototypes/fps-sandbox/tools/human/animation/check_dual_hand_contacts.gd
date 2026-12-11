extends SceneTree
## Standalone anatomy-only qualification for two simultaneous hand targets on
## sampled V8 animation poses. No lab, gameplay, grip, weapon or runtime path
## is involved.
##
## Both arms are solved through the existing two-link solver. Left-then-right
## and right-then-left orders are compared on the same sampled raw pose, and
## the final HumanPoseFrame is checked explicitly in body-local space.

const DNA := preload("res://systems/character/human_dna.gd")
const Appearance := preload("res://systems/character/human_appearance.gd")
const Retarget := preload("res://systems/character/animation/human_retarget.gd")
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
const CLIPS := ["Idle", "Walk", "Jog_Fwd"]
const PHASES := [0.0, 0.25, 0.5, 0.75]
const TARGET_FRACTION := 0.6
const EPSILON := 0.00001

var checks: int = 0
var failures: int = 0
var _appearance: RefCounted
var _model: Node3D
var _body: MeshInstance3D
var _skeleton: Skeleton3D
var _retarget: RefCounted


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
	_body = _appearance.body_mesh()
	_retarget = Retarget.new()
	if not _retarget.bind(root, _skeleton):
		_fail("cannot bind retarget clips")
		return
	for clip: String in CLIPS:
		_expect(clip in _retarget.clips(), "clip listed: " + clip)
	for variant: Dictionary in VARIANTS:
		var dna: RefCounted = DNA.new()
		for key: String in variant["values"]:
			dna.set_morph(key, variant["values"][key])
		if not _appearance.apply(dna):
			_expect(false, variant["name"] + ": morphology applies")
			continue
		_test_morphology(variant["name"])
	print("Dual hand contacts: %d passed, %d failed" % [checks - failures, failures])
	_cleanup()
	quit(0 if failures == 0 else 1)


func _test_morphology(name: String) -> void:
	var left_max := 0.0
	var right_max := 0.0
	var order_delta := 0.0
	var unaffected_failures := 0
	var trials := 0
	for clip: String in CLIPS:
		for phase: float in PHASES:
			if not _sample(clip, phase):
				_expect(false, name + " " + clip + ": clip samples")
				continue
			var targets := _targets()
			if targets.is_empty():
				continue
			var order_a := _solve_order(["left", "right"], targets, clip, phase)
			var order_b := _solve_order(["right", "left"], targets, clip, phase)
			if order_a.is_empty() or order_b.is_empty():
				continue
			trials += 1
			for side: String in ["left", "right"]:
				var residual_a := (order_a["endpoints"][side] as Vector3).distance_to(targets[side])
				var residual_b := (order_b["endpoints"][side] as Vector3).distance_to(targets[side])
				_expect(residual_a < EPSILON, name + " " + clip + " " + side + ": left-first reach")
				_expect(residual_b < EPSILON, name + " " + clip + " " + side + ": right-first reach")
				if side == "left":
					left_max = maxf(left_max, maxf(residual_a, residual_b))
				else:
					right_max = maxf(right_max, maxf(residual_a, residual_b))
			var frame_a: RefCounted = order_a["frame"]
			var frame_b: RefCounted = order_b["frame"]
			_expect(_frames_close(frame_a, frame_b), name + " " + clip + ": solve order does not change the final frame")
			order_delta = maxf(order_delta, _frame_delta(frame_a, frame_b))
			if not _unaffected_ok(order_a["before"], order_a["after_first"], "left"):
				unaffected_failures += 1
				_expect(false, name + " " + clip + ": left order leaves the right arm unchanged")
			if not _unaffected_ok(order_b["before"], order_b["after_first"], "right"):
				unaffected_failures += 1
				_expect(false, name + " " + clip + ": right order leaves the left arm unchanged")
			_expect(_body_local_targets(frame_a, targets, name + " " + clip), name + " " + clip + ": final body-local frame matches targets")
			_expect(_unaffected_final(order_a["frame_before"], frame_a, name + " " + clip), name + " " + clip + ": final unrelated bones preserved")
	print("DUAL_REACH ", name,
		" trials=", trials,
		" left_residual_max_m=", snappedf(left_max, 0.000001),
		" right_residual_max_m=", snappedf(right_max, 0.000001),
		" order_frame_delta_m=", snappedf(order_delta, 0.000001),
		" unaffected_failures=", unaffected_failures)


func _solve_order(order: Array, targets: Dictionary, clip: String, phase: float) -> Dictionary:
	if not _sample(clip, phase):
		return {}
	var before := _snapshot_local()
	var after_first := []
	var frame_before: RefCounted = _appearance.pose_frame(0.0)
	var iks := {}
	for side: String in ["left", "right"]:
		var chain: Dictionary = SIDES[side]
		var ik: RefCounted = LimbIK.new()
		if not ik.bind(_skeleton, chain["root"], chain["middle"], chain["end"]):
			_expect(false, "dual reach: " + side + " chain binds")
			return {}
		iks[side] = ik
	for index: int in order.size():
		var side: String = order[index]
		var chain := _chain_indices(side)
		var shoulder := _skeleton.get_bone_global_pose(chain[0]).origin
		var elbow := _skeleton.get_bone_global_pose(chain[1]).origin
		var ik: RefCounted = iks[side]
		if not ik.solve(targets[side], elbow - shoulder):
			_expect(false, "dual reach: " + side + " solves")
			return {}
		_expect(not ik.last_clamped, "dual reach: " + side + " target reachable")
		if index == 0:
			after_first = _snapshot_local()
	var endpoints := {}
	for side: String in ["left", "right"]:
		endpoints[side] = _skeleton.get_bone_global_pose(_chain_indices(side)[2]).origin
	return {
		"frame": _appearance.pose_frame(0.0),
		"frame_before": frame_before,
		"endpoints": endpoints,
		"before": before,
		"after_first": after_first,
	}


func _targets() -> Dictionary:
	var targets := {}
	for side: String in ["left", "right"]:
		var chain := _chain_indices(side)
		var shoulder := _skeleton.get_bone_global_pose(chain[0]).origin
		var hand := _skeleton.get_bone_global_pose(chain[2]).origin
		var reach := _reach(chain)
		if reach <= EPSILON:
			_expect(false, "dual reach: positive reach")
			return {}
		targets[side] = shoulder + (hand - shoulder).normalized() * reach * TARGET_FRACTION
	return targets


func _body_local_targets(frame: RefCounted, targets: Dictionary, label: String) -> bool:
	var to_body: Transform3D = frame.body_world_transform.affine_inverse() * _skeleton.global_transform
	var ok := true
	for side: String in ["left", "right"]:
		var hand: StringName = SIDES[side]["end"]
		var expected: Vector3 = (to_body * Transform3D(Basis.IDENTITY, targets[side])).origin
		var actual: Vector3 = (frame.pose[hand] as Transform3D).origin
		if actual.distance_to(expected) >= EPSILON:
			ok = false
			_expect(false, label + ": " + side + " body-local target mismatch")
	return ok


func _unaffected_ok(before: Array[Transform3D], after_first: Array[Transform3D], first_side: String) -> bool:
	var first_subtree := _subtree(first_side)
	var other_subtree := _subtree("right" if first_side == "left" else "left")
	for bone: int in other_subtree:
		if not after_first[bone].is_equal_approx(before[bone]):
			return false
	for bone: int in _skeleton.get_bone_count():
		if first_subtree.has(bone) or other_subtree.has(bone):
			continue
		if not after_first[bone].is_equal_approx(before[bone]):
			return false
	return true


func _subtree(side: String) -> Dictionary:
	var root := _chain_indices(side)[0]
	var result := {}
	for bone: int in _skeleton.get_bone_count():
		var current := bone
		while current >= 0:
			if current == root:
				result[bone] = true
				break
			current = _skeleton.get_bone_parent(current)
	return result


func _unaffected_final(frame_before: RefCounted, frame_after: RefCounted, label: String) -> bool:
	var arms := _subtree("left").merged(_subtree("right"), true)
	var ok := true
	for bone: int in _skeleton.get_bone_count():
		var bone_name: StringName = _skeleton.get_bone_name(bone)
		if arms.has(bone):
			continue
		if not frame_before.pose.has(bone_name) or not frame_after.pose.has(bone_name):
			ok = false
			continue
		var expected: Transform3D = frame_before.pose[bone_name]
		var actual: Transform3D = frame_after.pose[bone_name]
		if not actual.is_equal_approx(expected):
			ok = false
			_expect(false, label + ": unrelated final bone changed: " + str(bone_name))
	return ok


func _sample(clip: String, phase: float) -> bool:
	if not _retarget.select_clip(StringName(clip)):
		return false
	return _retarget.sample(clampf(phase, 0.0, 1.0) * _retarget.duration_seconds())


func _reach(chain: Array[int]) -> float:
	var a := _skeleton.get_bone_global_pose(chain[0]).origin
	var b := _skeleton.get_bone_global_pose(chain[1]).origin
	var c := _skeleton.get_bone_global_pose(chain[2]).origin
	return a.distance_to(b) + b.distance_to(c)


func _chain_indices(side: String) -> Array[int]:
	var chain: Dictionary = SIDES[side]
	return [
		_skeleton.find_bone(chain["root"]),
		_skeleton.find_bone(chain["middle"]),
		_skeleton.find_bone(chain["end"]),
	]


func _snapshot_local() -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	for bone: int in _skeleton.get_bone_count():
		poses.append(_skeleton.get_bone_pose(bone))
	return poses


func _frames_close(first: RefCounted, second: RefCounted) -> bool:
	if first.pose.size() != second.pose.size():
		return false
	for name: StringName in first.pose:
		if not second.pose.has(name):
			return false
		if not (first.pose[name] as Transform3D).is_equal_approx(second.pose[name]):
			return false
	return first.body_world_transform.is_equal_approx(second.body_world_transform)


func _frame_delta(first: RefCounted, second: RefCounted) -> float:
	var maximum := 0.0
	for name: StringName in first.pose:
		if second.pose.has(name):
			maximum = maxf(maximum, (first.pose[name] as Transform3D).origin.distance_to((second.pose[name] as Transform3D).origin))
	return maximum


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
