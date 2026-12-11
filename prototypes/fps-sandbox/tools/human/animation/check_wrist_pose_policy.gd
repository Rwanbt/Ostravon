extends SceneTree
## Standalone anatomy-only wrist policy experiment on the canonical human.
##
## Clips are sampled through HumanRetarget only; no lab, weapon, gameplay or
## runtime path is involved. Every target is a neutral abstract marker at 60 %
## of arm reach along the sampled shoulder-to-hand direction.
##
## Policies compared after position-only two-link IK:
##   world   - preserve the sampled world hand orientation (IK baseline);
##   rest    - hand takes the forearm-relative rest orientation;
##   sampled - hand takes the forearm-relative sampled-clip orientation;
##   bounded - half-way slerp toward sampled, clamped to an explicit
##             non-anatomical 45 degree test limit.
## Endpoints and forearm-relative orientation are checked for every policy.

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
const BOUNDED_ALPHA := 0.5
const NON_ANATOMICAL_LIMIT_DEG := 45.0
const ENDPOINT_EPSILON := 0.00001
const ANGLE_EPSILON_DEG := 0.01

var checks: int = 0
var failures: int = 0
var _appearance: RefCounted
var _model: Node3D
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
	_retarget = Retarget.new()
	if not _retarget.bind(root, _skeleton):
		_fail("cannot bind retarget clips")
		return
	for clip: String in CLIPS:
		_expect(clip in _retarget.clips(), "clip listed: " + clip)
	var probe := _bounded_basis(Basis.IDENTITY, Basis(Vector3.UP, deg_to_rad(120.0)))
	var probe_angle := _angle_deg(Basis.IDENTITY, probe)
	_expect(absf(probe_angle - NON_ANATOMICAL_LIMIT_DEG) <= ANGLE_EPSILON_DEG,
		"explicit non-anatomical limit clamps a 120 degree request")
	for variant: Dictionary in VARIANTS:
		var dna: RefCounted = DNA.new()
		for key: String in variant["values"]:
			dna.set_morph(key, variant["values"][key])
		if not _appearance.apply(dna):
			_expect(false, variant["name"] + ": morphology applies")
			continue
		for side: String in SIDES:
			_test_side(side, variant["name"])
	print("Wrist pose policy: %d passed, %d failed" % [checks - failures, failures])
	_cleanup()
	quit(0 if failures == 0 else 1)


func _test_side(side: String, variant_name: String) -> void:
	var stats := {
		"trials": 0, "endpoint": 0.0, "world": 0.0,
		"rest_angle": 0.0, "sampled_angle": 0.0, "bounded_angle": 0.0,
		"bound_violations": 0, "forearm_error": 0.0,
	}
	for clip: String in CLIPS:
		for phase: float in PHASES:
			if not _sample(clip, phase):
				_expect(false, variant_name + " " + clip + ": clip samples")
				continue
			var chain := _chain_indices(side)
			var shoulder := _skeleton.get_bone_global_pose(chain[0]).origin
			var elbow := _skeleton.get_bone_global_pose(chain[1]).origin
			var hand := _skeleton.get_bone_global_pose(chain[2]).origin
			var reach := _reach(chain)
			if reach <= ENDPOINT_EPSILON:
				_expect(false, variant_name + " " + side + ": reach is positive")
				continue
			var direction := (hand - shoulder).normalized()
			var target := shoulder + direction * reach * TARGET_FRACTION
			var sampled_local: Basis = _skeleton.get_bone_pose(chain[2]).basis
			var sampled_world: Basis = _skeleton.get_bone_global_pose(chain[2]).basis
			var pole := elbow - shoulder
			var world := _solve_policy(chain, target, pole, "world", sampled_local)
			var rest := _solve_policy(chain, target, pole, "rest", sampled_local)
			var sampled := _solve_policy(chain, target, pole, "sampled", sampled_local)
			var bounded := _solve_policy(chain, target, pole, "bounded", sampled_local)
			var world_basis: Basis = world["basis"]
			var rest_basis: Basis = rest["basis"]
			var sampled_basis: Basis = sampled["basis"]
			var bounded_basis: Basis = bounded["basis"]
			var rest_angle := _angle_deg(world_basis, rest_basis)
			var sampled_angle := _angle_deg(world_basis, sampled_basis)
			var bounded_angle := _angle_deg(world_basis, bounded_basis)
			var expected_bounded := minf(sampled_angle * BOUNDED_ALPHA, NON_ANATOMICAL_LIMIT_DEG)
			_expect(_bases_close(world_basis, sampled_world),
				variant_name + " " + side + " " + clip + ": world policy preserves sampled orientation")
			var endpoint_max := 0.0
			for result: Dictionary in [world, rest, sampled, bounded]:
				endpoint_max = maxf(endpoint_max, (result["endpoint"] as Vector3).distance_to(target))
			_expect(endpoint_max < ENDPOINT_EPSILON,
				variant_name + " " + side + " " + clip + ": endpoints preserved by all policies")
			var rest_local := _skeleton.get_bone_rest(chain[2]).basis
			var sampled_error := _angle_deg(sampled["local"], sampled_local)
			var rest_error := _angle_deg(rest["local"], rest_local)
			_expect(sampled_angle >= ANGLE_EPSILON_DEG,
				variant_name + " " + side + " " + clip + ": sampled policy is non-degenerate")
			_expect(bounded_angle <= NON_ANATOMICAL_LIMIT_DEG + ANGLE_EPSILON_DEG,
				variant_name + " " + side + " " + clip + ": bounded policy respects explicit limit")
			_expect(absf(bounded_angle - expected_bounded) <= ANGLE_EPSILON_DEG,
				variant_name + " " + side + " " + clip + ": bounded interpolation matches its limit")
			stats["trials"] = int(stats["trials"]) + 1
			stats["endpoint"] = maxf(float(stats["endpoint"]), endpoint_max)
			stats["world"] = maxf(float(stats["world"]), _angle_deg(world_basis, sampled_world))
			stats["rest_angle"] = maxf(float(stats["rest_angle"]), rest_angle)
			stats["sampled_angle"] = maxf(float(stats["sampled_angle"]), sampled_angle)
			stats["bounded_angle"] = maxf(float(stats["bounded_angle"]), bounded_angle)
			stats["forearm_error"] = maxf(float(stats["forearm_error"]), maxf(sampled_error, rest_error))
			if bounded_angle > NON_ANATOMICAL_LIMIT_DEG + ANGLE_EPSILON_DEG:
				stats["bound_violations"] = int(stats["bound_violations"]) + 1
	print("WRIST_POLICY ", variant_name, " ", side,
		" trials=", stats["trials"],
		" endpoint_max_m=", snappedf(float(stats["endpoint"]), 0.000001),
		" world_error_deg=", snappedf(float(stats["world"]), 0.001),
		" rest_angle_max_deg=", snappedf(float(stats["rest_angle"]), 0.001),
		" sampled_angle_max_deg=", snappedf(float(stats["sampled_angle"]), 0.001),
		" bounded_angle_max_deg=", snappedf(float(stats["bounded_angle"]), 0.001),
		" bound_violations=", stats["bound_violations"],
		" forearm_error_max_deg=", snappedf(float(stats["forearm_error"]), 0.001))


