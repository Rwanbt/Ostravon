extends SceneTree
## Deterministic checks for the Animation Lab opt-in unsynced blend preview.
##
## Covered:
##   raw_default - blend disabled: clip selection stays the raw one-pose path
##   endpoint    - preview starts on the outgoing pose and finishes on the incoming pose
##   cancel      - cancel restores the raw selected clip at the current phase
##   scrub       - scrubbing cancels the preview and samples the raw clip
##   refit       - a morphology change cancels the preview, refits and republishes
##
## The pose comparisons are joint-space numerical checks. No sole, contact or
## world-slip measurement is made here.

const LAB: PackedScene = preload("res://labs/animation_lab/animation_lab.tscn")
const Retarget = preload("res://systems/character/animation/human_retarget.gd")
const PoseBlend = preload("res://systems/character/animation/human_pose_blend.gd")

const ROTATION_TOLERANCE_DEG := 0.1
const REST_OFFSET_TOLERANCE_M := 0.00001

var checks: int = 0
var failures: int = 0
var _lab: Control
var _skeleton: Skeleton3D
var _body: MeshInstance3D
var _check_retarget: RefCounted


func _initialize() -> void:
	_run.call_deferred()


func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	_lab = LAB.instantiate()
	root.add_child(_lab)
	await process_frame
	_lab.set_process(false)
	expect(_lab.ready_to_sample, "Animation Lab becomes ready")
	if not _lab.ready_to_sample:
		_finish()
		return
	_skeleton = _lab.appearance.adaptive_rig.skeleton
	_body = _lab.appearance.body_mesh()
	expect(_skeleton != null and _body != null, "Lab skeleton and body are available")
	if _skeleton == null or _body == null:
		_finish()
		return
	_check_retarget = Retarget.new()
	expect(_check_retarget.bind(root, _skeleton), "Independent retarget binds for expected poses")
	var walk := _clip_index("Walk")
	var jog := _clip_index("Jog_Fwd")
	var jump := _clip_index("Jump_Start")
	expect(walk > 0 and jog > 0, "Walk and Jog_Fwd are listed")
	expect(jump > 0, "Jump_Start is listed")
	if walk <= 0 or jog <= 0:
		_finish()
		return
	expect(not _lab.blend_preview_enabled(), "Blend preview is disabled by default")
	expect(not _lab.blend_active(), "No blend is active by default")
	expect(not _lab.blend_toggle.visible, "Blend controls are hidden by default")
	_lab.set_blend_preview_controls_visible(true)
	_lab.set_blend_preview_enabled(false)

	_check_raw_default(walk)
	_check_endpoint(walk, jog)
	if jump > 0:
		_check_non_loop_phase_one(jump, jog)
	_check_cancel(walk, jog)
	_check_scrub(walk, jog)
	_check_refit(walk, jog)

	_lab.queue_free()
	if _check_retarget != null:
		var donor: Node = _check_retarget.get("_donor")
		if is_instance_valid(donor):
			donor.queue_free()
	_finish()


func _check_raw_default(walk: int) -> void:
	_lab.set_blend_preview_enabled(false)
	_lab.select_clip(walk)
	expect(not _lab.blend_active(), "Raw default: no blend after clip selection")
	var frame: RefCounted = _lab.appearance.pose_frame(0.0)
	_check_rest_offsets("Raw default")
	_check_final_frame("Raw default")
	var expected := _sample_expected("Walk", 0.0)
	expect(frame != null and expected != null, "Raw default: frames captured")
	if frame != null and expected != null:
		expect(_frame_rotation_delta_deg(frame, expected) <= ROTATION_TOLERANCE_DEG,
			"Raw default pose equals the raw Walk sample")


func _check_endpoint(walk: int, jog: int) -> void:
	_lab.set_blend_preview_enabled(true)
	_lab.select_clip(walk)
	_lab.select_clip(jog)
	expect(_lab.blend_active(), "Endpoint: selecting a second clip starts the preview")
	expect(_lab.blend_from_clip() == "Walk" and _lab.blend_to_clip() == "Jog_Fwd",
		"Endpoint: preview names the outgoing and incoming clips")
	var start_frame: RefCounted = _lab.appearance.pose_frame(0.0)
	var start_expected := _sample_expected("Walk", 0.0)
	expect(start_frame != null and start_expected != null, "Endpoint: start frames captured")
	if start_frame != null and start_expected != null:
		expect(_frame_rotation_delta_deg(start_frame, start_expected) <= ROTATION_TOLERANCE_DEG,
			"Endpoint: preview starts on the outgoing pose")
	var guard := 0
	while _lab.blend_active() and guard < 240:
		_lab.advance_blend_preview(1.0 / 60.0)
		guard += 1
	expect(not _lab.blend_active(), "Endpoint: preview finishes")
	expect(absf(_lab.phase.value - _lab.blend_end_phase()) <= 0.001,
		"Endpoint: phase slider holds the incoming end phase")
	var end_frame: RefCounted = _lab.appearance.pose_frame(0.0)
	_check_rest_offsets("Endpoint")
	_check_final_frame("Endpoint")
	var end_expected := _sample_expected("Jog_Fwd", _lab.phase.value)
	expect(end_frame != null and end_expected != null, "Endpoint: end frames captured")
	if end_frame != null and end_expected != null:
		expect(_frame_rotation_delta_deg(end_frame, end_expected) <= ROTATION_TOLERANCE_DEG,
			"Endpoint: final pose equals the incoming pose")


