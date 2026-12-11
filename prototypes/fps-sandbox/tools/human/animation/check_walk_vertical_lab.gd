extends SceneTree
## Standalone checks for the opt-in Animation Lab Walk vertical IK preview.
##
## Verifies all four exact probe morphologies against the three-tap probe
## evidence using actual post-IK skinned soles. Morphologies are selected by
## exact identity; no interpolation across identities is permitted.

const LAB: PackedScene = preload("res://labs/animation_lab/animation_lab.tscn")
const DNA = preload("res://systems/character/human_dna.gd")
const LimbIK = preload("res://systems/character/animation/human_limb_ik.gd")
const SoleMeasurement = preload("res://tools/human/animation/sole_measurement.gd")

const SAMPLE_COUNT := 48
const PHASE_STEP := 1.0 / float(SAMPLE_COUNT - 1)
const POST_TOLERANCE_M := 0.00005
const FOLLOW_TOLERANCE_M := 0.00005
const SWING_TOLERANCE_M := 0.0001
const SEAM_TOLERANCE_M := 0.00001
const IDENTITIES := [
	{
		"name": "neutral", "values": {},
		"expected": {
			"left": {"post_min_m": -0.00251010805368423, "active_samples": 23, "follow_max_m": 4.1743118345039e-05, "swing_lift_m": 0.00132131576538086},
			"right": {"post_min_m": -0.00188774615526199, "active_samples": 17, "follow_max_m": 3.05066350847483e-07, "swing_lift_m": 0.000261239241808653},
		},
	},
	{
		"name": "short_feminine", "values": {"gender": -0.55, "height": -0.65, "weight": 0.45},
		"expected": {
			"left": {"post_min_m": -0.00166433479171246, "active_samples": 22, "follow_max_m": 2.25751136895269e-07, "swing_lift_m": 0.000547475181519985},
			"right": {"post_min_m": -0.00162645790260285, "active_samples": 19, "follow_max_m": 1.43120678330888e-05, "swing_lift_m": 0.0},
		},
	},
	{
		"name": "tall_muscular", "values": {"height": 0.55, "muscle": 0.7, "shoulders": 0.5},
		"expected": {
			"left": {"post_min_m": -0.00346962199546397, "active_samples": 21, "follow_max_m": 4.78731635666918e-05, "swing_lift_m": 0.000994899310171604},
			"right": {"post_min_m": -0.00327343330718577, "active_samples": 17, "follow_max_m": 0.000122908895718865, "swing_lift_m": 0.00339530408382416},
		},
	},
	{
		"name": "tall_extreme", "values": {"height": 1.0},
		"expected": {
			"left": {"post_min_m": -0.00388924707658589, "active_samples": 26, "follow_max_m": 3.63355502486229e-06, "swing_lift_m": 0.00398720800876617},
			"right": {"post_min_m": -0.00382627476938069, "active_samples": 25, "follow_max_m": 0.000276724254945293, "swing_lift_m": 0.0},
		},
	},
]

var checks: int = 0
var failures: int = 0
var _lab: Control
var _skeleton: Skeleton3D
var _body: MeshInstance3D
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
	_expect(_skeleton != null and _body != null, "lab skeleton and body exist")
	if _skeleton == null or _body == null:
		_finish()
		return
	if not _build_measurement():
		_finish()
		return
	var walk := _clip_index("Walk")
	var idle := _clip_index("Idle")
	var jog := _clip_index("Jog_Fwd")
	_expect(walk > 0 and idle > 0 and jog > 0, "Walk, Idle and Jog_Fwd are listed")
	if walk <= 0 or idle <= 0 or jog <= 0:
		_finish()
		return
	_expect(not _lab.walk_vertical_toggle.visible, "Walk IK controls are hidden by default")
	_expect(not _lab.walk_vertical_preview_enabled(), "Walk IK preview is disabled by default")
	_check_raw_default(walk)
	for identity: Dictionary in IDENTITIES:
		_check_identity(identity, walk)
	_check_conflicts(walk)
	_check_partial_atomicity()
	_check_failure_restore(walk)
	_check_non_neutral(walk)
	_check_protection(walk, idle, jog)
	_lab.queue_free()
	_finish()


