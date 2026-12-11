extends SceneTree
## Standalone deterministic locomotion transition experiment.
##
## Compares three policies for Idle->Walk, Walk->Jog and Walk->Crouch:
##   hard_cut      - one-frame switch from the outgoing pose to the incoming pose
##   unsynced      - local-pose crossfade with the incoming clip starting at phase 0
##   phase_aligned - same crossfade, incoming clip starting on its joint-space stride marker
##
## The pose currency is HumanPoseFrame (body-local snapshots). Two sampled frames are
## converted to skeleton-local poses, blended locally (origin lerp, rotation slerp) and
## applied to the existing Skeleton3D, so bone lengths and rest offsets are preserved.
##
## Metrics are JOINT KINEMATICS ONLY. This tool does not read mesh vertices, does not
## measure a skinned sole, does not classify contact, and makes no world-travel or
## world-slip claim. Foot fields are joint origins, not sole samples.
##
## This is a standalone tool: no runtime, lab, retarget or contact-probe changes and no
## shared file edits. It never writes inside the project; --out may point elsewhere.

const DNA := preload("res://systems/character/human_dna.gd")
const Appearance := preload("res://systems/character/human_appearance.gd")
const Retarget := preload("res://systems/character/animation/human_retarget.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")

const SCHEMA_VERSION := 1
const TOOL_NAME := "check_locomotion_transitions"
const METRIC_SCOPE := "JOINT KINEMATICS ONLY: skeleton bone poses in body space; no skinned sole, no contact, no world slip"
const FPS := 60.0
const MARKER_SAMPLES := 24
const DURATIONS = [0.1, 0.2, 0.3]
const MODES = ["hard_cut", "unsynced", "phase_aligned"]
const TRANSITIONS = [
	{"name": "idle_to_walk", "from": "Idle", "to": "Walk"},
	{"name": "walk_to_jog", "from": "Walk", "to": "Jog_Fwd"},
	{"name": "walk_to_crouch", "from": "Walk", "to": "Crouch_Idle"},
]
const VARIANTS = [
	{"name": "neutral", "values": {}},
	{"name": "short_feminine", "values": {"height": -0.65, "weight": 0.45, "gender": -0.55}},
	{"name": "tall_muscular", "values": {"height": 0.55, "muscle": 0.7, "shoulders": 0.5}},
	{"name": "tall_extreme", "values": {"height": 1.0}},
]
## Clips with a real stride cycle. Idle and Crouch_Idle are static loops, so their
## phase is arbitrary and fixed to 0; their joint-space harmonic amplitude is still
## reported so the "no cycle" observation is evidence, not an assumption.
const CYCLIC_CLIPS = ["Walk", "Jog_Fwd"]
const FOOT_JOINTS = ["foot_l", "foot_r", "ball_l", "ball_r"]
const METRIC_DEFINITIONS := {
	"joint_rotation_step_deg": "Angle between consecutive applied skeleton-local bone rotations. Joint kinematics only.",
	"joint_pelvis_step_mm": "Translation of the pelvis joint between consecutive applied poses. Joint kinematics only.",
	"joint_foot_l_y_m": "foot_l joint origin Y in body space. Joint kinematics only; not a sole height and not a contact test.",
	"joint_foot_r_y_m": "foot_r joint origin Y in body space. Joint kinematics only; not a sole height and not a contact test.",
	"joint_ball_l_y_m": "ball_l joint origin Y in body space. Joint kinematics only; not a sole height and not a contact test.",
	"joint_ball_r_y_m": "ball_r joint origin Y in body space. Joint kinematics only; not a sole height and not a contact test.",
	"phase_marker": "First harmonic phase of the ball_l joint origin Z over one cycle. Joint-space stride marker; not contact and not a travel profile.",
	"phase_drift_end_cycles": "Difference between incoming and outgoing advanced cycles at the end of a blend. Reported, not judged; null when the incoming clip has no cycle or on a hard cut.",
	"joint_endpoint_rotation_delta_deg": "Max rotation difference between the final applied pose and a fresh pure sample of the incoming clip at the same phase. Joint kinematics only.",
	"joint_endpoint_pelvis_delta_mm": "Pelvis translation difference between the final applied pose and a fresh pure sample of the incoming clip at the same phase. Joint kinematics only.",
	"joint_rest_offset_max_error_m": "Max |applied skeleton-local pose position - skeleton rest origin| over non-pelvis bones. Verifies the anatomical offset contract; numerical equality check, not an acceptance threshold.",
}

