extends SceneTree
## Focused deterministic checks for continuous opt-in Walk preview playback.
##
## Covers playback start/stop without rewinding, loop continuity, one final
## publication per frame, raw fallback at the current time, atomic error
## fallback, blend precedence, and no added root motion.

const LAB: PackedScene = preload("res://labs/animation_lab/animation_lab.tscn")
const DNA = preload("res://systems/character/human_dna.gd")
const Retarget = preload("res://systems/character/animation/human_retarget.gd")
const SoleMeasurement = preload("res://tools/human/animation/sole_measurement.gd")

const MORPHOLOGIES := [
	{"name": "neutral", "values": {}},
	{"name": "short_feminine", "values": {"gender": -0.55, "height": -0.65, "weight": 0.45}},
	{"name": "tall_muscular", "values": {"height": 0.55, "muscle": 0.7, "shoulders": 0.5}},
	{"name": "tall_extreme", "values": {"height": 1.0}},
]
const SAMPLE_COUNT := 48
const PHASE_STEP := 1.0 / 47.0
const ABOVE_FLOOR_M := 0.0
const THIRTEEN_MM := 0.013
const SOLE_TOLERANCE_M := 0.002
const SEAM_CORRECTION_EPSILON_M := 0.00001
const TIME_EPSILON := 0.00001
const POSE_EPSILON := 0.00001
const ROOT_EPSILON := 0.000001
const MAX_FRAME_CORRECTION_STEP_M := 0.02
const DT_NORMAL := 1.0 / 120.0
const DT_SPIKE := 1.0 / 30.0

var checks: int = 0
var failures: int = 0
var _lab: Control
var _skeleton: Skeleton3D
var _body: MeshInstance3D
var _independent: RefCounted
var _measurement: RefCounted
var _rest: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_lab = LAB.instantiate()
	root.add_child(_lab)
	await process_frame
	_lab.set_process(false)
	_expect(bool(_lab.ready_to_sample), "lab is ready")
	if not bool(_lab.ready_to_sample):
		_finish()
		return
	_skeleton = _lab.appearance.adaptive_rig.skeleton
	_body = _lab.appearance.body_mesh()
	_independent = Retarget.new()
	_expect(_independent.bind(root, _skeleton), "independent retarget binds")
	var walk := _clip_index("Walk")
	var jog := _clip_index("Jog_Fwd")
	_expect(walk > 0 and jog > 0, "Walk and Jog_Fwd are listed")
	if walk <= 0 or jog <= 0:
		_finish()
		return
	_check_continuous(walk, jog)
	if _build_measurement():
		_check_sole_lift(walk)
	_lab.queue_free()
	_finish()


func _check_sole_lift(walk: int) -> void:
	for identity: Dictionary in MORPHOLOGIES:
		_expect(_apply_identity(identity["values"]), identity["name"] + ": morphology applies for sole sweep")
		_lab.select_clip(walk)
		_lab.set_walk_vertical_preview(false)
		_lab.scrub(0.0)
		_measurement.refresh_mixed()
		_rest = _measurement.measure_rest()
		_expect(not _rest.is_empty(), identity["name"] + ": sole rest exists")
		if _rest.is_empty():
			continue
		_lab.set_walk_vertical_controls_visible(true)
		_lab.set_walk_vertical_preview(true)
		_expect(_lab.walk_vertical_applied(), identity["name"] + ": sole sweep preview applies")
		if not _lab.walk_vertical_applied():
			continue
		_check_sole_identity(identity["name"])
		_lab.set_walk_vertical_preview(false)
	_apply_identity({})
	_lab.select_clip(walk)