func _check_raw_default(walk: int) -> void:
	_lab.select_clip(walk)
	_expect(not _lab.walk_vertical_applied(), "raw default: preview is not applied")
	_expect(_lab.walk_vertical_status_text().contains("raw"), "raw default: status is raw")
	_lab.scrub(0.25)
	_expect(not _lab.walk_vertical_applied(), "raw default: scrub keeps the raw path")
	var frame: RefCounted = _lab.appearance.pose_frame(0.0)
	_expect(frame != null and frame.pose.size() == _skeleton.get_bone_count(),
		"raw default: final frame covers every bone")


func _check_identity(identity: Dictionary, walk: int) -> void:
	var name: String = identity["name"]
	_expect(_apply_identity(identity["values"]), name + ": exact morphology applies")
	_lab.select_clip(walk)
	_lab.set_walk_vertical_preview(false)
	_measurement.refresh_mixed()
	_rest = _measurement.measure_rest()
	_expect(not _rest.is_empty(), name + ": measurement rest exists")
	if _rest.is_empty():
		return
	var pre := {"left": PackedFloat32Array(), "right": PackedFloat32Array()}
	for index: int in SAMPLE_COUNT:
		var phase := float(index) * PHASE_STEP
		_lab.scrub(phase)
		var transforms: Array[Transform3D] = _measurement.skinning_transforms()
		for side: String in ["left", "right"]:
			var values: PackedFloat32Array = pre[side]
			values.append(float(_measurement.measure_side(side, transforms, _rest["sides"][side])["sole_y_m"]))
			pre[side] = values
	_lab.set_walk_vertical_controls_visible(true)
	_lab.set_walk_vertical_preview(true)
	_expect(_lab.walk_vertical_preview_enabled(), name + ": preview toggle is on")
	_expect(_lab.walk_vertical_applied(), name + ": preview applies")
	if not _lab.walk_vertical_applied():
		return
	_expect(_lab.walk_vertical_key() == name, name + ": exact identity is selected")
	var post := {"left": PackedFloat32Array(), "right": PackedFloat32Array()}
	var corr := {"left": PackedFloat32Array(), "right": PackedFloat32Array()}
	var clamped_total := 0
	var failed_total := 0
	for index: int in SAMPLE_COUNT:
		var phase := float(index) * PHASE_STEP
		_lab.scrub(phase)
		var result: Dictionary = _lab.walk_vertical_result()
		clamped_total += int(result.get("clamped_samples", 0))
		failed_total += int(result.get("failed_samples", 0))
		var transforms: Array[Transform3D] = _measurement.skinning_transforms()
		for side: String in ["left", "right"]:
			var values: PackedFloat32Array = post[side]
			values.append(float(_measurement.measure_side(side, transforms, _rest["sides"][side])["sole_y_m"]))
			post[side] = values
			var corrections: PackedFloat32Array = corr[side]
			corrections.append(float(_lab.walk_vertical.correction_at(phase, side, name)))
			corr[side] = corrections
	_expect(clamped_total == 0, name + ": no clamped samples")
	_expect(failed_total == 0, name + ": no failed IK samples")
	var grid_post_min := {"left": INF, "right": INF}
	for side: String in ["left", "right"]:
		var metrics := _metrics(pre[side], post[side], corr[side])
		var expected: Dictionary = identity["expected"][side]
		grid_post_min[side] = float(metrics["post_min_m"])
		var post_delta := absf(float(metrics["post_min_m"]) - float(expected["post_min_m"]))
		var follow_delta := absf(float(metrics["follow_max_m"]) - float(expected["follow_max_m"]))
		var swing_delta := absf(float(metrics["swing_lift_m"]) - float(expected["swing_lift_m"]))
		_expect(post_delta <= POST_TOLERANCE_M,
			"%s %s: post min matches probe (delta %.6f m)" % [name, side, post_delta])
		_expect(int(metrics["active_samples"]) == int(expected["active_samples"]),
			"%s %s: active sample count matches probe" % [name, side])
		_expect(follow_delta <= FOLLOW_TOLERANCE_M,
			"%s %s: follow error matches probe (delta %.6f m)" % [name, side, follow_delta])
		_expect(swing_delta <= SWING_TOLERANCE_M,
			"%s %s: swing lift matches probe (delta %.6f m)" % [name, side, swing_delta])
		_expect(float(metrics["seam_post_delta_m"]) <= SEAM_TOLERANCE_M,
			"%s %s: seam post delta is zero" % [name, side])
		_expect(float(metrics["seam_correction_delta_m"]) <= SEAM_TOLERANCE_M,
			"%s %s: seam correction delta is zero" % [name, side])
		print("HELPER ", name, " ", side,
			" post_min_m=", snappedf(float(metrics["post_min_m"]), 0.000000001),
			" probe_post_min_m=", snappedf(float(expected["post_min_m"]), 0.000000001),
			" delta_m=", snappedf(post_delta, 0.000000001),
			" active=", metrics["active_samples"],
			" probe_active=", expected["active_samples"],
			" follow_max_m=", snappedf(float(metrics["follow_max_m"]), 0.000000001),
			" swing_lift_m=", snappedf(float(metrics["swing_lift_m"]), 0.000000001))
	var cubic_off := _check_off_grid(name, walk, grid_post_min)
	_check_velocity_mismatch(name)
	_check_cubic_envelope(name)
	_check_linear_comparator(name, walk, cubic_off)
	_lab.set_walk_vertical_preview(false)
	_expect(not _lab.walk_vertical_applied(), name + ": preview off removes correction")