var _appearance: RefCounted
var _retarget: RefCounted
var _model: Node3D
var _body: MeshInstance3D
var _skeleton: Skeleton3D
var _bone_names: Array[String] = []
var _parent_names: Array[String] = []
var _bone_count: int = 0
var _options: Dictionary = {}
var _error: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_options = _parse_options()
	if _options.is_empty():
		if not _error.is_empty():
			_fail(_error)
		return
	var started := Time.get_ticks_usec()
	if not _bind():
		_fail("cannot bind the canonical human or the retarget donor")
		return
	var selected_variants := _selected_variants()
	if selected_variants.is_empty():
		_fail("no variant selected" if _error.is_empty() else _error)
		return
	var marker_table := {}
	var runs: Array = []
	for variant: Dictionary in selected_variants:
		if not _apply_variant(variant):
			_fail("variant failed: " + String(variant["name"]))
			return
		var markers := _compute_markers()
		if markers.is_empty():
			_fail("phase markers failed for " + String(variant["name"]))
			return
		marker_table[String(variant["name"])] = markers
		for transition: Dictionary in TRANSITIONS:
			for mode: String in MODES:
				for duration: float in DURATIONS:
					var run := _run_transition(variant, transition, mode, duration, markers)
					if run.is_empty():
						_fail("transition failed: %s %s %s %.2f" % [
							String(variant["name"]), String(transition["name"]), mode, duration])
						return
					runs.append(run)
	var report := _build_report(marker_table, runs, started)
	if not _emit(report):
		_cleanup()
		return
	_cleanup()
	quit(0)


func _parse_options() -> Dictionary:
	var options := {
		"out": "",
		"variants": PackedStringArray(),
	}
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			options["out"] = argument.trim_prefix("--out=")
		elif argument.begins_with("--variants="):
			options["variants"] = argument.trim_prefix("--variants=").split(",", false)
		elif argument == "--help":
			print("Usage: godot --headless --path <project> --script res://tools/human/animation/check_locomotion_transitions.gd -- [--out=file] [--variants=neutral,...]")
			print("Transitions: idle_to_walk, walk_to_jog, walk_to_crouch. Modes: hard_cut, unsynced, phase_aligned. Durations: 0.1, 0.2, 0.3 s.")
			print("Metrics are joint kinematics only; no skinned sole, contact or world-slip measurement.")
			quit(0)
			return {}
		else:
			_error = "unknown option: " + argument
			return {}
	return options


func _selected_variants() -> Array:
	var wanted: PackedStringArray = _options["variants"]
	var selected: Array = []
	for variant: Dictionary in VARIANTS:
		if wanted.is_empty() or wanted.has(String(variant["name"])):
			selected.append(variant)
	if not wanted.is_empty() and selected.size() != wanted.size():
		var found: Array[String] = []
		for variant: Dictionary in selected:
			found.append(String(variant["name"]))
		for name: String in wanted:
			if not found.has(name):
				_error = "unknown variant: " + name
		return []
	return selected


func _bind() -> bool:
	_appearance = Appearance.new()
	_retarget = Retarget.new()
	_model = MODEL.instantiate()
	root.add_child(_model)
	if not _appearance.bind_model(_model):
		return false
	_skeleton = _appearance.adaptive_rig.skeleton
	_body = _appearance.body_mesh()
	if _skeleton == null or _body == null:
		return false
	if not _retarget.bind(root, _skeleton):
		return false
	_bone_count = _skeleton.get_bone_count()
	if _bone_count <= 0:
		return false
	_bone_names.clear()
	_parent_names.clear()
	for index: int in _bone_count:
		_bone_names.append(String(_skeleton.get_bone_name(index)))
		var parent: int = _skeleton.get_bone_parent(index)
		_parent_names.append("" if parent < 0 else String(_skeleton.get_bone_name(parent)))
	return true


func _apply_variant(variant: Dictionary) -> bool:
	var dna: RefCounted = DNA.new()
	var values: Dictionary = variant["values"]
	for key: String in values:
		if not dna.set_morph(key, values[key]):
			return false
	return _appearance.apply(dna)


func _compute_markers() -> Dictionary:
	var markers := {}
	for clip: String in ["Idle", "Walk", "Jog_Fwd", "Crouch_Idle"]:
		var marker := _compute_marker(clip)
		if marker.is_empty():
			return {}
		markers[clip] = marker
	return markers


