extends SceneTree
## Standalone anatomical hand-IK qualification on the real human skeleton.
##
## Neutral abstract markers: each target lies on the neutral shoulder-to-hand
## direction at 0.8x (reachable) or 1.8x (clamped) the two-link rest reach.
## No weapon, socket, lab scene, shared contract or runtime file is involved.
##
## Run:
##   godot --headless --path prototypes/fps-sandbox \
##     --script res://tools/human/animation/check_hand_contacts.gd

const DNA := preload("res://systems/character/human_dna.gd")
const Appearance := preload("res://systems/character/human_appearance.gd")
const LimbIK := preload("res://systems/character/animation/human_limb_ik.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")

const VARIANTS := [
	{"name": "neutral", "values": {}},
	{"name": "height_min", "values": {"height": -1.0}},
	{"name": "height_max", "values": {"height": 1.0}},
]
const SIDES := {
	"left": {"root": &"upperarm_l", "middle": &"lowerarm_l", "end": &"hand_l"},
	"right": {"root": &"upperarm_r", "middle": &"lowerarm_r", "end": &"hand_r"},
}
const REACHABLE_FRACTION := 0.6
const CLAMPED_FRACTION := 1.8
const EPSILON := 0.0001

var checks: int = 0
var failures: int = 0
var _appearance: RefCounted
var _model: Node3D
var _body: MeshInstance3D
var _skeleton: Skeleton3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _bind_scene():
		_fail("cannot bind the canonical human")
		return
	for variant: Dictionary in VARIANTS:
		var dna: RefCounted = DNA.new()
		for key: String in variant["values"]:
			dna.set_morph(key, variant["values"][key])
		if not _appearance.apply(dna):
			_expect(false, variant["name"] + ": morphology applies")
			continue
		_reset_rest()
		print("HAND IK variant=", variant["name"], " height=", variant["values"].get("height", 0.0))
		for side: String in SIDES:
			_test_reachable(side, variant["name"] + " " + side)
			_test_clamped(side, variant["name"] + " " + side)
	print("Hand IK: %d passed, %d failed" % [checks - failures, failures])
	_cleanup()
	quit(0 if failures == 0 else 1)


func _bind_scene() -> bool:
	_appearance = Appearance.new()
	_model = MODEL.instantiate()
	root.add_child(_model)
	if not _appearance.bind_model(_model):
		return false
	_skeleton = _appearance.adaptive_rig.skeleton
	_body = _appearance.body_mesh()
	return true


func _reset_rest() -> void:
	_skeleton.reset_bone_poses()
	_skeleton.force_update_all_bone_transforms()


func _test_reachable(side: String, label: String) -> void:
	_reset_rest()
	var ik: RefCounted = _bind_side(side, label + " reachable")
	if ik == null:
		return
	var chain := _chain_indices(side)
	var shoulder := _skeleton.get_bone_global_pose(chain[0]).origin
	var elbow := _skeleton.get_bone_global_pose(chain[1]).origin
	var hand := _skeleton.get_bone_global_pose(chain[2]).origin
	var direction := (hand - shoulder).normalized()
	var reach: float = ik.link_lengths().x + ik.link_lengths().y
	var target := shoulder + direction * reach * REACHABLE_FRACTION
	var before := _snapshot()
	var frame_before: RefCounted = _appearance.pose_frame(0.0)
	var before_end_basis: Basis = _skeleton.get_bone_global_pose(chain[2]).basis
	_expect(ik.solve(target, elbow - shoulder), label + ": reachable solve")
	_expect(not ik.last_clamped, label + ": reachable target is not clamped")
	var after := _skeleton.get_bone_global_pose(chain[2]).origin
	_expect(after.distance_to(target) < EPSILON, label + ": reachable hand reaches marker")
	_expect(ik.last_reached_position.distance_to(after) < EPSILON, label + ": reported reachable hand")
	print("HAND IK ", label, " reachable_error_m=", snappedf(after.distance_to(target), 0.000001))
	_check_invariants(side, chain, before, frame_before, before_end_basis, label + " reachable")