func _check_sole_identity(name: String) -> void:
	var duration: float = _lab.retarget.duration_seconds()
	_expect(duration > 0.0, name + ": sole sweep duration is positive")
	if duration <= 0.0:
		return
	var stats := {}
	var nearest := {}
	for side: String in ["left", "right"]:
		stats[side] = {
			"max_command": 0.0, "lift_at_max": 0.0, "max_follow_error": 0.0,
			"above_count": 0, "above_max_lift": 0.0, "above_max_raw": 0.0,
			"above_max_command": 0.0, "above_max_delta": 0.0,
		}
		nearest[side] = {"distance": INF, "command": 0.0, "raw": 0.0, "lift": 0.0, "above": false}
	for index: int in SAMPLE_COUNT:
		var phase := float(index) * PHASE_STEP
		_lab.retarget.select_clip(StringName("Walk"))
		_lab.retarget.sample(phase * duration)
		var transforms_before: Array[Transform3D] = _measurement.skinning_transforms()
		var raw := {}
		for side: String in ["left", "right"]:
			raw[side] = float(_measurement.measure_side(side, transforms_before, _rest["sides"][side])["sole_y_m"])
		_expect(_lab._apply_walk_vertical_at_current_time(), name + ": playback correction applies at a fixed phase")
		var result: Dictionary = _lab.walk_vertical_result()
		var transforms_after: Array[Transform3D] = _measurement.skinning_transforms()
		for side: String in ["left", "right"]:
			var command := float(result.get(side + "_m", 0.0))
			var post := float(_measurement.measure_side(side, transforms_after, _rest["sides"][side])["sole_y_m"])
			var lift := post - float(raw[side])
			var delta := lift - command
			var entry: Dictionary = stats[side]
			if command > float(entry["max_command"]):
				entry["max_command"] = command
				entry["lift_at_max"] = lift
			entry["max_follow_error"] = maxf(float(entry["max_follow_error"]), absf(delta))
			if float(raw[side]) > ABOVE_FLOOR_M:
				entry["above_count"] = int(entry["above_count"]) + 1
				if lift > float(entry["above_max_lift"]):
					entry["above_max_lift"] = lift
					entry["above_max_raw"] = float(raw[side])
					entry["above_max_command"] = command
					entry["above_max_delta"] = delta
			var target_distance := absf(command - THIRTEEN_MM)
			var near: Dictionary = nearest[side]
			if target_distance < float(near["distance"]):
				near["distance"] = target_distance
				near["command"] = command
				near["raw"] = float(raw[side])
				near["lift"] = lift
				near["above"] = float(raw[side]) > ABOVE_FLOOR_M
			_expect(is_finite(post) and is_finite(lift), name + " " + side + ": sole lift is finite")
	for side: String in ["left", "right"]:
		var entry: Dictionary = stats[side]
		var near: Dictionary = nearest[side]
		_expect(float(entry["max_command"]) >= 0.0, name + " " + side + ": command is non-negative")
		_expect(float(entry["max_follow_error"]) <= SOLE_TOLERANCE_M,
			name + " " + side + ": sole lift follows the ankle command")
		print("SOLE_LIFT ", name, " ", side,
			" max_ankle_cmd_m=", snappedf(float(entry["max_command"]), 0.000001),
			" sole_lift_at_max_m=", snappedf(float(entry["lift_at_max"]), 0.000001),
			" lift_minus_cmd_m=", snappedf(float(entry["lift_at_max"]) - float(entry["max_command"]), 0.000001),
			" max_follow_error_m=", snappedf(float(entry["max_follow_error"]), 0.000001),
			" above_floor_samples=", entry["above_count"],
			" above_max_raw_m=", snappedf(float(entry["above_max_raw"]), 0.000001),
			" above_max_lift_m=", snappedf(float(entry["above_max_lift"]), 0.000001),
			" above_cmd_m=", snappedf(float(entry["above_max_command"]), 0.000001),
			" above_lift_minus_cmd_m=", snappedf(float(entry["above_max_delta"]), 0.000001),
			" nearest13_cmd_m=", snappedf(float(near["command"]), 0.000001),
			" nearest13_raw_m=", snappedf(float(near["raw"]), 0.000001),
			" nearest13_lift_m=", snappedf(float(near["lift"]), 0.000001),
			" nearest13_lift_minus_cmd_m=", snappedf(float(near["lift"]) - float(near["command"]), 0.000001),
			" nearest13_above=", near["above"],
			" nearest13_distance_m=", snappedf(float(near["distance"]), 0.000001))


func _apply_identity(values: Dictionary) -> bool:
	var dna: RefCounted = DNA.new()
	for key: String in values:
		dna.set_morph(key, values[key])
	_lab.identity = dna
	if not _lab.appearance.apply_anatomy(dna):
		return false
	_lab.retarget.resample()
	return true