func _compute_marker(clip: String) -> Dictionary:
	if not _retarget.select_clip(StringName(clip)):
		return {}
	var duration: float = _retarget.duration_seconds()
	var values: Array[float] = []
	for index: int in MARKER_SAMPLES:
		var phase := float(index) / float(MARKER_SAMPLES - 1)
		if not _sample(clip, phase):
			return {}
		var frame: RefCounted = _appearance.pose_frame(0.0)
		if frame == null:
			return {}
		values.append(frame.pose[&"ball_l"].origin.z)
	# Drop the duplicated loop endpoint before the first harmonic.
	var count := values.size() - 1
	var cosine := 0.0
	var sine := 0.0
	for index: int in count:
		var theta := TAU * float(index) / float(count)
		cosine += values[index] * cos(theta)
		sine += values[index] * sin(theta)
	cosine = 2.0 * cosine / float(count)
	sine = 2.0 * sine / float(count)
	var cyclic: bool = CYCLIC_CLIPS.has(clip)
	var phi := fposmod(atan2(sine, cosine) / TAU, 1.0)
	return {
		"clip": clip,
		"duration_s": duration,
		"cyclic": cyclic,
		"harmonic_phi": phi,
		"phase_used": phi if cyclic else 0.0,
		"amplitude_m": sqrt(cosine * cosine + sine * sine),
		"definition": "first harmonic of ball_l joint origin Z over one cycle; joint kinematics only",
	}


func _run_transition(variant: Dictionary, transition: Dictionary, mode: String,
		duration: float, markers: Dictionary) -> Dictionary:
	var from_clip: String = transition["from"]
	var to_clip: String = transition["to"]
	var from_marker: Dictionary = markers[from_clip]
	var to_marker: Dictionary = markers[to_clip]
	var from_duration: float = from_marker["duration_s"]
	var to_duration: float = to_marker["duration_s"]
	var from_phase := float(from_marker["phase_used"])
	var to_phase := 0.0
	var phase_policy := "zero_start"
	if mode == "phase_aligned" or mode == "hard_cut":
		to_phase = float(to_marker["phase_used"])
		phase_policy = "joint_marker_aligned" if bool(to_marker["cyclic"]) else "static_target_phase_zero"
	var steps := maxi(1, int(round(duration * FPS)))
	var step_seconds := duration / float(steps)
	var captures := _capture_frames(from_clip, to_clip, mode, from_phase, to_phase,
		from_duration, to_duration, steps, step_seconds)
	if captures.is_empty():
		return {}
	var frames: Array = captures["frames"]
	var final_rotations: Array[Quaternion] = []
	final_rotations.assign(captures["final_rotations"])
	var final_pelvis: Vector3 = captures["final_pelvis"]
	var rest_report := _rest_offset_report()
	var final_frame: RefCounted = _appearance.pose_frame(0.0)
	var final_verified := _verify_frame(final_frame)
	var endpoint := _endpoint_delta(to_clip, fposmod(to_phase + duration / to_duration, 1.0), final_rotations, final_pelvis)
	var drift: Variant = null
	if mode != "hard_cut" and bool(to_marker["cyclic"]):
		drift = absf(duration / to_duration - duration / from_duration)
	return {
		"variant": String(variant["name"]),
		"transition": String(transition["name"]),
		"from_clip": from_clip,
		"to_clip": to_clip,
		"mode": mode,
		"duration_s": duration,
		"fps": FPS,
		"steps": steps,
		"phase_policy": phase_policy,
		"phase_sync_applicable": bool(to_marker["cyclic"]),
		"phase_from_start": from_phase,
		"phase_to_start": to_phase,
		"marker_from_phi": float(from_marker["harmonic_phi"]),
		"marker_to_phi": float(to_marker["harmonic_phi"]),
		"marker_from_amplitude_m": float(from_marker["amplitude_m"]),
		"marker_to_amplitude_m": float(to_marker["amplitude_m"]),
		"phase_drift_end_cycles": drift,
		"joint_rotation_step_max_deg": _max_frame_metric(frames, "joint_rotation_step_max_deg"),
		"joint_rotation_step_mean_deg": _mean_frame_metric(frames, "joint_rotation_step_mean_deg"),
		"joint_pelvis_step_max_mm": _max_frame_metric(frames, "joint_pelvis_step_mm"),
		"joint_foot_l_y_min_m": _min_frame_metric(frames, "joint_foot_l_y_m"),
		"joint_foot_l_y_max_m": _max_frame_metric(frames, "joint_foot_l_y_m"),
		"joint_foot_r_y_min_m": _min_frame_metric(frames, "joint_foot_r_y_m"),
		"joint_foot_r_y_max_m": _max_frame_metric(frames, "joint_foot_r_y_m"),
		"joint_ball_l_y_min_m": _min_frame_metric(frames, "joint_ball_l_y_m"),
		"joint_ball_l_y_max_m": _max_frame_metric(frames, "joint_ball_l_y_m"),
		"joint_ball_r_y_min_m": _min_frame_metric(frames, "joint_ball_r_y_m"),
		"joint_ball_r_y_max_m": _max_frame_metric(frames, "joint_ball_r_y_m"),
		"joint_endpoint_rotation_delta_deg": float(endpoint["rotation_delta_deg"]),
		"joint_endpoint_pelvis_delta_mm": float(endpoint["pelvis_delta_mm"]),
		"joint_rest_offset_max_error_m": float(rest_report["max_error_m"]),
		"joint_rest_offset_bones_checked": int(rest_report["bones_checked"]),
		"final_pose_frame_verified": bool(final_verified["verified"]),
		"final_pose_frame_bones": int(final_verified["bone_count"]),
		"final_pose_frame_finite": bool(final_verified["finite"]),
		"frames": frames,
	}


