extends SceneTree
## Tool-only comparison of the current Walk correction against a smooth gate
## that attenuates upward ankle correction when the measured raw sole is already
## above the floor. No runtime path uses this gate.

const LAB: PackedScene = preload("res://labs/animation_lab/animation_lab.tscn")
const DNA = preload("res://systems/character/human_dna.gd")
const LimbIK = preload("res://systems/character/animation/human_limb_ik.gd")
const SoleMeasurement = preload("res://tools/human/animation/sole_measurement.gd")

const MORPHOLOGIES := [
	{"name": "neutral", "values": {}},
	{"name": "short_feminine", "values": {"gender": -0.55, "height": -0.65, "weight": 0.45}},
	{"name": "tall_muscular", "values": {"height": 0.55, "muscle": 0.7, "shoulders": 0.5}},
	{"name": "tall_extreme", "values": {"height": 1.0}},
]
const SAMPLE_COUNT := 48
const PHASE_STEP := 1.0 / 47.0
const GATE_WIDTH_M := 0.02
const RESIDUAL_TOLERANCE_M := 0.0005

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
	if not _build_measurement():
		_finish()
		return
	for identity: Dictionary in MORPHOLOGIES:
		_expect(_apply_identity(identity["values"]), identity["name"] + ": morphology applies")
		_lab.select_clip(_clip_index("Walk"))
		_lab.scrub(0.0)
		_measurement.refresh_mixed()
		_rest = _measurement.measure_rest()
		if _rest.is_empty():
			_expect(false, identity["name"] + ": sole rest exists")
			continue
		_evaluate_morph(identity["name"])
	_lab.queue_free()
	_finish()


func _evaluate_morph(name: String) -> void:
	var baseline_min := {"left": INF, "right": INF}
	var gated_min := {"left": INF, "right": INF}
	var baseline_commands := {"left": PackedFloat32Array(), "right": PackedFloat32Array()}
	var gated_commands := {"left": PackedFloat32Array(), "right": PackedFloat32Array()}
	var above := {
		"left": {"count": 0, "lift": 0.0, "suppressed": 0.0, "max_lift": 0.0},
		"right": {"count": 0, "lift": 0.0, "suppressed": 0.0, "max_lift": 0.0},
	}
	var duration: float = _lab.retarget.duration_seconds()
	for index: int in SAMPLE_COUNT:
		var phase := float(index) * PHASE_STEP
		_sample_raw(phase * duration)
		var raw_transforms: Array[Transform3D] = _measurement.skinning_transforms()
		var raw := {}
		var baseline := {}
		var gated := {}
		for side: String in ["left", "right"]:
			raw[side] = float(_measurement.measure_side(side, raw_transforms, _rest["sides"][side])["sole_y_m"])
			baseline[side] = float(_lab.walk_vertical.correction_at(phase, side, name))
			gated[side] = float(baseline[side]) * _gate(float(raw[side]))
			baseline_commands[side].append(float(baseline[side]))
			gated_commands[side].append(float(gated[side]))
		_sample_raw(phase * duration)
		_expect(_apply(baseline), name + ": baseline IK applies at " + str(index))
		var baseline_post := _measure_sides()
		_sample_raw(phase * duration)
		_expect(_apply(gated), name + ": gated IK applies at " + str(index))
		var gated_post := _measure_sides()
		for side: String in ["left", "right"]:
			baseline_min[side] = minf(float(baseline_min[side]), float(baseline_post[side]))
			gated_min[side] = minf(float(gated_min[side]), float(gated_post[side]))
			if float(raw[side]) > 0.0:
				var entry: Dictionary = above[side]
				entry["count"] = int(entry["count"]) + 1
				entry["lift"] = float(entry["lift"]) + (float(baseline_post[side]) - float(raw[side]))
				entry["suppressed"] = float(entry["suppressed"]) \
					+ ((float(baseline_post[side]) - float(raw[side])) - (float(gated_post[side]) - float(raw[side])))
				entry["max_lift"] = maxf(float(entry["max_lift"]), float(baseline_post[side]) - float(raw[side]))
	var dt := duration / float(SAMPLE_COUNT - 1)
	for side: String in ["left", "right"]:
		var baseline_slopes := _slope_metrics(baseline_commands[side], dt)
		var gated_slopes := _slope_metrics(gated_commands[side], dt)
		var entry: Dictionary = above[side]
		_expect(float(gated_min[side]) >= float(baseline_min[side]) - RESIDUAL_TOLERANCE_M,
			name + " " + side + ": gate does not worsen minimum residual")
		_expect(is_finite(float(gated_slopes["slope"])), name + " " + side + ": gated slope is finite")
		print("SWING_GATE ", name, " ", side,
			" baseline_post_min_m=", snappedf(float(baseline_min[side]), 0.000001),
			" gated_post_min_m=", snappedf(float(gated_min[side]), 0.000001),
			" residual_delta_m=", snappedf(float(gated_min[side]) - float(baseline_min[side]), 0.000001),
			" above_samples=", entry["count"],
			" above_lift_m=", snappedf(float(entry["lift"]), 0.000001),
			" above_suppressed_m=", snappedf(float(entry["suppressed"]), 0.000001),
			" above_max_lift_m=", snappedf(float(entry["max_lift"]), 0.000001),
			" baseline_slope_max_m_s=", snappedf(float(baseline_slopes["slope"]), 0.00001),
			" gated_slope_max_m_s=", snappedf(float(gated_slopes["slope"]), 0.00001),
			" baseline_seam_mismatch_m_s=", snappedf(float(baseline_slopes["seam"]), 0.00001),
			" gated_seam_mismatch_m_s=", snappedf(float(gated_slopes["seam"]), 0.00001),
			" baseline_key_mismatch_m_s=", snappedf(float(baseline_slopes["key"]), 0.00001),
			" gated_key_mismatch_m_s=", snappedf(float(gated_slopes["key"]), 0.00001))