func _check_non_loop_phase_one(jump: int, jog: int) -> void:
	_lab.set_blend_preview_enabled(false)
	_lab.select_clip(jump)
	expect(not _check_retarget.clip_loops(&"Jump_Start"),
		"Non-loop phase 1: Jump_Start is authored non-loop")
	_lab.scrub(1.0)
	var outgoing_end: RefCounted = _lab.appearance.pose_frame(0.0)
	_lab.scrub(0.0)
	var outgoing_start: RefCounted = _lab.appearance.pose_frame(0.0)
	_lab.scrub(1.0)

	_lab.set_blend_preview_enabled(true)
	_lab.select_clip(jog)
	expect(_lab.blend_active(), "Non-loop phase 1: preview starts")
	expect(_lab.blend_from_clip() == "Jump_Start" and _lab.blend_to_clip() == "Jog_Fwd",
		"Non-loop phase 1: outgoing and incoming clips are named")
	var first_frame: RefCounted = _lab.appearance.pose_frame(0.0)
	expect(first_frame != null and outgoing_end != null and outgoing_start != null,
		"Non-loop phase 1: first frames captured")
	if first_frame != null and outgoing_end != null and outgoing_start != null:
		expect(_frame_rotation_delta_deg(first_frame, outgoing_end) <= ROTATION_TOLERANCE_DEG,
			"Non-loop phase 1: first blend frame is the outgoing end pose")
		expect(_frame_rotation_delta_deg(first_frame, outgoing_start) > ROTATION_TOLERANCE_DEG,
			"Non-loop phase 1: first blend frame is not the outgoing start pose")
	_lab.advance_blend_preview(1.0 / 60.0)
	var advanced_frame: RefCounted = _lab.appearance.pose_frame(0.0)
	var blend_duration: float = _lab.BLEND_PREVIEW_DURATION_S
	var incoming_duration: float = _lab.retarget.duration_seconds()
	var alpha: float = (1.0 / 60.0) / blend_duration
	var incoming_phase: float = alpha * blend_duration / incoming_duration
	var incoming_frame := _sample_expected("Jog_Fwd", incoming_phase)
	var expected_blend := PoseBlend.new()
	var expected_applied := incoming_frame != null and outgoing_end != null \
		and expected_blend.apply(_skeleton, _body, outgoing_end, incoming_frame, alpha)
	expect(expected_applied, "Non-loop phase 1: expected clamped blend applies")
	var expected_frame: RefCounted = _lab.appearance.pose_frame(0.0)
	expect(advanced_frame != null and expected_frame != null,
		"Non-loop phase 1: clamped comparison frames captured")
	if advanced_frame != null and expected_frame != null:
		expect(_frame_rotation_delta_deg(advanced_frame, expected_frame) <= ROTATION_TOLERANCE_DEG,
			"Non-loop phase 1: outgoing remains clamped to end after the first step")
	_lab.cancel_blend_preview(false)
	_lab.set_blend_preview_enabled(false)


func _check_cancel(walk: int, jog: int) -> void:
	_lab.set_blend_preview_enabled(true)
	_lab.select_clip(walk)
	_lab.select_clip(jog)
	expect(_lab.blend_active(), "Cancel: preview started")
	for frame: int in 3:
		_lab.advance_blend_preview(1.0 / 60.0)
	_lab.cancel_blend_preview()
	expect(not _lab.blend_active(), "Cancel: preview stops")
	var frame: RefCounted = _lab.appearance.pose_frame(0.0)
	_check_rest_offsets("Cancel")
	_check_final_frame("Cancel")
	var expected := _sample_expected("Jog_Fwd", _lab.phase.value)
	expect(frame != null and expected != null, "Cancel: frames captured")
	if frame != null and expected != null:
		expect(_frame_rotation_delta_deg(frame, expected) <= ROTATION_TOLERANCE_DEG,
			"Cancel: raw incoming pose is restored")