func _check_off_grid(name: String, _walk: int, grid_post_min: Dictionary) -> Dictionary:
	var off_grid_min := {"left": INF, "right": INF}
	var off_grid_max := {"left": -INF, "right": -INF}
	var off_grid_peak_phase := {"left": 0.0, "right": 0.0}
	for index: int in SAMPLE_COUNT - 1:
		var phase := (float(index) + 0.5) * PHASE_STEP
		_lab.scrub(phase)
		var transforms: Array[Transform3D] = _measurement.skinning_transforms()
		for side: String in ["left", "right"]:
			var value := float(_measurement.measure_side(side, transforms, _rest["sides"][side])["sole_y_m"])
			if value < float(off_grid_min[side]):
				off_grid_min[side] = value
			if value > float(off_grid_max[side]):
				off_grid_max[side] = value
				off_grid_peak_phase[side] = phase
	for side: String in ["left", "right"]:
		var grid_value := float(grid_post_min[side])
		var off_value := float(off_grid_min[side])
		var delta := off_value - grid_value
		_expect(is_finite(off_value), name + " " + side + ": off-grid residual is finite")
		print("CUBIC_LAB ", name, " ", side,
			" grid_post_min_m=", snappedf(grid_value, 0.000000001),
			" offgrid_post_min_m=", snappedf(off_value, 0.000000001),
			" delta_m=", snappedf(delta, 0.000000001),
			" offgrid_max_y_m=", snappedf(float(off_grid_max[side]), 0.000000001),
			" max_y_phase=", snappedf(float(off_grid_peak_phase[side]), 0.000001))
	return off_grid_min


