extends SceneTree
## Standalone verification for neutral HumanPoseFrame accessory sockets.
##
## The arbitrary neutral transform is a small rotation plus offset in the
## bone's rest space. No weapon, gear or socket dimension is modeled.
##
## Run:
##   godot --headless --path prototypes/fps-sandbox \
##     --script res://tools/human/animation/check_pose_socket.gd

const DNA := preload("res://systems/character/human_dna.gd")
const Appearance := preload("res://systems/character/human_appearance.gd")
const PoseSocket := preload("res://systems/character/animation/human_pose_socket.gd")
const Retarget := preload("res://systems/character/animation/human_retarget.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")

var neutral_local := Transform3D(
	Basis.from_euler(Vector3(0.15, 0.35, -0.2)),
	Vector3(0.04, 0.07, -0.03))
const MORPHOLOGIES := [
	{"name": "neutral", "values": {}},
	{"name": "height_min", "values": {"height": -1.0}},
	{"name": "height_max", "values": {"height": 1.0}},
]
const BONES := [&"head", &"hand_l", &"hand_r"]
const CLIPS := ["Idle", "Walk", "Jog_Fwd"]
const PHASES := [0.0, 0.25, 0.5, 0.75]
const EPSILON := 0.00001

var checks: int = 0
var failures: int = 0
var _first: Dictionary
var _second: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_first = _spawn({}, Vector3.ZERO, 0.0)
	_second = _spawn({"height": 1.0}, Vector3(2.0, 0.0, 1.0), 0.6)
	if _first.is_empty() or _second.is_empty():
		_fail("cannot spawn both human instances")
		return
	_test_missing_and_invalid()
	_test_morphologies()
	_test_neutral_attachment()
	_test_body_world_conversion()
	_test_two_instances()
	_test_sampled_clips()
	print("Pose socket: %d passed, %d failed" % [checks - failures, failures])
	_cleanup()
	quit(0 if failures == 0 else 1)


func _spawn(values: Dictionary, position: Vector3, yaw: float) -> Dictionary:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	model.global_position = position
	model.rotation.y = yaw
	var appearance: RefCounted = Appearance.new()
	if not appearance.bind_model(model):
		_expect(false, "instance binds")
		return {}
	if not _apply(appearance, values):
		return {}
	var retarget: RefCounted = Retarget.new()
	if not retarget.bind(root, appearance.adaptive_rig.skeleton):
		_expect(false, "retarget binds")
		return {}
	_pose(appearance.adaptive_rig.skeleton)
	return {
		"model": model,
		"appearance": appearance,
		"skeleton": appearance.adaptive_rig.skeleton,
		"retarget": retarget,
	}


func _apply(appearance: RefCounted, values: Dictionary) -> bool:
	var dna: RefCounted = DNA.new()
	for key: String in values:
		dna.set_morph(key, values[key])
	if not appearance.apply(dna):
		_expect(false, "morphology applies")
		return false
	return true


func _pose(skeleton: Skeleton3D) -> void:
	skeleton.reset_bone_poses()
	_rotate_local(skeleton, &"head", Vector3.UP, 0.35)
	_rotate_local(skeleton, &"upperarm_l", Vector3.RIGHT, 0.55)
	_rotate_local(skeleton, &"upperarm_r", Vector3.RIGHT, -0.5)
	_rotate_local(skeleton, &"hand_l", Vector3.FORWARD, 0.6)
	_rotate_local(skeleton, &"hand_r", Vector3.FORWARD, -0.45)
	skeleton.force_update_all_bone_transforms()


func _rotate_local(skeleton: Skeleton3D, bone: StringName, axis: Vector3, angle: float) -> void:
	var index := skeleton.find_bone(bone)
	if index >= 0:
		skeleton.set_bone_pose_rotation(index, Quaternion(axis, angle))


func _test_missing_and_invalid() -> void:
	var frame: RefCounted = _first.appearance.pose_frame(0.0)
	_expect(frame != null, "missing-bone frame exists")
	var socket: RefCounted = PoseSocket.new()
	_expect(not socket.bind(null, &"head", neutral_local), "null frame is rejected")
	_expect(socket.error().contains("frame"), "null frame reports a frame error")
	_expect(_identity(socket.body_transform()), "invalid socket body is identity")
	_expect(not socket.bind(frame, &"missing_bone", neutral_local), "missing bone is rejected")
	_expect(socket.error().contains("missing bone"), "missing bone error names the cause")
	_expect(not socket.is_bound(), "missing bone leaves the socket unbound")
	_expect(not socket.bind(frame, &"", neutral_local), "empty bone is rejected")
	_expect(socket.error().contains("empty bone"), "empty bone reports a bone error")
	var non_finite := Transform3D(Basis(), Vector3(INF, 0.0, 0.0))
	_expect(not socket.bind(frame, &"head", non_finite), "non-finite neutral transform is rejected")
	_expect(socket.error().contains("non-finite"), "non-finite transform reports the cause")
	_expect(_identity(socket.world_transform()), "invalid socket world is identity")
	_expect(_identity(socket.body_to_world(neutral_local)), "invalid body conversion is identity")
	_expect(_identity(socket.world_to_body(neutral_local)), "invalid world conversion is identity")