func _capture_frames(from_clip: String, to_clip: String, mode: String,
		from_phase: float, to_phase: float, from_duration: float, to_duration: float,
		steps: int, step_seconds: float) -> Dictionary:
	var frames: Array = []
	var previous_rotations: Array[Quaternion] = []
	var previous_pelvis := Vector3.ZERO
	var final_rotations: Array[Quaternion] = []
	var final_pelvis := Vector3.ZERO
	for step: int in steps + 1:
		var time := float(step) * step_seconds
		var out_phase := fposmod(from_phase + time / from_duration, 1.0)
		var in_phase := fposmod(to_phase + time / to_duration, 1.0)
		var alpha := float(step) / float(steps)
		var applied_alpha := alpha
		if mode == "hard_cut":
			if step == 0:
				var out_frame: RefCounted = _sample_frame(from_clip, out_phase)
				if out_frame == null:
					return {}
				_apply_frame(out_frame)
				applied_alpha = 0.0
			else:
				var in_frame: RefCounted = _sample_frame(to_clip, in_phase)
				if in_frame == null:
					return {}
				_apply_frame(in_frame)
				applied_alpha = 1.0
		else:
			var out_frame: RefCounted = _sample_frame(from_clip, out_phase)
			var in_frame: RefCounted = _sample_frame(to_clip, in_phase)
			if out_frame == null or in_frame == null:
				return {}
			_apply_blend(out_frame, in_frame, alpha)
		_skeleton.force_update_all_bone_transforms()
		var rotations := _current_rotations()
		var pelvis := _skeleton.get_bone_global_pose(_skeleton.find_bone("pelvis")).origin
		var record := {
			"frame": step,
			"t_s": time,
			"alpha": applied_alpha,
			"phase_from": out_phase,
			"phase_to": in_phase,
			"joint_rotation_step_max_deg": 0.0 if step == 0 else _max_rotation_step(previous_rotations, rotations),
			"joint_rotation_step_mean_deg": 0.0 if step == 0 else _mean_rotation_step(previous_rotations, rotations),
			"joint_pelvis_step_mm": 0.0 if step == 0 else previous_pelvis.distance_to(pelvis) * 1000.0,
			"joint_foot_l_y_m": _joint_y("foot_l"),
			"joint_foot_r_y_m": _joint_y("foot_r"),
			"joint_ball_l_y_m": _joint_y("ball_l"),
			"joint_ball_r_y_m": _joint_y("ball_r"),
		}
		frames.append(record)
		previous_rotations = rotations.duplicate()
		previous_pelvis = pelvis
		final_rotations = rotations.duplicate()
		final_pelvis = pelvis
	return {"frames": frames, "final_rotations": final_rotations, "final_pelvis": final_pelvis}


func _sample(clip: String, phase: float) -> bool:
	if not _retarget.select_clip(StringName(clip)):
		return false
	var duration: float = _retarget.duration_seconds()
	if duration <= 0.0:
		return false
	return _retarget.sample(fposmod(phase, 1.0) * duration)