func _test_clamped(side: String, label: String) -> void:
	_reset_rest()
	var ik: RefCounted = _bind_side(side, label + " clamped")
	if ik == null:
		return
	var chain := _chain_indices(side)
	var shoulder := _skeleton.get_bone_global_pose(chain[0]).origin
	var elbow := _skeleton.get_bone_global_pose(chain[1]).origin
	var hand := _skeleton.get_bone_global_pose(chain[2]).origin
	var direction := (hand - shoulder).normalized()
	var reach: float = ik.link_lengths().x + ik.link_lengths().y
	var target := shoulder + direction * reach * CLAMPED_FRACTION
	var before := _snapshot()
	var frame_before: RefCounted = _appearance.pose_frame(0.0)
	var before_end_basis: Basis = _skeleton.get_bone_global_pose(chain[2]).basis
	_expect(ik.solve(target, elbow - shoulder), label + ": clamped solve")
	_expect(ik.last_clamped, label + ": unreachable target is clamped")
	var after := _skeleton.get_bone_global_pose(chain[2]).origin
	_expect(absf(after.distance_to(shoulder) - reach) < EPSILON, label + ": clamped hand reaches max reach")
	_expect(after.distance_to(target) > 0.05, label + ": clamped hand leaves requested marker short")
	var clamped_error := after.distance_to(target)
	_expect(absf(clamped_error - (CLAMPED_FRACTION - 1.0) * reach) < EPSILON,
		label + ": clamped error matches unreachable distance")
	print("HAND IK ", label, " clamped_error_m=", snappedf(clamped_error, 0.000001))
	_check_invariants(side, chain, before, frame_before, before_end_basis, label + " clamped")


func _check_invariants(side: String, chain: Array[int], before: Array[Transform3D],
		frame_before: RefCounted, before_end_basis: Basis, label: String) -> void:
	for bone: int in chain:
		_expect(_skeleton.get_bone_pose_position(bone).is_equal_approx(_skeleton.get_bone_rest(bone).origin),
			label + ": local rest offset preserved")
	_expect(_bases_close(before_end_basis, _skeleton.get_bone_global_pose(chain[2]).basis),
		label + ": endpoint orientation preserved")
	for bone: int in _skeleton.get_bone_count():
		if chain.has(bone):
			continue
		_expect(_skeleton.get_bone_pose(bone).is_equal_approx(before[bone]),
			label + ": side isolation for bone " + str(bone))
	var frame_after: RefCounted = _appearance.pose_frame(0.0)
	_expect(_dictionaries_close(frame_before.rest, frame_after.rest), label + ": rest snapshot unchanged")
	_expect(frame_before.body_world_transform.is_equal_approx(frame_after.body_world_transform),
		label + ": body world transform unchanged")
	_expect(frame_before.skin_transform(&"head").is_equal_approx(frame_after.skin_transform(&"head")),
		label + ": unrelated skin transform preserved")
	_expect(not _dictionaries_close(frame_before.pose, frame_after.pose), label + ": solved chain changes the pose")


func _bind_side(side: String, label: String) -> RefCounted:
	var ik := LimbIK.new()
	var chain: Dictionary = SIDES[side]
	if not ik.bind(_skeleton, chain["root"], chain["middle"], chain["end"]):
		_expect(false, label + ": chain binds")
		return null
	return ik


func _chain_indices(side: String) -> Array[int]:
	var chain: Dictionary = SIDES[side]
	return [
		_skeleton.find_bone(chain["root"]),
		_skeleton.find_bone(chain["middle"]),
		_skeleton.find_bone(chain["end"]),
	]


func _snapshot() -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	for bone: int in _skeleton.get_bone_count():
		poses.append(_skeleton.get_bone_pose(bone))
	return poses


func _dictionaries_close(first: Dictionary, second: Dictionary) -> bool:
	if first.size() != second.size():
		return false
	for key: Variant in first:
		if not second.has(key):
			return false
		var a: Transform3D = first[key]
		var b: Transform3D = second[key]
		if not a.is_equal_approx(b):
			return false
	return true


func _bases_close(a: Basis, b: Basis) -> bool:
	return a.x.distance_to(b.x) < EPSILON and a.y.distance_to(b.y) < EPSILON and a.z.distance_to(b.z) < EPSILON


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