func _check_velocity_mismatch(name: String) -> void:
	var duration: float = _lab.retarget.duration_seconds()
	_expect(duration > 0.0, name + ": Walk duration is positive")
	if duration <= 0.0:
		return
	var dt := duration / float(SAMPLE_COUNT - 1)
	for side: String in ["left", "right"]:
		var cubic_seam := _seam_mismatch(side, name, true, dt)
		var cubic_key := _key_mismatch(side, name, true, dt)
		var linear := _linear_velocity_mismatch(side, name, dt)
		_expect(float(cubic_seam["mismatch"]) <= 0.01,
			name + " " + side + ": cubic seam derivative is continuous")
		_expect(float(cubic_key["mismatch"]) <= 0.01,
			name + " " + side + ": cubic key derivatives are continuous")
		print("VELOCITY_CUBIC ", name, " ", side,
			" seam_mismatch_m_s=", snappedf(float(cubic_seam["mismatch"]), 0.000001),
			" key_mismatch_max_m_s=", snappedf(float(cubic_key["mismatch"]), 0.000001),
			" key_phase=", snappedf(float(cubic_key["phase"]), 0.000001))
		print("VELOCITY_LINEAR ", name, " ", side,
			" seam_mismatch_m_s=", snappedf(float(linear["seam_mismatch"]), 0.0001),
			" key_mismatch_max_m_s=", snappedf(float(linear["key_mismatch"]), 0.0001),
			" key_phase=", snappedf(float(linear["phase"]), 0.000001),
			" key_left_m_s=", snappedf(float(linear["left"]), 0.0001),
			" key_right_m_s=", snappedf(float(linear["right"]), 0.0001))


func _seam_mismatch(side: String, name: String, cubic: bool, dt: float) -> Dictionary:
	var epsilon := 0.000001
	var left := (_sample_velocity(1.0 - epsilon, side, name, cubic)
		- _sample_velocity(1.0 - 2.0 * epsilon, side, name, cubic)) / (epsilon * dt)
	var right := (_sample_velocity(epsilon, side, name, cubic)
		- _sample_velocity(0.0, side, name, cubic)) / (epsilon * dt)
	return {"mismatch": absf(left - right), "left": left, "right": right}


func _key_mismatch(side: String, name: String, cubic: bool, dt: float) -> Dictionary:
	var epsilon := 0.000001
	var max_mismatch := 0.0
	var max_phase := 0.0
	var max_left := 0.0
	var max_right := 0.0
	for key: int in range(1, SAMPLE_COUNT - 1):
		var phase := float(key) * PHASE_STEP
		var left := (_sample_velocity(phase, side, name, cubic)
			- _sample_velocity(phase - epsilon, side, name, cubic)) / (epsilon * dt)
		var right := (_sample_velocity(phase + epsilon, side, name, cubic)
			- _sample_velocity(phase, side, name, cubic)) / (epsilon * dt)
		var mismatch := absf(left - right)
		if mismatch > max_mismatch:
			max_mismatch = mismatch
			max_phase = phase
			max_left = left
			max_right = right
	return {"mismatch": max_mismatch, "phase": max_phase, "left": max_left, "right": max_right}


func _sample_velocity(phase: float, side: String, name: String, cubic: bool) -> float:
	var wrapped := fposmod(phase, 1.0)
	return float(_lab.walk_vertical.correction_at(wrapped, side, name)) if cubic \
		else float(_lab.walk_vertical.correction_at_linear(wrapped, side, name))


func _linear_velocity_mismatch(side: String, name: String, dt: float) -> Dictionary:
	var count := SAMPLE_COUNT - 1
	var slopes := PackedFloat32Array()
	for index: int in count:
		var current := float(_lab.walk_vertical.correction_at_linear(float(index) * PHASE_STEP, side, name))
		var next := float(_lab.walk_vertical.correction_at_linear(float((index + 1) % count) * PHASE_STEP, side, name))
		slopes.append((next - current) / dt)
	var max_mismatch := 0.0
	var max_phase := 0.0
	var max_left := 0.0
	var max_right := 0.0
	for key: int in range(1, count):
		var previous := (key - 1 + count) % count
		var mismatch := absf(slopes[key] - slopes[previous])
		if mismatch > max_mismatch:
			max_mismatch = mismatch
			max_phase = float(key) * PHASE_STEP
			max_left = slopes[previous]
			max_right = slopes[key]
	return {
		"seam_mismatch": absf(slopes[0] - slopes[count - 1]),
		"key_mismatch": max_mismatch,
		"phase": max_phase,
		"left": max_left,
		"right": max_right,
	}