func _solve_policy(chain: Array[int], target: Vector3, pole: Vector3, policy: String, sampled_local: Basis) -> Dictionary:
	_sample_current()
	var ik: RefCounted = LimbIK.new()
	var names: Dictionary = _side_names(chain[0])
	if not ik.bind(_skeleton, names["root"], names["middle"], names["end"]):
		_expect(false, "wrist policy: IK binds")
		return {}
	if not ik.solve(target, pole):
		_expect(false, "wrist policy: IK solves")
		return {}
	var hand := chain[2]
	var parent := _skeleton.get_bone_parent(hand)
	var parent_global := _skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	var basis := _skeleton.get_bone_global_pose(hand).basis
	match policy:
		"rest":
			_set_hand_local(hand, _skeleton.get_bone_rest(hand).basis)
		"sampled":
			_set_hand_local(hand, sampled_local)
		"bounded":
			var sampled_world := parent_global * sampled_local
			var bounded := _bounded_basis(basis, sampled_world)
			_set_hand_local(hand, parent_global.inverse() * bounded)
		_:
			pass
	return {
		"basis": _skeleton.get_bone_global_pose(hand).basis,
		"endpoint": _skeleton.get_bone_global_pose(hand).origin,
		"local": _skeleton.get_bone_pose(hand).basis,
	}


func _bounded_basis(world: Basis, sampled_world: Basis) -> Basis:
	var from := world.get_rotation_quaternion().normalized()
	var to := sampled_world.get_rotation_quaternion().normalized()
	if from.dot(to) < 0.0:
		to = -to
	var angle := 2.0 * acos(clampf(absf(from.dot(to)), 0.0, 1.0))
	var angle_deg := rad_to_deg(angle)
	var desired := minf(angle_deg * BOUNDED_ALPHA, NON_ANATOMICAL_LIMIT_DEG)
	var fraction := 0.0 if angle_deg <= 0.000001 else desired / angle_deg
	return Basis(from.slerp(to, clampf(fraction, 0.0, 1.0)))


func _set_hand_local(hand: int, local_basis: Basis) -> void:
	_skeleton.set_bone_pose_rotation(hand, local_basis.get_rotation_quaternion())
	_skeleton.force_update_all_bone_transforms()


func _sample_current() -> void:
	# The active clip/time is already selected by the enclosing trial.
	_retarget.sample(_retarget.time_seconds())


func _sample(clip: String, phase: float) -> bool:
	if not _retarget.select_clip(StringName(clip)):
		return false
	var duration: float = _retarget.duration_seconds()
	return _retarget.sample(clampf(phase, 0.0, 1.0) * duration)


func _side_names(root_bone: int) -> Dictionary:
	for side: String in SIDES:
		if _skeleton.find_bone(SIDES[side]["root"]) == root_bone:
			return SIDES[side]
	return {}


func _reach(chain: Array[int]) -> float:
	var a := _skeleton.get_bone_global_pose(chain[0]).origin
	var b := _skeleton.get_bone_global_pose(chain[1]).origin
	var c := _skeleton.get_bone_global_pose(chain[2]).origin
	return a.distance_to(b) + b.distance_to(c)


func _chain_indices(side: String) -> Array[int]:
	var names: Dictionary = SIDES[side]
	return [
		_skeleton.find_bone(names["root"]),
		_skeleton.find_bone(names["middle"]),
		_skeleton.find_bone(names["end"]),
	]


func _bases_close(first: Basis, second: Basis) -> bool:
	return first.x.distance_to(second.x) < ENDPOINT_EPSILON \
		and first.y.distance_to(second.y) < ENDPOINT_EPSILON \
		and first.z.distance_to(second.z) < ENDPOINT_EPSILON


func _angle_deg(first: Basis, second: Basis) -> float:
	var a := first.get_rotation_quaternion().normalized()
	var b := second.get_rotation_quaternion().normalized()
	var dot := clampf(absf(a.dot(b)), 0.0, 1.0)
	return rad_to_deg(2.0 * acos(dot))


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