func _sample_frame(clip: String, phase: float) -> RefCounted:
	if not _sample(clip, phase):
		return null
	return _appearance.pose_frame(0.0)


func _apply_frame(frame: RefCounted) -> void:
	if frame == null:
		return
	var to_skeleton := _skeleton.global_transform.affine_inverse() * _body.global_transform
	for index: int in _bone_count:
		var local := _local_pose(frame, index, to_skeleton)
		_skeleton.set_bone_pose_position(index, local.origin)
		_skeleton.set_bone_pose_rotation(index, local.basis.get_rotation_quaternion())
		_skeleton.set_bone_pose_scale(index, Vector3.ONE)
	_skeleton.force_update_all_bone_transforms()


func _apply_blend(frame_a: RefCounted, frame_b: RefCounted, weight: float) -> void:
	if frame_a == null or frame_b == null:
		return
	var to_skeleton := _skeleton.global_transform.affine_inverse() * _body.global_transform
	for index: int in _bone_count:
		var local_a := _local_pose(frame_a, index, to_skeleton)
		var local_b := _local_pose(frame_b, index, to_skeleton)
		var local := local_a.interpolate_with(local_b, clampf(weight, 0.0, 1.0))
		_skeleton.set_bone_pose_position(index, local.origin)
		_skeleton.set_bone_pose_rotation(index, local.basis.get_rotation_quaternion())
		_skeleton.set_bone_pose_scale(index, Vector3.ONE)
	_skeleton.force_update_all_bone_transforms()


func _local_pose(frame: RefCounted, index: int, to_skeleton: Transform3D) -> Transform3D:
	var name := StringName(_bone_names[index])
	var pose: Transform3D = frame.pose[name]
	var global: Transform3D = to_skeleton * pose
	var parent_name := _parent_names[index]
	if parent_name.is_empty():
		return global
	var parent_pose: Transform3D = frame.pose[StringName(parent_name)]
	var parent_global: Transform3D = to_skeleton * parent_pose
	return parent_global.affine_inverse() * global


func _current_rotations() -> Array[Quaternion]:
	var rotations: Array[Quaternion] = []
	for index: int in _bone_count:
		rotations.append(_skeleton.get_bone_pose_rotation(index))
	return rotations


func _max_rotation_step(previous: Array[Quaternion], current: Array[Quaternion]) -> float:
	var maximum := 0.0
	for index: int in mini(previous.size(), current.size()):
		maximum = maxf(maximum, _rotation_angle_deg(previous[index], current[index]))
	return maximum


func _mean_rotation_step(previous: Array[Quaternion], current: Array[Quaternion]) -> float:
	var count := mini(previous.size(), current.size())
	if count == 0:
		return 0.0
	var total := 0.0
	for index: int in count:
		total += _rotation_angle_deg(previous[index], current[index])
	return total / float(count)


func _rotation_angle_deg(a: Quaternion, b: Quaternion) -> float:
	var dot := clampf(absf(a.dot(b)), 0.0, 1.0)
	return rad_to_deg(2.0 * acos(dot))


func _joint_y(bone: String) -> float:
	var index := _skeleton.find_bone(bone)
	if index < 0:
		return 0.0
	return _skeleton.get_bone_global_pose(index).origin.y


func _rest_offset_report() -> Dictionary:
	var maximum := 0.0
	var checked := 0
	var pelvis := _skeleton.find_bone("pelvis")
	for index: int in _bone_count:
		if index == pelvis:
			continue
		checked += 1
		var error := _skeleton.get_bone_pose_position(index).distance_to(_skeleton.get_bone_rest(index).origin)
		maximum = maxf(maximum, error)
	return {"max_error_m": maximum, "bones_checked": checked}


func _verify_frame(frame: RefCounted) -> Dictionary:
	if frame == null:
		return {"verified": false, "bone_count": 0, "finite": false}
	var finite := true
	var pose_count: int = frame.pose.size()
	var rest_count: int = frame.rest.size()
	for name: StringName in frame.pose:
		finite = finite and _transform_finite(frame.pose[name])
	for name: StringName in frame.rest:
		finite = finite and _transform_finite(frame.rest[name])
	var skin: Transform3D = frame.skin_transform(&"head")
	finite = finite and _transform_finite(skin)
	var rest_report := _rest_offset_report()
	var verified: bool = finite and pose_count == _bone_count and rest_count == _bone_count \
		and float(rest_report["max_error_m"]) <= 0.00001
	return {
		"verified": verified,
		"bone_count": mini(pose_count, rest_count),
		"finite": finite,
		"rest_offset_max_error_m": float(rest_report["max_error_m"]),
	}