func _check_cubic_envelope(name: String) -> void:
	for side: String in ["left", "right"]:
		var maximum := 0.0
		for key: int in SAMPLE_COUNT - 1:
			maximum = maxf(maximum, float(_lab.walk_vertical.correction_at(float(key) * PHASE_STEP, side, name)))
		var negative := false
		var overshoot := false
		for sample_index: int in SAMPLE_COUNT * 8:
			var value := float(_lab.walk_vertical.correction_at(float(sample_index) / float(SAMPLE_COUNT * 8), side, name))
			negative = negative or value < -0.000000001
			overshoot = overshoot or value > maximum + 0.000000001
		_expect(not negative, name + " " + side + ": cubic stays non-negative")
		_expect(not overshoot, name + " " + side + ": cubic has no overshoot")


func _check_linear_comparator(name: String, walk: int, cubic_off: Dictionary) -> void:
	var linear_min := {"left": INF, "right": INF}
	for index: int in SAMPLE_COUNT - 1:
		var phase := (float(index) + 0.5) * PHASE_STEP
		var corrections := {
			"left": float(_lab.walk_vertical.correction_at_linear(phase, "left", name)),
			"right": float(_lab.walk_vertical.correction_at_linear(phase, "right", name)),
		}
		_expect(_apply_corrections(phase, corrections), name + ": linear comparator IK applies")
		var transforms: Array[Transform3D] = _measurement.skinning_transforms()
		for side: String in ["left", "right"]:
			var value := float(_measurement.measure_side(side, transforms, _rest["sides"][side])["sole_y_m"])
			linear_min[side] = minf(float(linear_min[side]), value)
	for side: String in ["left", "right"]:
		_expect(is_finite(float(linear_min[side])), name + " " + side + ": linear midpoint residual is finite")
		print("COMPARE_MIDPOINT ", name, " ", side,
			" cubic_lab_min_m=", snappedf(float(cubic_off[side]), 0.000000001),
			" linear_comparator_min_m=", snappedf(float(linear_min[side]), 0.000000001),
			" cubic_minus_linear_m=", snappedf(float(cubic_off[side]) - float(linear_min[side]), 0.000000001))
	_lab.select_clip(walk)


func _apply_corrections(phase: float, corrections: Dictionary) -> bool:
	var duration: float = _lab.retarget.duration_seconds()
	if not _lab.retarget.select_clip(StringName("Walk")):
		return false
	if not _lab.retarget.sample(clampf(phase, 0.0, 1.0) * duration):
		return false
	for side: String in ["left", "right"]:
		var shift := float(corrections[side])
		if shift <= 0.0:
			continue
		var suffix := "_l" if side == "left" else "_r"
		var ik: RefCounted = LimbIK.new()
		if not ik.bind(_skeleton, StringName("thigh" + suffix), StringName("calf" + suffix), StringName("foot" + suffix)):
			return false
		var ankle := _skeleton.get_bone_global_pose(_skeleton.find_bone("foot" + suffix)).origin
		var knee := _skeleton.get_bone_global_pose(_skeleton.find_bone("calf" + suffix)).origin
		var hip := _skeleton.get_bone_global_pose(_skeleton.find_bone("thigh" + suffix)).origin
		if not ik.solve(ankle + Vector3.UP * shift, knee - hip):
			return false
	return true


func _check_non_neutral(walk: int) -> void:
	_lab._change_morph(0.2, "height")
	_measurement.refresh_mixed()
	_rest = _measurement.measure_rest()
	_lab.set_walk_vertical_preview(true)
	_expect(not _lab.walk_vertical_applied(), "in-between morphology: preview is unavailable")
	_expect(not _lab.walk_vertical_preview_enabled(), "in-between morphology: toggle stays off")
	_lab._reset_morphs()
	_measurement.refresh_mixed()
	_rest = _measurement.measure_rest()
	_lab.select_clip(walk)