func _build_measurement() -> bool:
	var arrays: Array = _body.mesh.surface_get_arrays(0)
	var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var skin: Skin = _body.skin
	if skin == null or base.is_empty() or bones.size() % base.size() != 0:
		_expect(false, "sole measurement: skinned body data exists")
		return false
	var stride := bones.size() / base.size()
	var bind_bones := PackedInt32Array()
	bind_bones.resize(skin.get_bind_count())
	for bind: int in skin.get_bind_count():
		var bind_name: StringName = skin.get_bind_name(bind)
		bind_bones[bind] = _skeleton.find_bone(bind_name) if not bind_name.is_empty() else skin.get_bind_bone(bind)
	var vertex_binds: Array[PackedInt32Array] = []
	var vertex_weights: Array[PackedFloat32Array] = []
	vertex_binds.resize(base.size())
	vertex_weights.resize(base.size())
	var sole := {"left": PackedInt32Array(), "right": PackedInt32Array()}
	for vertex: int in base.size():
		var binds := PackedInt32Array()
		var values := PackedFloat32Array()
		var dominant := -1
		var dominant_weight := 0.0
		for slot: int in stride:
			var weight := weights[vertex * stride + slot]
			if weight <= 0.0:
				continue
			var bind := bones[vertex * stride + slot]
			binds.append(bind)
			values.append(weight)
			if weight > dominant_weight:
				dominant_weight = weight
				dominant = bind
		vertex_binds[vertex] = binds
		vertex_weights[vertex] = values
		if dominant < 0:
			continue
		var bone_name := String(_skeleton.get_bone_name(bind_bones[dominant]))
		for side: String in ["left", "right"]:
			if bone_name in (["foot_l", "ball_l"] if side == "left" else ["foot_r", "ball_r"]):
				var indices: PackedInt32Array = sole[side]
				indices.append(vertex)
				sole[side] = indices
	_measurement = SoleMeasurement.new()
	var to_body: Transform3D = _body.global_transform.affine_inverse() * _skeleton.global_transform
	if not _measurement.bind(_skeleton, _body, skin, to_body, bind_bones, vertex_binds, vertex_weights, sole):
		_expect(false, "sole measurement: helper binds")
		return false
	_rest = _measurement.measure_rest()
	return not _rest.is_empty()


func _check_continuous(walk: int, jog: int) -> void:
	_lab.select_clip(walk)
	_lab.set_walk_vertical_controls_visible(true)
	_lab.set_walk_vertical_preview(false)
	_lab.scrub(0.0)
	var root_before: Transform3D = _lab.preview.model.global_transform
	var body_before: Transform3D = _body.global_transform
	_lab.set_walk_vertical_preview(true)
	_expect(_lab.walk_vertical_applied(), "continuous: preview starts paused")
	var duration: float = _lab.retarget.duration_seconds()
	_expect(duration > 0.0, "continuous: Walk duration is positive")
	if not _lab.walk_vertical_applied() or duration <= 0.0:
		return
	_set_play(true)
	_expect(_lab.walk_vertical_applied(), "continuous: playback start keeps preview applied")
	_expect(_lab.play_toggle.button_pressed, "continuous: playback is running")
	var previous_time: float = _lab.retarget.time_seconds()
	var previous_correction := _correction_pair()
	var key: String = _lab.walk_vertical_key()
	for side: String in ["left", "right"]:
		var seam_value := absf(float(_lab.walk_vertical.correction_at(1.0, side, key))
			- float(_lab.walk_vertical.correction_at(0.0, side, key)))
		_expect(seam_value <= SEAM_CORRECTION_EPSILON_M,
			"continuous: cubic seam correction value is continuous")
	var frames := 180
	for frame: int in frames:
		var dt := DT_SPIKE if frame % 17 == 0 else DT_NORMAL
		_lab._process(dt)
		var expected := fposmod(previous_time + dt, duration)
		var now: float = _lab.retarget.time_seconds()
		_expect(absf(now - expected) <= TIME_EPSILON, "continuous: retarget time advances without reset")
		_expect(_lab.walk_vertical_applied(), "continuous: preview remains applied during playback")
		var current := _correction_pair()
		var step := absf(float(current["left"]) - float(previous_correction["left"]))
		step = maxf(step, absf(float(current["right"]) - float(previous_correction["right"])))
		_expect(step <= MAX_FRAME_CORRECTION_STEP_M, "continuous: frame correction step is bounded")
		_expect(_lab.preview.model.global_transform.is_equal_approx(root_before),
			"continuous: no model root translation during playback")
		_expect(_body.global_transform.is_equal_approx(body_before),
			"continuous: no body root translation during playback")
		previous_time = now
		previous_correction = current
	var stop_time: float = _lab.retarget.time_seconds()
	var stop_pose: RefCounted = _lab.appearance.pose_frame(0.0)
	_set_play(false)
	_expect(absf(_lab.retarget.time_seconds() - stop_time) <= TIME_EPSILON,
		"continuous: stopping playback does not rewind time")
	_expect(_lab.walk_vertical_applied(), "continuous: stopping playback keeps preview applied")
	_lab._process(DT_NORMAL)
	_expect(absf(_lab.retarget.time_seconds() - stop_time) <= TIME_EPSILON,
		"continuous: paused frame does not advance time")
	_expect(_frames_close(_lab.appearance.pose_frame(0.0), stop_pose),
		"continuous: paused frame keeps the final pose")
	_set_play(true)
	var resumed_time: float = _lab.retarget.time_seconds()
	_lab._process(DT_NORMAL)
	_expect(absf(_lab.retarget.time_seconds() - fposmod(resumed_time + DT_NORMAL, duration)) <= TIME_EPSILON,
		"continuous: restart continues from the stopped time")
	var before_fallback_time: float = _lab.retarget.time_seconds()
	_lab.set_walk_vertical_preview(false)
	_expect(not _lab.walk_vertical_applied(), "fallback: toggle clears preview")
	_expect(absf(_lab.retarget.time_seconds() - before_fallback_time) <= TIME_EPSILON,
		"fallback: raw publish does not rewind time")
	var fallback_time: float = _lab.retarget.time_seconds()
	var raw_frame: RefCounted = _lab.appearance.pose_frame(0.0)
	var raw_expected := _sample_raw("Walk", fallback_time)
	_expect(_frames_close(raw_frame, raw_expected), "fallback: raw pose matches the current time")
	_lab.set_walk_vertical_preview(true)
	_expect(not _lab.walk_vertical_applied(), "fallback: preview cannot be enabled during playback")
	_set_play(false)
	_lab.select_clip(walk)
	_lab.scrub(0.2)
	_lab.set_walk_vertical_preview(true)
	_expect(_lab.walk_vertical_applied(), "error fallback: preview starts paused")
	var original = _lab.walk_vertical
	_lab.walk_vertical = FailingWalk.new()
	_set_play(true)
	var error_time: float = _lab.retarget.time_seconds()
	_lab._process(DT_NORMAL)
	_expect(not _lab.walk_vertical_applied(), "error fallback: failed correction clears preview")
	_expect(absf(_lab.retarget.time_seconds() - fposmod(error_time + DT_NORMAL, duration)) <= TIME_EPSILON,
		"error fallback: failed correction does not rewind time")
	var error_pose: RefCounted = _lab.appearance.pose_frame(0.0)
	var error_raw := _sample_raw("Walk", _lab.retarget.time_seconds())
	_expect(_frames_close(error_pose, error_raw),
		"error fallback: raw current-time pose is published")
	_lab.walk_vertical = original
	_set_play(false)
	_lab.select_clip(walk)
	_lab.set_walk_vertical_preview(true)
	_set_play(true)
	_lab.set_blend_preview_controls_visible(true)
	_lab.set_blend_preview_enabled(true)
	_lab.select_clip(jog)
	_expect(not _lab.walk_vertical_applied(), "blend: Walk preview is removed")
	_expect(_lab.blend_active(), "blend: existing blend path starts")
	_lab.cancel_blend_preview(true)
	_expect(not _lab.blend_active(), "blend: existing blend path cancels")
	_expect(not _lab.walk_vertical_applied(), "blend: no Walk correction after cancel")