func _test_morphologies() -> void:
	for variant: Dictionary in MORPHOLOGIES:
		_expect(_apply(_first.appearance, variant["values"]), variant["name"] + ": morphology applies")
		_pose(_first.skeleton)
		var label := "morph " + str(variant["name"])
		for bone: StringName in BONES:
			_test_socket(_first, bone, label + " " + str(bone))
	_expect(_apply(_first.appearance, {}), "neutral morphology restores")
	_pose(_first.skeleton)


func _test_neutral_attachment() -> void:
	_first.skeleton.reset_bone_poses()
	_first.skeleton.force_update_all_bone_transforms()
	var frame: RefCounted = _first.appearance.pose_frame(0.0)
	var socket: RefCounted = PoseSocket.new()
	_expect(socket.bind(frame, &"head", neutral_local), "neutral attachment binds")
	_expect(_transforms_close(socket.body_transform(), neutral_local),
		"neutral pose body-local socket equals the neutral local transform")
	var expected_world: Transform3D = frame.body_world_transform * neutral_local
	_expect(_transforms_close(socket.world_transform(), expected_world),
		"neutral pose world socket composes the body-world transform")
	_pose(_first.skeleton)


func _test_body_world_conversion() -> void:
	_pose(_first.skeleton)
	var frame: RefCounted = _first.appearance.pose_frame(0.0)
	var socket: RefCounted = PoseSocket.new()
	_expect(socket.bind(frame, &"hand_r", neutral_local), "conversion socket binds")
	var body_before: Transform3D = socket.body_transform()
	var world_before: Transform3D = socket.world_transform()
	var arbitrary_body := Transform3D(
		Basis.from_euler(Vector3(-0.3, 0.2, 0.45)),
		Vector3(0.2, -0.1, 0.3))
	var arbitrary_world: Transform3D = socket.body_to_world(arbitrary_body)
	_expect(_transforms_close(socket.world_to_body(arbitrary_world), arbitrary_body),
		"arbitrary body-to-world round-trip is stable")
	_expect(_transforms_close(socket.world_to_body(world_before), body_before),
		"socket world-to-body round-trip is stable")
	_expect(_transforms_close(socket.body_to_world(body_before), world_before),
		"socket body-to-world round-trip is stable")
	_first.model.global_position += Vector3(1.5, 0.4, -2.0)
	_first.model.rotation.y += 0.4
	var moved_frame: RefCounted = _first.appearance.pose_frame(0.0)
	var moved_socket: RefCounted = PoseSocket.new()
	_expect(moved_socket.bind(moved_frame, &"hand_r", neutral_local), "moved conversion socket binds")
	_expect(_transforms_close(moved_socket.body_transform(), body_before),
		"body-local socket is stable across body world movement")
	_expect(_transforms_close(moved_socket.world_transform(), moved_frame.body_world_transform * body_before),
		"world socket follows the body world transform")
	_expect(not _transforms_close(moved_socket.world_transform(), world_before),
		"moving the body changes the world socket")
	_first.model.global_position -= Vector3(1.5, 0.4, -2.0)
	_first.model.rotation.y -= 0.4