func _check_conflicts(walk: int) -> void:
	_expect(_apply_identity({}), "conflicts: neutral applies")
	_lab.select_clip(walk)
	_lab.set_walk_vertical_preview(false)
	_lab.scrub(0.2)
	var raw_pose := _global_snapshot()
	_lab.set_walk_vertical_controls_visible(true)
	_lab.set_walk_vertical_preview(true)
	_expect(_lab.walk_vertical_applied(), "conflicts: Walk preview is active")
	_expect(not _global_equal(_global_snapshot(), raw_pose), "conflicts: preview actually poses the skeleton")
	_lab.set_blend_preview_controls_visible(true)
	_lab.set_blend_preview_enabled(true)
	_expect(not _lab.walk_vertical_applied(), "conflicts: B clears the Walk preview flag")
	_expect(_global_equal(_global_snapshot(), raw_pose), "conflicts: B restores the raw sample pose")
	_lab.set_blend_preview_enabled(false)
	_lab.select_clip(walk)
	_lab.scrub(0.2)
	raw_pose = _global_snapshot()
	_lab.set_walk_vertical_preview(true)
	_expect(_lab.walk_vertical_applied(), "conflicts: Walk preview is active again")
	_lab.set_idle_grounding(true)
	_expect(not _lab.walk_vertical_applied(), "conflicts: I attempt clears the Walk preview flag")
	_expect(_global_equal(_global_snapshot(), raw_pose), "conflicts: I attempt restores the raw sample pose")
	_lab.set_idle_grounding(false)


func _check_partial_atomicity() -> void:
	var mock := Skeleton3D.new()
	root.add_child(mock)
	var thigh := mock.add_bone("thigh_l")
	var calf := mock.add_bone("calf_l")
	var foot := mock.add_bone("foot_l")
	mock.set_bone_parent(calf, thigh)
	mock.set_bone_parent(foot, calf)
	mock.set_bone_rest(thigh, Transform3D(Basis(), Vector3(0.0, 1.0, 0.0)))
	mock.set_bone_rest(calf, Transform3D(Basis(), Vector3(0.0, -0.3, 0.0)))
	mock.set_bone_rest(foot, Transform3D(Basis(), Vector3(0.0, -0.3, 0.0)))
	mock.reset_bone_poses()
	mock.force_update_all_bone_transforms()
	var before := [mock.get_bone_pose(thigh), mock.get_bone_pose(calf), mock.get_bone_pose(foot)]
	var result: Dictionary = _lab.walk_vertical.apply(mock, 0.0, "neutral")
	_expect(not bool(result.get("ok", true)), "partial IK: missing right chain fails")
	var unchanged := true
	for index: int in 3:
		unchanged = unchanged and mock.get_bone_pose([thigh, calf, foot][index]).is_equal_approx(before[index])
	_expect(unchanged, "partial IK: failed application leaves the skeleton unchanged")
	mock.queue_free()


func _check_failure_restore(walk: int) -> void:
	_expect(_apply_identity({}), "failure restore: neutral applies")
	_lab.select_clip(walk)
	_lab.set_walk_vertical_preview(false)
	_lab.scrub(0.2)
	var raw_pose := _global_snapshot()
	var original: RefCounted = _lab.walk_vertical
	_lab.walk_vertical = FailingWalk.new()
	_lab.set_walk_vertical_controls_visible(true)
	_lab.set_walk_vertical_preview(true)
	_expect(not _lab.walk_vertical_applied(), "failure restore: failed correction leaves no flag")
	_expect(_global_equal(_global_snapshot(), raw_pose), "failure restore: raw sample is published after failure")
	_lab.walk_vertical = original
	_lab.select_clip(walk)
	_lab.set_walk_vertical_preview(false)


class FailingWalk:
	func calibration_key(_morphs: Dictionary) -> String:
		return "neutral"

	func apply(skeleton: Skeleton3D, _phase: float, _key: String) -> Dictionary:
		var thigh := skeleton.find_bone("thigh_l")
		if thigh >= 0:
			skeleton.set_bone_pose_rotation(thigh, Quaternion(Vector3.RIGHT, 0.2))
			skeleton.force_update_all_bone_transforms()
		return {"ok": false, "reason": "forced failure"}