func _transform_finite(value: Transform3D) -> bool:
	return value.origin.is_finite() and value.basis.x.is_finite() \
		and value.basis.y.is_finite() and value.basis.z.is_finite()


func _endpoint_delta(clip: String, phase: float,
		final_rotations: Array[Quaternion], final_pelvis: Vector3) -> Dictionary:
	var frame: RefCounted = _sample_frame(clip, phase)
	if frame == null:
		return {"rotation_delta_deg": 0.0, "pelvis_delta_mm": 0.0}
	_apply_frame(frame)
	_skeleton.force_update_all_bone_transforms()
	var pure_rotations := _current_rotations()
	var pure_pelvis := _skeleton.get_bone_global_pose(_skeleton.find_bone("pelvis")).origin
	return {
		"rotation_delta_deg": _max_rotation_step(final_rotations, pure_rotations),
		"pelvis_delta_mm": final_pelvis.distance_to(pure_pelvis) * 1000.0,
	}


func _max_frame_metric(frames: Array, key: String) -> float:
	var maximum := 0.0
	for frame: Dictionary in frames:
		maximum = maxf(maximum, float(frame[key]))
	return maximum


func _min_frame_metric(frames: Array, key: String) -> float:
	var minimum := INF
	for frame: Dictionary in frames:
		minimum = minf(minimum, float(frame[key]))
	return 0.0 if minimum == INF else minimum


func _mean_frame_metric(frames: Array, key: String) -> float:
	if frames.is_empty():
		return 0.0
	var total := 0.0
	for frame: Dictionary in frames:
		total += float(frame[key])
	return total / float(frames.size())


func _build_report(marker_table: Dictionary, runs: Array, started: int) -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"tool": TOOL_NAME,
		"metric_scope": METRIC_SCOPE,
		"metric_definitions": METRIC_DEFINITIONS,
		"parameters": {
			"fps": FPS,
			"durations_s": DURATIONS,
			"modes": MODES,
			"transitions": TRANSITIONS,
			"marker_samples": MARKER_SAMPLES,
			"variant_filter": Array(_options["variants"]),
			"blend_alpha": "linear",
			"phase_advance": "each clip advances at its own duration; no time warping",
			"pose_space": "HumanPoseFrame body-local snapshots converted to skeleton-local poses for blending",
			"final_frame_verification_tolerance_m": 0.00001,
			"final_frame_verification_note": "numerical equality check for final HumanPoseFrame size/finiteness and rest offsets; not an acceptance threshold",
			"contact_measured": false,
			"sole_measured": false,
			"world_slip_measured": false,
		},
		"phase_markers": marker_table,
		"runs": runs,
		"evidence_sha256": _sha256({"phase_markers": marker_table, "runs": runs}),
		"elapsed_ms": (Time.get_ticks_usec() - started) / 1000,
	}


func _emit(report: Dictionary) -> bool:
	var text := JSON.stringify(report, "\t")
	var out_path: String = _options["out"]
	if out_path.is_empty():
		print("TRANSITIONS_JSON_BEGIN")
		print(text)
		print("TRANSITIONS_JSON_END")
	else:
		var directory := out_path.get_base_dir()
		if not directory.is_empty():
			DirAccess.make_dir_recursive_absolute(directory)
		var file := FileAccess.open(out_path, FileAccess.WRITE)
		if file == null:
			_fail("cannot write output: " + out_path)
			return false
		file.store_string(text)
		file.close()
	print("TRANSITIONS_OK variants=%d runs=%d hash=%s" % [
		report["phase_markers"].size(), report["runs"].size(), report["evidence_sha256"]])
	return true


func _sha256(value: Variant) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(JSON.stringify(value).to_utf8_buffer())
	return context.finish().hex_encode()


func _fail(message: String) -> void:
	printerr("TRANSITIONS ERROR: " + message)
	quit(1)


func _cleanup() -> void:
	if _retarget != null:
		var donor: Node = _retarget.get("_donor")
		if is_instance_valid(donor):
			donor.queue_free()
	if is_instance_valid(_model):
		_model.queue_free()