func _check_scrub(walk: int, jog: int) -> void:
	_lab.set_blend_preview_enabled(true)
	_lab.select_clip(walk)
	_lab.select_clip(jog)
	expect(_lab.blend_active(), "Scrub: preview started")
	_lab.scrub(0.4)
	expect(not _lab.blend_active(), "Scrub: preview stops")
	expect(is_equal_approx(_lab.phase.value, 0.4), "Scrub: phase slider holds 0.4")
	var frame: RefCounted = _lab.appearance.pose_frame(0.0)
	_check_rest_offsets("Scrub")
	_check_final_frame("Scrub")
	var expected := _sample_expected("Jog_Fwd", 0.4)
	expect(frame != null and expected != null, "Scrub: frames captured")
	if frame != null and expected != null:
		expect(_frame_rotation_delta_deg(frame, expected) <= ROTATION_TOLERANCE_DEG,
			"Scrub: raw pose at phase 0.4")


func _check_refit(walk: int, jog: int) -> void:
	_lab.set_blend_preview_enabled(true)
	_lab.select_clip(walk)
	_lab.select_clip(jog)
	expect(_lab.blend_active(), "Refit: preview started")
	for frame: int in 3:
		_lab.advance_blend_preview(1.0 / 60.0)
	_lab._change_morph(0.3, "height")
	expect(not _lab.blend_active(), "Refit: morphology change cancels the preview")
	var frame: RefCounted = _lab.appearance.pose_frame(0.0)
	_check_rest_offsets("Refit")
	_check_final_frame("Refit")
	var expected := _sample_expected("Jog_Fwd", _lab.phase.value)
	expect(frame != null and expected != null, "Refit: frames captured")
	if frame != null and expected != null:
		expect(_frame_rotation_delta_deg(frame, expected) <= ROTATION_TOLERANCE_DEG,
			"Refit: raw incoming pose after refit")


func _clip_index(clip_name: String) -> int:
	if _lab == null or _lab.clip_menu == null:
		return -1
	for index: int in _lab.clip_menu.item_count:
		if _lab.clip_menu.get_item_text(index) == clip_name:
			return index
	return -1


func _sample_expected(clip_name: String, phase: float) -> RefCounted:
	if _check_retarget == null:
		return null
	if not _check_retarget.select_clip(StringName(clip_name)):
		return null
	var duration: float = _check_retarget.duration_seconds()
	if duration <= 0.0:
		return null
	if not _check_retarget.sample(clampf(phase, 0.0, 1.0) * duration):
		return null
	return _lab.appearance.pose_frame(0.0)


func _frame_rotation_delta_deg(frame_a: RefCounted, frame_b: RefCounted) -> float:
	if frame_a == null or frame_b == null:
		return INF
	var to_skeleton := _skeleton.global_transform.affine_inverse() * _body.global_transform
	var maximum := 0.0
	for index: int in _skeleton.get_bone_count():
		var a := _local_rotation(frame_a, index, to_skeleton)
		var b := _local_rotation(frame_b, index, to_skeleton)
		var dot := clampf(absf(a.dot(b)), 0.0, 1.0)
		maximum = maxf(maximum, rad_to_deg(2.0 * acos(dot)))
	return maximum


func _local_rotation(frame: RefCounted, index: int, to_skeleton: Transform3D) -> Quaternion:
	var name := _skeleton.get_bone_name(index)
	var pose: Dictionary = frame.pose
	var global: Transform3D = to_skeleton * (pose[name] as Transform3D)
	var parent := _skeleton.get_bone_parent(index)
	if parent < 0:
		return global.basis.get_rotation_quaternion()
	var parent_global: Transform3D = to_skeleton * (pose[_skeleton.get_bone_name(parent)] as Transform3D)
	return (parent_global.affine_inverse() * global).basis.get_rotation_quaternion()


func _check_rest_offsets(label: String) -> void:
	var pelvis := _skeleton.find_bone("pelvis")
	var maximum := 0.0
	for index: int in _skeleton.get_bone_count():
		if index == pelvis:
			continue
		maximum = maxf(maximum,
			_skeleton.get_bone_pose_position(index).distance_to(_skeleton.get_bone_rest(index).origin))
	expect(maximum <= REST_OFFSET_TOLERANCE_M,
		"%s: rest offsets preserved (max %.8f m)" % [label, maximum])


func _check_final_frame(label: String) -> void:
	var frame: RefCounted = _lab.appearance.pose_frame(0.0)
	expect(frame != null, "%s: final HumanPoseFrame exists" % label)
	if frame == null:
		return
	expect(frame.pose.size() == _skeleton.get_bone_count(),
		"%s: final HumanPoseFrame covers every bone" % label)
	expect(frame.rest.size() == _skeleton.get_bone_count(),
		"%s: final HumanPoseFrame carries every rest transform" % label)
	var finite := true
	for name: StringName in frame.pose:
		var transform: Transform3D = frame.pose[name]
		finite = finite and transform.origin.is_finite() and transform.basis.x.is_finite() \
			and transform.basis.y.is_finite() and transform.basis.z.is_finite()
	expect(finite, "%s: final HumanPoseFrame is finite" % label)


func _finish() -> void:
	print("Lab pose blend: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures == 0 else 1)