func _global_snapshot() -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	for bone: int in _skeleton.get_bone_count():
		poses.append(_skeleton.get_bone_global_pose(bone))
	return poses


func _global_equal(first: Array[Transform3D], second: Array[Transform3D]) -> bool:
	if first.size() != second.size():
		return false
	for index: int in first.size():
		if first[index].origin.distance_to(second[index].origin) > 0.00001:
			return false
		if first[index].basis.x.distance_to(second[index].basis.x) > 0.00001:
			return false
		if first[index].basis.y.distance_to(second[index].basis.y) > 0.00001:
			return false
		if first[index].basis.z.distance_to(second[index].basis.z) > 0.00001:
			return false
	return true


func _check_protection(walk: int, idle: int, jog: int) -> void:
	_lab.select_clip(idle)
	_lab.set_idle_grounding(true)
	_expect(_lab.grounding_applied(), "A/B guard: Idle grounding applies")
	_lab.set_walk_vertical_preview(true)
	_expect(not _lab.walk_vertical_applied(), "A/B guard: Walk preview cannot stack on grounding")
	_lab.set_idle_grounding(false)
	_lab.select_clip(walk)
	_lab.set_walk_vertical_preview(true)
	_expect(_lab.walk_vertical_applied(), "blend guard: Walk preview is active")
	_lab.set_blend_preview_controls_visible(true)
	_lab.set_blend_preview_enabled(true)
	_lab.select_clip(jog)
	_expect(not _lab.walk_vertical_applied(), "blend guard: Walk preview is removed")
	_expect(_lab.blend_active(), "blend guard: existing blend path still starts")
	_lab.cancel_blend_preview(true)
	_expect(not _lab.blend_active(), "blend guard: existing blend path still cancels")
	_lab.set_blend_preview_enabled(false)


func _apply_identity(values: Dictionary) -> bool:
	var dna: RefCounted = DNA.new()
	for key: String in values:
		dna.set_morph(key, values[key])
	_lab.identity = dna
	if not _lab.appearance.apply_anatomy(dna):
		return false
	_lab.retarget.resample()
	return true


func _metrics(pre: PackedFloat32Array, post: PackedFloat32Array, corr: PackedFloat32Array) -> Dictionary:
	var post_min := INF
	var active := 0
	var follow_max := 0.0
	var swing_corrected := 0
	var swing_lift := 0.0
	for index: int in pre.size():
		post_min = minf(post_min, post[index])
		if corr[index] > 0.0:
			active += 1
			follow_max = maxf(follow_max, absf((post[index] - pre[index]) - corr[index]))
		if pre[index] > 0.005 and corr[index] > 0.0:
			swing_corrected += 1
			swing_lift = maxf(swing_lift, post[index] - pre[index])
	var last := pre.size() - 1
	return {
		"post_min_m": post_min,
		"active_samples": active,
		"follow_max_m": follow_max,
		"swing_corrected_samples": swing_corrected,
		"swing_lift_m": swing_lift,
		"seam_post_delta_m": absf(post[last] - post[0]),
		"seam_correction_delta_m": absf(corr[last] - corr[0]),
	}


func _build_measurement() -> bool:
	var arrays: Array = _body.mesh.surface_get_arrays(0)
	var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var skin: Skin = _body.skin
	if skin == null or base.is_empty() or bones.size() % base.size() != 0:
		_expect(false, "measurement: skinned body data exists")
		return false
	var stride := bones.size() / base.size()
	var bind_bones := PackedInt32Array()
	bind_bones.resize(skin.get_bind_count())
	for bind: int in skin.get_bind_count():
		var name: StringName = skin.get_bind_name(bind)
		bind_bones[bind] = _skeleton.find_bone(name) if not name.is_empty() else skin.get_bind_bone(bind)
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
		_expect(false, "measurement: helper binds")
		return false
	_rest = _measurement.measure_rest()
	return not _rest.is_empty()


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
	print("Walk vertical lab: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures == 0 else 1)