func _test_two_instances() -> void:
	_expect(_apply(_first.appearance, {}), "first instance neutral applies")
	_expect(_apply(_second.appearance, {"height": 1.0}), "second instance height_max applies")
	_pose(_first.skeleton)
	_pose(_second.skeleton)
	var first_frame: RefCounted = _first.appearance.pose_frame(0.0)
	var second_frame: RefCounted = _second.appearance.pose_frame(0.0)
	var first_socket: RefCounted = PoseSocket.new()
	var second_socket: RefCounted = PoseSocket.new()
	_expect(first_socket.bind(first_frame, &"head", neutral_local), "first instance socket binds")
	_expect(second_socket.bind(second_frame, &"head", neutral_local), "second instance socket binds")
	var first_body: Transform3D = first_socket.body_transform()
	var first_world: Transform3D = first_socket.world_transform()
	var first_head := PoseSocket.new()
	_expect(first_head.bind(first_frame, &"hand_l", neutral_local), "second socket on the same frame binds")
	_expect(not _transforms_close(first_body, second_socket.body_transform()),
		"two instances produce independent body-local sockets")
	_expect(not _transforms_close(first_world, second_socket.world_transform()),
		"two instances produce independent world sockets")
	_expect(not _transforms_close(first_body, first_head.body_transform()),
		"two bone sockets on one frame are independent")
	_second.model.global_position += Vector3(0.7, 0.2, 1.1)
	_rotate_local(_second.skeleton, &"head", Vector3.RIGHT, 0.5)
	_second.skeleton.force_update_all_bone_transforms()
	var updated_frame: RefCounted = _second.appearance.pose_frame(0.0)
	var updated_socket: RefCounted = PoseSocket.new()
	_expect(updated_socket.bind(updated_frame, &"head", neutral_local), "updated second socket binds")
	_expect(_transforms_close(first_socket.body_transform(), first_body),
		"first socket body-local stays stable when the second instance moves")
	_expect(_transforms_close(first_socket.world_transform(), first_world),
		"first socket world stays stable when the second instance moves")
	_expect(not _transforms_close(updated_socket.world_transform(), first_world),
		"updated second socket reflects its own instance")


func _test_sampled_clips() -> void:
	for variant: Dictionary in MORPHOLOGIES:
		_expect(_apply(_first.appearance, variant["values"]), variant["name"] + ": sampled morphology applies")
		for clip: String in CLIPS:
			for phase: float in PHASES:
				if not _sample(_first, clip, phase):
					_expect(false, variant["name"] + " " + clip + ": sampled clip applies")
					continue
				var label: String = String(variant["name"]) + " " + clip + " p" + str(phase)
				for bone: StringName in BONES:
					_test_socket(_first, bone, label + " " + str(bone))
			_test_sampled_isolation(variant["name"], clip)
	_expect(_apply(_first.appearance, {}), "sampled neutral morphology restores")
	_pose(_first.skeleton)


func _test_sampled_isolation(variant_name: String, clip: String) -> void:
	var other := "Jog_Fwd" if clip != "Jog_Fwd" else "Walk"
	if not _sample(_first, clip, 0.25) or not _sample(_second, other, 0.75):
		_expect(false, variant_name + ": sampled isolation clips apply")
		return
	var first_frame: RefCounted = _first.appearance.pose_frame(0.0)
	var second_frame: RefCounted = _second.appearance.pose_frame(0.0)
	var first_socket: RefCounted = PoseSocket.new()
	var second_socket: RefCounted = PoseSocket.new()
	_expect(first_socket.bind(first_frame, &"head", neutral_local), variant_name + " " + clip + ": first sampled socket binds")
	_expect(second_socket.bind(second_frame, &"head", neutral_local), variant_name + " " + clip + ": second sampled socket binds")
	var first_body: Transform3D = first_socket.body_transform()
	var first_world: Transform3D = first_socket.world_transform()
	_expect(not _transforms_close(first_body, second_socket.body_transform()),
		variant_name + " " + clip + ": sampled body sockets are instance-independent")
	_expect(not _transforms_close(first_world, second_socket.world_transform()),
		variant_name + " " + clip + ": sampled world sockets are instance-independent")
	if not _sample(_second, other, 0.5):
		_expect(false, variant_name + ": second sampled isolation resamples")
		return
	var updated_frame: RefCounted = _second.appearance.pose_frame(0.0)
	var updated_socket: RefCounted = PoseSocket.new()
	_expect(updated_socket.bind(updated_frame, &"head", neutral_local), variant_name + " " + clip + ": updated sampled socket binds")
	_expect(_transforms_close(first_socket.body_transform(), first_body),
		variant_name + " " + clip + ": first sampled body socket stays stable")
	_expect(_transforms_close(first_socket.world_transform(), first_world),
		variant_name + " " + clip + ": first sampled world socket stays stable")
	_expect(not _transforms_close(updated_socket.world_transform(), first_world),
		variant_name + " " + clip + ": updated sampled socket reflects its own instance")


func _sample(character: Dictionary, clip: String, phase: float) -> bool:
	if not character.has("retarget"):
		return false
	var retarget: RefCounted = character["retarget"]
	if not retarget.select_clip(StringName(clip)):
		return false
	var duration: float = retarget.duration_seconds()
	if not retarget.sample(clampf(phase, 0.0, 1.0) * duration):
		return false
	character["skeleton"].force_update_all_bone_transforms()
	return true