func _set_play(pressed: bool) -> void:
	_lab.play_toggle.set_pressed_no_signal(pressed)
	_lab._on_play_toggled(pressed)


func _correction_pair() -> Dictionary:
	var result: Dictionary = _lab.walk_vertical_result()
	return {"left": float(result.get("left_m", 0.0)), "right": float(result.get("right_m", 0.0))}


func _sample_raw(clip: String, time: float) -> RefCounted:
	if _independent == null or not _independent.select_clip(StringName(clip)):
		return null
	if not _independent.sample(clampf(time, 0.0, _independent.duration_seconds())):
		return null
	return _lab.appearance.pose_frame(0.0)


func _frames_close(first: RefCounted, second: RefCounted) -> bool:
	if first == null or second == null or first.pose.size() != second.pose.size():
		return false
	for name: StringName in first.pose:
		if not second.pose.has(name):
			return false
		var a: Transform3D = first.pose[name]
		var b: Transform3D = second.pose[name]
		if a.origin.distance_to(b.origin) > POSE_EPSILON:
			return false
		if a.basis.x.distance_to(b.basis.x) > POSE_EPSILON:
			return false
		if a.basis.y.distance_to(b.basis.y) > POSE_EPSILON:
			return false
		if a.basis.z.distance_to(b.basis.z) > POSE_EPSILON:
			return false
	return true


func _clip_index(clip_name: String) -> int:
	for index: int in _lab.clip_menu.item_count:
		if _lab.clip_menu.get_item_text(index) == clip_name:
			return index
	return -1


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: ", message)


func _finish() -> void:
	print("Walk preview playback: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures == 0 else 1)


class FailingWalk:
	func calibration_key(_morphs: Dictionary) -> String:
		return "neutral"

	func apply(skeleton: Skeleton3D, _phase: float, _key: String) -> Dictionary:
		var thigh := skeleton.find_bone("thigh_l")
		if thigh >= 0:
			skeleton.set_bone_pose_rotation(thigh, Quaternion(Vector3.RIGHT, 0.2))
			skeleton.force_update_all_bone_transforms()
		return {"ok": false, "reason": "forced playback failure"}