func _gate(raw_sole: float) -> float:
	if raw_sole <= 0.0:
		return 1.0
	var t := clampf(raw_sole / GATE_WIDTH_M, 0.0, 1.0)
	return 1.0 - (3.0 * t * t - 2.0 * t * t * t)


func _sample_raw(time: float) -> void:
	_lab.retarget.select_clip(StringName("Walk"))
	_lab.retarget.sample(time)


func _apply(corrections: Dictionary) -> bool:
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


func _measure_sides() -> Dictionary:
	var transforms: Array[Transform3D] = _measurement.skinning_transforms()
	var result := {}
	for side: String in ["left", "right"]:
		result[side] = float(_measurement.measure_side(side, transforms, _rest["sides"][side])["sole_y_m"])
	return result


func _slope_metrics(commands: PackedFloat32Array, dt: float) -> Dictionary:
	var slopes := PackedFloat32Array()
	for index: int in SAMPLE_COUNT - 1:
		slopes.append((commands[index + 1] - commands[index]) / dt)
	var maximum := 0.0
	for slope: float in slopes:
		maximum = maxf(maximum, absf(slope))
	var key_mismatch := 0.0
	for key: int in range(1, SAMPLE_COUNT - 1):
		key_mismatch = maxf(key_mismatch, absf(slopes[key] - slopes[key - 1]))
	return {"slope": maximum, "seam": absf(slopes[0] - slopes[SAMPLE_COUNT - 2]), "key": key_mismatch}


func _apply_identity(values: Dictionary) -> bool:
	var dna: RefCounted = DNA.new()
	for key: String in values:
		dna.set_morph(key, values[key])
	_lab.identity = dna
	if not _lab.appearance.apply_anatomy(dna):
		return false
	_lab.retarget.resample()
	return true


func _clip_index(clip_name: String) -> int:
	for index: int in _lab.clip_menu.item_count:
		if _lab.clip_menu.get_item_text(index) == clip_name:
			return index
	return -1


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


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: ", message)


func _finish() -> void:
	print("Walk swing gate: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures == 0 else 1)