func _test_socket(character: Dictionary, bone: StringName, label: String) -> void:
	var frame: RefCounted = character.appearance.pose_frame(0.0)
	_expect(frame != null, label + ": frame exists")
	if frame == null:
		return
	var rest_before: Dictionary = frame.rest.duplicate()
	var pose_before: Dictionary = frame.pose.duplicate()
	var body_before: Transform3D = frame.body_world_transform
	var socket: RefCounted = PoseSocket.new()
	_expect(socket.bind(frame, bone, neutral_local), label + ": socket binds")
	if not socket.is_bound():
		return
	_expect(socket.bone() == bone, label + ": socket reports the exact bone name")
	_expect(_transforms_close(socket.neutral_local(), neutral_local), label + ": socket preserves the neutral local attachment")
	var expected: Dictionary = _expected_socket(character, bone)
	_expect(_transforms_close(socket.body_transform(), expected["body"]),
		label + ": body-local socket matches the posed skeleton")
	_expect(_transforms_close(socket.world_transform(), expected["world"]),
		label + ": world socket matches the posed skeleton")
	var skeleton: Skeleton3D = character.skeleton
	var body: MeshInstance3D = character.appearance.body_mesh()
	var index: int = skeleton.find_bone(bone)
	var to_body: Transform3D = body.global_transform.affine_inverse() * skeleton.global_transform
	var explicit_pose: Transform3D = to_body * skeleton.get_bone_global_pose(index)
	var explicit_rest: Transform3D = to_body * skeleton.get_bone_global_rest(index)
	var frame_pose: Transform3D = frame.pose[bone]
	var frame_rest: Transform3D = frame.rest[bone]
	_expect(_transforms_close(frame_pose, explicit_pose),
		label + ": frame pose equals the explicit body-space skeleton transform")
	_expect(_transforms_close(frame_rest, explicit_rest),
		label + ": frame rest equals the explicit body-space rest transform")
	var frame_skin: Transform3D = frame_pose * frame_rest.affine_inverse()
	_expect(_transforms_close(frame.skin_transform(bone), frame_skin),
		label + ": explicit frame-space skin transform matches the frame contract")
	var frame_body: Transform3D = frame_skin * neutral_local
	var frame_world: Transform3D = frame.body_world_transform * frame_body
	_expect(_transforms_close(socket.body_transform(), frame_body),
		label + ": socket body equals explicit frame-space math")
	_expect(_transforms_close(socket.world_transform(), frame_world),
		label + ": socket world equals explicit frame-space math")
	_expect(_transforms_close(socket.body_transform(), socket.body_transform()),
		label + ": repeated body socket is deterministic")
	_expect(_dictionaries_close(frame.rest, rest_before), label + ": frame rest is not mutated")
	_expect(_dictionaries_close(frame.pose, pose_before), label + ": frame pose is not mutated")
	_expect(frame.body_world_transform.is_equal_approx(body_before), label + ": frame world transform is not mutated")


func _expected_socket(character: Dictionary, bone: StringName) -> Dictionary:
	var body: MeshInstance3D = character.appearance.body_mesh()
	var skeleton: Skeleton3D = character.skeleton
	var index := skeleton.find_bone(bone)
	var to_body: Transform3D = body.global_transform.affine_inverse() * skeleton.global_transform
	var pose_global: Transform3D = to_body * skeleton.get_bone_global_pose(index)
	var rest_global: Transform3D = to_body * skeleton.get_bone_global_rest(index)
	var body_socket: Transform3D = pose_global * rest_global.affine_inverse() * neutral_local
	return {"body": body_socket, "world": body.global_transform * body_socket}


func _transforms_close(first: Transform3D, second: Transform3D) -> bool:
	if first.origin.distance_to(second.origin) >= EPSILON:
		return false
	if first.basis.x.distance_to(second.basis.x) >= EPSILON:
		return false
	if first.basis.y.distance_to(second.basis.y) >= EPSILON:
		return false
	if first.basis.z.distance_to(second.basis.z) >= EPSILON:
		return false
	return true


func _dictionaries_close(first: Dictionary, second: Dictionary) -> bool:
	if first.size() != second.size():
		return false
	for key: StringName in first:
		if not second.has(key):
			return false
		if not _transforms_close(first[key], second[key]):
			return false
	return true


func _identity(value: Transform3D) -> bool:
	return _transforms_close(value, Transform3D.IDENTITY)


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
	for character: Dictionary in [_first, _second]:
		if character.is_empty():
			continue
		if is_instance_valid(character["model"]):
			character["model"].queue_free()
