extends SceneTree
## Baseline probe for raw retargeted foot contacts on the canonical human.
## It reads the imported foundation GLB, samples every mannequin clip at fixed
## phases for a few morphologies, and emits deterministic JSON metrics.
## This is a tool: it never writes runtime data and never mutates the project.

const DNA := preload("res://systems/character/human_dna.gd")
const Appearance := preload("res://systems/character/human_appearance.gd")
const Retarget := preload("res://systems/character/animation/human_retarget.gd")
const LimbIK := preload("res://systems/character/animation/human_limb_ik.gd")
const WalkWindowMetrics := preload("res://tools/human/animation/walk_window_metrics.gd")
const SoleMeasurement := preload("res://tools/human/animation/sole_measurement.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")

const SCHEMA_VERSION := 1
const DEFAULT_SAMPLE_COUNT := 24
const MIN_SAMPLE_COUNT := 8
const MAX_SAMPLE_COUNT := 48
const CONTACT_EPSILON_M := 0.005
const SOLE_REGION_M := 0.015
const WALK_CLIP := "Walk"
const FOOT_SIDES: Array[String] = ["left", "right"]
const SIDE_BONES := {
	"left": ["foot_l", "ball_l"],
	"right": ["foot_r", "ball_r"],
}
const MORPH_VARIANTS := [
	{"name": "neutral", "values": {}},
	{"name": "short_feminine", "values": {"height": -0.65, "weight": 0.45, "gender": -0.55}},
	{"name": "tall_muscular", "values": {"height": 0.55, "muscle": 0.7, "shoulders": 0.5}},
	{"name": "tall_extreme", "values": {"height": 1.0}},
]
const WORLD_SLIP_REASON := "not computed: no travel profile supplied (in-place clips); contact_drift_xz_m is measured foot movement, not world slip"

var _appearance: RefCounted
var _retarget: RefCounted
var _model: Node3D
var _body: MeshInstance3D
var _skeleton: Skeleton3D
var _skin: Skin
var _to_body := Transform3D.IDENTITY
var _vertex_count: int = 0
var _vertex_binds: Array[PackedInt32Array] = []
var _vertex_weights: Array[PackedFloat32Array] = []
var _bind_bones := PackedInt32Array()
var _sole_indices := {}
var _measurement: RefCounted
var _options := {}
var _error := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_options = _parse_options()
	if _options.is_empty():
		if not _error.is_empty():
			_fail(_error)
		return
	var started := Time.get_ticks_usec()
	if not _bind_scene():
		_fail("cannot bind the canonical human or the retarget donor")
		return
	if not _prepare_mesh_data():
		_fail("cannot read HumanBody skin data")
		return
	var clip_names := _selected_clips()
	if clip_names.is_empty():
		_fail("no animation clips selected" if _error.is_empty() else _error)
		return
	var variants := _selected_variants()
	if variants.is_empty():
		_fail("no morphology variants selected" if _error.is_empty() else _error)
		return
	var morphologies: Array = []
	for variant: Dictionary in variants:
		var entry := _probe_variant(variant, clip_names)
		if entry.is_empty():
			_fail("morphology failed: " + String(variant["name"]))
			return
		morphologies.append(entry)
	var report := _build_report(morphologies, clip_names, started)
	if _options["walk_vertical_ik"]:
		var walk := {
			"clip": WALK_CLIP,
			"sample_count": int(_options["samples"]),
			"ramp_samples": maxi(1, int(round(float(_options["samples"]) / 24.0))),
			"windows": WalkWindowMetrics.windows("narrow"),
			"window_basis": "intersection of raw 5 mm Walk stance cores across the four morphologies minus one sample margin",
			"variants": [],
		}
		var entries: Array = walk["variants"]
		for variant: Dictionary in variants:
			var entry := _probe_walk_variant(variant)
			if entry.is_empty():
				_fail("Walk vertical IK experiment failed")
				_cleanup()
				return
			entries.append(entry)
		report["walk_vertical_ik"] = walk
	if _options["walk_wide_windows"]:
		var wide := {
			"clip": WALK_CLIP,
			"mode": "wide",
			"sample_count": int(_options["samples"]),
			"ramp_samples": WalkWindowMetrics.ramp_samples(int(_options["samples"])),
			"windows": WalkWindowMetrics.windows("wide"),
			"variants": [],
		}
		var wide_entries: Array = wide["variants"]
		var wide_schedule: Dictionary = WalkWindowMetrics.weights("wide", int(_options["samples"]))
		for variant: Dictionary in variants:
			var entry := _probe_walk_variant(variant, wide_schedule, true)
			if entry.is_empty():
				_fail("Walk wide-window experiment failed")
				_cleanup()
				return
			wide_entries.append(entry)
		report["walk_wide_windows"] = wide
	if _options["walk_three_tap"]:
		var three := {
			"clip": WALK_CLIP,
			"mode": "three_tap",
			"sample_count": int(_options["samples"]),
			"kernel": "uniform 3-tap cyclic over count-1 unique samples",
			"endpoint_handling": "duplicate last sample reuses the first correction; seam correction delta is exactly zero",
			"resampling": "raw sole prepass, IK correction, then actual skinned sole resampled after IK",
			"variants": [],
		}
		var three_entries: Array = three["variants"]
		for variant: Dictionary in variants:
			var entry := _probe_three_tap_variant(variant)
			if entry.is_empty():
				_fail("Walk three-tap experiment failed")
				_cleanup()
				return
			three_entries.append(entry)
		report["walk_three_tap"] = three
	if not _emit(report):
		_cleanup()
		return
	_cleanup()
	quit(0)


func _parse_options() -> Dictionary:
	var options := {
		"out": "",
		"samples": DEFAULT_SAMPLE_COUNT,
		"clips": PackedStringArray(),
		"variants": PackedStringArray(),
		"walk_vertical_ik": false,
		"walk_wide_windows": false,
		"walk_three_tap": false,
	}
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			options["out"] = argument.trim_prefix("--out=")
		elif argument.begins_with("--samples="):
			var parsed := argument.trim_prefix("--samples=").to_int()
			options["samples"] = clampi(parsed, MIN_SAMPLE_COUNT, MAX_SAMPLE_COUNT)
		elif argument.begins_with("--clips="):
			options["clips"] = argument.trim_prefix("--clips=").split(",", false)
		elif argument.begins_with("--variants="):
			options["variants"] = argument.trim_prefix("--variants=").split(",", false)
		elif argument == "--walk-vertical-ik":
			options["walk_vertical_ik"] = true
		elif argument == "--walk-wide-windows":
			options["walk_wide_windows"] = true
		elif argument == "--walk-three-tap":
			options["walk_three_tap"] = true
		elif argument == "--help":
			print("Usage: godot --headless --path <project> --script res://tools/human/animation/probe_animation_contacts.gd -- [--out=file] [--samples=24] [--clips=a,b] [--variants=neutral,...]")
			quit(0)
			return {}
		else:
			_error = "unknown option: " + argument
			return {}
	return options


func _bind_scene() -> bool:
	_appearance = Appearance.new()
	_retarget = Retarget.new()
	_model = MODEL.instantiate()
	root.add_child(_model)
	if not _appearance.bind_model(_model):
		return false
	_skeleton = _appearance.adaptive_rig.skeleton
	_body = _appearance.body_mesh()
	if not _retarget.bind(root, _skeleton):
		return false
	_to_body = _body.global_transform.affine_inverse() * _skeleton.global_transform
	return true


func _prepare_mesh_data() -> bool:
	if _body.mesh == null or _body.mesh.get_surface_count() != 1 or _body.skin == null:
		return false
	var arrays: Array = _body.mesh.surface_get_arrays(0)
	var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	_vertex_count = base.size()
	if _vertex_count <= 0 or bones.size() % _vertex_count != 0:
		return false
	var stride := bones.size() / _vertex_count
	if stride != 4 and stride != 8:
		return false
	_skin = _body.skin
	_bind_bones.resize(_skin.get_bind_count())
	for bind: int in _skin.get_bind_count():
		var bind_name: StringName = _skin.get_bind_name(bind)
		_bind_bones[bind] = _skeleton.find_bone(bind_name) if not bind_name.is_empty() else _skin.get_bind_bone(bind)
		if _bind_bones[bind] < 0:
			return false
	_vertex_binds.resize(_vertex_count)
	_vertex_weights.resize(_vertex_count)
	for side: String in FOOT_SIDES:
		_sole_indices[side] = PackedInt32Array()
	for vertex: int in _vertex_count:
		var influence_binds := PackedInt32Array()
		var influence_weights := PackedFloat32Array()
		var dominant_bind := -1
		var dominant_weight := 0.0
		for slot: int in stride:
			var weight: float = weights[vertex * stride + slot]
			if weight <= 0.0:
				continue
			var bind: int = bones[vertex * stride + slot]
			influence_binds.append(bind)
			influence_weights.append(weight)
			if weight > dominant_weight:
				dominant_weight = weight
				dominant_bind = bind
		_vertex_binds[vertex] = influence_binds
		_vertex_weights[vertex] = influence_weights
		if dominant_bind < 0:
			continue
		var bone_name: String = String(_skeleton.get_bone_name(_bind_bones[dominant_bind]))
		for side: String in FOOT_SIDES:
			if not SIDE_BONES[side].has(bone_name):
				continue
			var side_indices: PackedInt32Array = _sole_indices[side]
			side_indices.append(vertex)
			_sole_indices[side] = side_indices
	_measurement = SoleMeasurement.new()
	if not _measurement.bind(_skeleton, _body, _skin, _to_body, _bind_bones, _vertex_binds, _vertex_weights, _sole_indices):
		return false
	return not (_sole_indices["left"] as PackedInt32Array).is_empty() \
		and not (_sole_indices["right"] as PackedInt32Array).is_empty()


func _selected_clips() -> Array[String]:
	var names: Array[String] = []
	var wanted: PackedStringArray = _options["clips"]
	for clip: String in _retarget.clips():
		var clip_name := clip
		if not wanted.is_empty() and not wanted.has(clip_name):
			continue
		names.append(clip_name)
	names.sort()
	if not wanted.is_empty() and names.size() != wanted.size():
		for clip_name: String in wanted:
			if not names.has(clip_name):
				_error = "unknown clip: %s (available: %s)" % [clip_name, ", ".join(_retarget.clips())]
		var empty: Array[String] = []
		return empty
	return names


func _selected_variants() -> Array:
	var wanted: PackedStringArray = _options["variants"]
	if wanted.is_empty():
		return MORPH_VARIANTS.duplicate()
	var selected: Array = []
	for variant: Dictionary in MORPH_VARIANTS:
		if wanted.has(String(variant["name"])):
			selected.append(variant)
	if selected.size() != wanted.size():
		var found: Array[String] = []
		for variant: Dictionary in selected:
			found.append(String(variant["name"]))
		for name: String in wanted:
			if not found.has(name):
				_error = "unknown variant: " + name
		return []
	return selected


func _probe_variant(variant: Dictionary, clip_names: Array[String]) -> Dictionary:
	var dna: RefCounted = DNA.new()
	var values: Dictionary = variant["values"]
	for key: String in values:
		dna.set_morph(key, values[key])
	if not _appearance.apply(dna):
		return {}
	_retarget.rest()
	_measurement.refresh_mixed()
	var rest: Dictionary = _measurement.measure_rest()
	if rest.is_empty():
		return {}
	print("PROBE variant=%s clips=%d ground_offset=%.4f" % [variant["name"], clip_names.size(), _appearance.adaptive_rig.ground_offset])
	var clips: Array = []
	for index: int in clip_names.size():
		var clip_entry := _probe_clip(clip_names[index], rest)
		if clip_entry.is_empty():
			return {}
		clips.append(clip_entry)
		if index % 10 == 0:
			print("PROBE variant=%s clip=%d/%d %s" % [variant["name"], index + 1, clip_names.size(), clip_names[index]])
	return {
		"name": variant["name"],
		"values": values,
		"ground_offset_m": _appearance.adaptive_rig.ground_offset,
		"rest": rest,
		"aggregate": _aggregate(clips),
		"clips": clips,
	}


func _probe_clip(clip_name: String, rest: Dictionary) -> Dictionary:
	if not _retarget.select_clip(StringName(clip_name)):
		return {}
	var duration: float = _retarget.duration_seconds()
	var sample_count: int = int(_options["samples"])
	var samples: Array = []
	var pelvis_points: Array[Vector3] = []
	for index: int in sample_count:
		var phase := float(index) / float(sample_count - 1)
		if not _retarget.sample(phase * duration):
			return {}
		var transforms: Array[Transform3D] = _measurement.skinning_transforms()
		var sample_sides := {}
		for side: String in FOOT_SIDES:
			sample_sides[side] = _measurement.measure_side(side, transforms, rest["sides"][side])
		var sample := {"phase": phase, "time_s": phase * duration, "sides": sample_sides}
		var pelvis: Vector3 = _measurement.joint_world("pelvis")
		sample["pelvis_world_y_m"] = pelvis.y
		pelvis_points.append(pelvis)
		samples.append(sample)
	var looping := _is_looping(clip_name)
	return {
		"name": clip_name,
		"duration_s": duration,
		"looping": looping,
		"sample_count": sample_count,
		"samples": samples,
		"summary": _summarize(samples, looping, pelvis_points),
	}


func _is_looping(clip_name: String) -> bool:
	var player: AnimationPlayer = _retarget.get("_player")
	if player != null and player.has_animation(clip_name):
		return player.get_animation(clip_name).loop_mode != Animation.LOOP_NONE
	return clip_name.to_lower().ends_with("_loop")


func _summarize(samples: Array, looping: bool, pelvis_points: Array[Vector3]) -> Dictionary:
	var sides := {}
	for side: String in FOOT_SIDES:
		sides[side] = _summarize_side(samples, side, looping)
	var pelvis_min := INF
	var pelvis_max := -INF
	for point: Vector3 in pelvis_points:
		pelvis_min = minf(pelvis_min, point.y)
		pelvis_max = maxf(pelvis_max, point.y)
	return {
		"sides": sides,
		"pelvis_world_travel_xz_m": _travel_xz(pelvis_points),
		"pelvis_world_y_m": {"min": pelvis_min, "max": pelvis_max},
		"clip_context": "raw in-place bone retarget; no travel, root or environment profile",
		"world_slip_available": false,
		"world_slip_m": null,
		"world_slip_reason": WORLD_SLIP_REASON,
	}


func _summarize_side(samples: Array, side: String, looping: bool) -> Dictionary:
	var contact_count := 0
	var proxy_count := 0
	var false_negative := 0
	var false_positive := 0
	var contact_runs := 0
	var previous_contact := false
	var previous_xz := Vector2.ZERO
	var first_phase: Variant = null
	var last_phase: Variant = null
	var min_y := INF
	var max_y := -INF
	var penetration := 0.0
	var ankle_min := INF
	var ankle_max := -INF
	var ball_min := INF
	var ball_max := -INF
	var proxy_error_sum := 0.0
	var proxy_error_max_abs := 0.0
	var proxy_error_min := INF
	var proxy_error_max := -INF
	var proxy_min := INF
	var drift := 0.0
	for sample: Dictionary in samples:
		var data: Dictionary = sample["sides"][side]
		var sole_y: float = data["sole_y_m"]
		var proxy_y: float = data["joint_proxy_y_m"]
		var error: float = data["sole_minus_joint_proxy_m"]
		proxy_min = minf(proxy_min, proxy_y)
		min_y = minf(min_y, sole_y)
		max_y = maxf(max_y, sole_y)
		penetration = maxf(penetration, -sole_y)
		ankle_min = minf(ankle_min, data["ankle_y_m"])
		ankle_max = maxf(ankle_max, data["ankle_y_m"])
		ball_min = minf(ball_min, data["ball_y_m"])
		ball_max = maxf(ball_max, data["ball_y_m"])
		proxy_error_sum += error
		proxy_error_max_abs = maxf(proxy_error_max_abs, absf(error))
		proxy_error_min = minf(proxy_error_min, error)
		proxy_error_max = maxf(proxy_error_max, error)
		var contact: bool = data["sole_contact"]
		var proxy_contact: bool = data["joint_proxy_contact"]
		if contact:
			contact_count += 1
			if first_phase == null:
				first_phase = sample["phase"]
			last_phase = sample["phase"]
			if not previous_contact:
				contact_runs += 1
			var centroid_data: Array = data["sole_contact_centroid_xz"]
			var centroid := Vector2(centroid_data[0], centroid_data[1])
			if previous_contact:
				drift += previous_xz.distance_to(centroid)
			previous_xz = centroid
		if proxy_contact:
			proxy_count += 1
		if contact and not proxy_contact:
			false_negative += 1
		elif proxy_contact and not contact:
			false_positive += 1
		previous_contact = contact
	if looping and contact_count > 0 and bool(samples[0]["sides"][side]["sole_contact"]) and bool(samples[-1]["sides"][side]["sole_contact"]):
		contact_runs = maxi(1, contact_runs - 1)
	var side_summary := {
		"sole": {
			"min_y_m": min_y,
			"max_y_m": max_y,
			"penetration_max_m": penetration,
			"contact_samples": contact_count,
			"contact_ratio": float(contact_count) / float(samples.size()),
			"contact_runs": contact_runs,
			"first_contact_phase": first_phase,
			"last_contact_phase": last_phase,
			"contact_drift_xz_m": drift,
			"contact_drift_is_world_slip": false,
		},
		"joint_proxy": {
			"min_y_m": proxy_min,
			"contact_samples": proxy_count,
			"contact_ratio": float(proxy_count) / float(samples.size()),
			"definition": "ankle joint Y + per-morph rest ankle-to-lowest-sole offset (no foot rotation)",
		},
		"comparison": {
			"mismatch_samples": false_negative + false_positive,
			"false_negative_samples": false_negative,
			"false_positive_samples": false_positive,
			"sole_minus_joint_proxy_mean_m": proxy_error_sum / float(samples.size()),
			"sole_minus_joint_proxy_min_m": proxy_error_min,
			"sole_minus_joint_proxy_max_m": proxy_error_max,
			"sole_minus_joint_proxy_max_abs_m": proxy_error_max_abs,
		},
		"ankle_joint_y_m": {"min": ankle_min, "max": ankle_max},
		"ball_joint_y_m": {"min": ball_min, "max": ball_max},
	}
	if looping and samples.size() > 1:
		side_summary["loop_closure"] = _loop_closure(samples, side)
	return side_summary


func _loop_closure(samples: Array, side: String) -> Dictionary:
	var first: Dictionary = samples[0]["sides"][side]
	var last: Dictionary = samples[-1]["sides"][side]
	var first_xz: Array = first["sole_contact_centroid_xz"]
	var last_xz: Array = last["sole_contact_centroid_xz"]
	return {
		"sole_y_delta_m": absf(float(last["sole_y_m"]) - float(first["sole_y_m"])),
		"centroid_xz_delta_m": Vector2(first_xz[0], first_xz[1]).distance_to(Vector2(last_xz[0], last_xz[1])),
	}


func _travel_xz(points: Array[Vector3]) -> float:
	if points.is_empty():
		return 0.0
	var travel := 0.0
	for point: Vector3 in points:
		travel = maxf(travel, Vector2(points[0].x, points[0].z).distance_to(Vector2(point.x, point.z)))
	return travel


func _probe_walk_variant(variant: Dictionary, schedule: Dictionary = {}, wide: bool = false) -> Dictionary:
	var dna: RefCounted = DNA.new()
	for key: String in variant["values"]: dna.set_morph(key, variant["values"][key])
	if not _appearance.apply(dna): return {}
	_retarget.rest(); _measurement.refresh_mixed()
	var rest: Dictionary = _measurement.measure_rest()
	if rest.is_empty() or not _retarget.select_clip(StringName(WALK_CLIP)): return {}
	var count: int = int(_options["samples"])
	var ramp := WalkWindowMetrics.ramp_samples(count)
	var active_schedule: Dictionary = schedule if not schedule.is_empty() else WalkWindowMetrics.weights("narrow", count)
	var iks := {"left": LimbIK.new(), "right": LimbIK.new()}
	for side: String in FOOT_SIDES:
		var suffix := "_l" if side == "left" else "_r"
		if not iks[side].bind(_skeleton, StringName("thigh" + suffix), StringName("calf" + suffix), StringName("foot" + suffix)): return {}
	var pre := {"left": PackedFloat32Array(), "right": PackedFloat32Array()}
	var post := {"left": PackedFloat32Array(), "right": PackedFloat32Array()}
	var weight_log := {"left": PackedFloat32Array(), "right": PackedFloat32Array()}
	var clamped := {"left": 0, "right": 0}; var failed := {"left": 0, "right": 0}
	var phase_step := 1.0 / float(count - 1)
	var duration: float = _retarget.duration_seconds()
	for index: int in count:
		var phase := float(index) * phase_step
		if not _retarget.sample(phase * duration): return {}
		var before := {}
		for side: String in FOOT_SIDES: before[side] = _measurement.measure_side(side, _measurement.skinning_transforms(), rest["sides"][side])
		for side: String in FOOT_SIDES:
			var weight: float = active_schedule[side][index]
			var sole := float(before[side]["sole_y_m"])
			var pre_row: PackedFloat32Array = pre[side]; pre_row.append(sole); pre[side] = pre_row
			var weight_row: PackedFloat32Array = weight_log[side]; weight_row.append(weight); weight_log[side] = weight_row
			if weight <= 0.0: continue
			var shift := -sole * weight
			var suffix := "_l" if side == "left" else "_r"
			var ankle := _skeleton.get_bone_global_pose(_skeleton.find_bone("foot" + suffix)).origin
			var knee := _skeleton.get_bone_global_pose(_skeleton.find_bone("calf" + suffix)).origin
			var hip := _skeleton.get_bone_global_pose(_skeleton.find_bone("thigh" + suffix)).origin
			if iks[side].solve(ankle + Vector3.UP * shift, knee - hip):
				if iks[side].last_clamped: clamped[side] += 1
			else: failed[side] += 1
		for side: String in FOOT_SIDES:
			var post_row: PackedFloat32Array = post[side]; post_row.append(float(_measurement.measure_side(side, _measurement.skinning_transforms(), rest["sides"][side])["sole_y_m"])); post[side] = post_row
	var sides := {}
	for side: String in FOOT_SIDES:
		if wide:
			sides[side] = WalkWindowMetrics.summarize_wide(pre[side], post[side], weight_log[side], int(clamped[side]), int(failed[side]), phase_step, duration)
		else:
			sides[side] = WalkWindowMetrics.summarize_narrow(pre[side], post[side], weight_log[side], int(clamped[side]), int(failed[side]))
	return {"name": variant["name"], "samples": count, "ramp_samples": ramp, "sides": sides}


func _probe_three_tap_variant(variant: Dictionary) -> Dictionary:
	var dna: RefCounted = DNA.new()
	for key: String in variant["values"]: dna.set_morph(key, variant["values"][key])
	if not _appearance.apply(dna): return {}
	_retarget.rest(); _measurement.refresh_mixed()
	var rest: Dictionary = _measurement.measure_rest()
	if rest.is_empty() or not _retarget.select_clip(StringName(WALK_CLIP)): return {}
	var count: int = int(_options["samples"])
	var iks := {"left": LimbIK.new(), "right": LimbIK.new()}
	for side: String in FOOT_SIDES:
		var suffix := "_l" if side == "left" else "_r"
		if not iks[side].bind(_skeleton, StringName("thigh" + suffix), StringName("calf" + suffix), StringName("foot" + suffix)): return {}
	var pre := {"left": PackedFloat32Array(), "right": PackedFloat32Array()}
	var phase_step := 1.0 / float(count - 1)
	var duration: float = _retarget.duration_seconds()
	for index: int in count:
		var phase := float(index) * phase_step
		if not _retarget.sample(phase * duration): return {}
		for side: String in FOOT_SIDES:
			var pre_row: PackedFloat32Array = pre[side]
			pre_row.append(float(_measurement.measure_side(side, _measurement.skinning_transforms(), rest["sides"][side])["sole_y_m"]))
			pre[side] = pre_row
	var corrections := WalkWindowMetrics.three_tap_corrections(pre, count)
	var post := {"left": PackedFloat32Array(), "right": PackedFloat32Array()}
	var clamped := {"left": 0, "right": 0}; var failed := {"left": 0, "right": 0}
	for index: int in count:
		var phase := float(index) * phase_step
		if not _retarget.sample(phase * duration): return {}
		for side: String in FOOT_SIDES:
			var shift: float = corrections[side][index]
			if shift <= 0.0: continue
			var suffix := "_l" if side == "left" else "_r"
			var ankle := _skeleton.get_bone_global_pose(_skeleton.find_bone("foot" + suffix)).origin
			var knee := _skeleton.get_bone_global_pose(_skeleton.find_bone("calf" + suffix)).origin
			var hip := _skeleton.get_bone_global_pose(_skeleton.find_bone("thigh" + suffix)).origin
			if iks[side].solve(ankle + Vector3.UP * shift, knee - hip):
				if iks[side].last_clamped: clamped[side] += 1
			else: failed[side] += 1
		for side: String in FOOT_SIDES:
			var post_row: PackedFloat32Array = post[side]
			post_row.append(float(_measurement.measure_side(side, _measurement.skinning_transforms(), rest["sides"][side])["sole_y_m"]))
			post[side] = post_row
	var sides := {}
	for side: String in FOOT_SIDES:
		sides[side] = WalkWindowMetrics.summarize_three_tap(pre[side], post[side], corrections[side], int(clamped[side]), int(failed[side]), phase_step, duration)
	return {"name": variant["name"], "samples": count, "prepass_samples": count, "measurement_samples": count, "sides": sides}


func _aggregate(clips: Array) -> Dictionary:
	var total_samples := 0
	var sole_contacts := 0
	var proxy_contacts := 0
	var mismatch_samples := 0
	var clips_with_mismatch := 0
	var worst_abs := -1.0
	var worst := {}
	var penetration := 0.0
	var penetration_clip := ""
	for clip: Dictionary in clips:
		var clip_mismatch := 0
		total_samples += int(clip["sample_count"])
		for side: String in FOOT_SIDES:
			var summary: Dictionary = clip["summary"]["sides"][side]
			var comparison: Dictionary = summary["comparison"]
			clip_mismatch += int(comparison["mismatch_samples"])
			sole_contacts += int(summary["sole"]["contact_samples"])
			proxy_contacts += int(summary["joint_proxy"]["contact_samples"])
			var error: float = comparison["sole_minus_joint_proxy_max_abs_m"]
			if error > worst_abs:
				worst_abs = error
				worst = {"clip": clip["name"], "side": side, "max_abs_m": error}
			var clip_penetration: float = summary["sole"]["penetration_max_m"]
			if clip_penetration > penetration:
				penetration = clip_penetration
				penetration_clip = String(clip["name"])
		mismatch_samples += clip_mismatch
		if clip_mismatch > 0:
			clips_with_mismatch += 1
	return {
		"clips_analyzed": clips.size(),
		"samples_analyzed": total_samples,
		"sole_contact_samples": sole_contacts,
		"joint_proxy_contact_samples": proxy_contacts,
		"contact_mismatch_samples": mismatch_samples,
		"clips_with_any_contact_mismatch": clips_with_mismatch,
		"worst_sole_minus_joint_proxy": worst,
		"max_sole_penetration_m": penetration,
		"max_sole_penetration_clip": penetration_clip,
		"world_slip_available": false,
		"world_slip_reason": WORLD_SLIP_REASON,
	}



func _build_report(morphologies: Array, clip_names: Array[String], started: int) -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"probe": "probe_animation_contacts",
		"purpose": "Raw retargeted foot-contact baseline, separating a joint proxy from the skinned sole. No runtime changes, no contact correction.",
		"environment": {
			"godot_version": String(Engine.get_version_info().get("string", "")),
			"platform": OS.get_name(),
			"project": ProjectSettings.globalize_path("res://"),
			"human_asset": "res://assets/characters/human/human_foundation.glb",
			"clip_source": "res://assets/characters/quaternius/mannequin-preview.glb",
			"body_skeleton_same_space": _to_body.is_equal_approx(Transform3D.IDENTITY),
			"body_to_skeleton_translation_m": [_to_body.origin.x, _to_body.origin.y, _to_body.origin.z],
		},
		"parameters": {
			"sample_count": _options["samples"],
			"contact_epsilon_m": CONTACT_EPSILON_M,
			"sole_region_m": SOLE_REGION_M,
			"clip_count": clip_names.size(),
			"clip_order": "sorted by name",
			"clip_filter": Array(_options["clips"]),
			"variant_filter": Array(_options["variants"]),
			"deterministic_sampling": "phase = index / (sample_count - 1); time = phase * clip_duration; fixed variant and clip order; no wall clock in evidence",
		},
		"definitions": {
			"actual_sole": "Lowest world Y among HumanBody vertices whose dominant skin weight belongs to foot_l/ball_l (left) or foot_r/ball_r (right), after blend shapes and skinning. World floor is y=0.",
			"joint_proxy": "Ankle joint origin (foot_l/foot_r) plus the per-morph rest ankle-to-lowest-sole vertical offset. It ignores foot rotation and sole deformation, so it is not a sole measurement.",
			"contact": "A sample is in contact when the measured Y is <= contact_epsilon_m above the world floor.",
			"contact_drift_xz_m": "Sum of XZ movement of the lowest-patch centroid between consecutive contact samples. This is a measured in-place foot movement, not world slip.",
			"world_slip": "Deliberately absent: it cannot be inferred from in-place clips without a per-clip travel profile (speed or distance per cycle).",
			"loop_closure": "Absolute comparison of first and last sample for looping clips; only the summary carries it.",
		},
		"travel_profile": {
			"provided": false,
			"clips": {},
			"world_slip_reason": WORLD_SLIP_REASON,
		},
		"reading_notes": [
			"World floor is y=0 at the rest sole. The probe uses no scene floor and no contact correction; it measures raw retargeted animation.",
			"Foot contacts only: knees, hands, pelvis and other body contacts are not measured; crawl and slide clips can legitimately show no foot contact.",
			"Actual sole is the lowest skinned HumanBody vertex dominated by foot_l/ball_l or foot_r/ball_r; it includes toe and sole skin, so it separates from the ankle joint by a non-constant amount as the foot rotates.",
			"Joint proxy is ankle joint Y plus the per-morph rest ankle-to-lowest-sole offset. It is a rigid vertical proxy, not a sole measurement; comparison fields quantify its error.",
			"Climb, vault and slide clips are authored for a traversal context. Their raw foot heights are reported without a travel/environment profile and must not be read as ground-truth penetration or slip.",
			"World slip is deliberately not computed: no per-clip travel profile is supplied. contact_drift_xz_m is in-place contact-patch movement.",
		],
		"morphologies": morphologies,
		"evidence_sha256": "",
		"elapsed_ms": (Time.get_ticks_usec() - started) / 1000,
	}


func _emit(report: Dictionary) -> bool:
	report["evidence_sha256"] = _sha256(report["morphologies"])
	if report.has("walk_vertical_ik"):
		report["walk_vertical_ik"]["evidence_sha256"] = _sha256(report["walk_vertical_ik"]["variants"])
	if report.has("walk_wide_windows"):
		report["walk_wide_windows"]["evidence_sha256"] = _sha256(report["walk_wide_windows"]["variants"])
	if report.has("walk_three_tap"):
		report["walk_three_tap"]["evidence_sha256"] = _sha256(report["walk_three_tap"]["variants"])
	var text := JSON.stringify(report, "\t")
	var out_path: String = _options["out"]
	if out_path.is_empty():
		print("PROBE_JSON_BEGIN")
		print(text)
		print("PROBE_JSON_END")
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
	print("PROBE_OK morphologies=%d clips=%d samples_per_clip=%d hash=%s" % [
		report["morphologies"].size(),
		report["parameters"]["clip_count"],
		report["parameters"]["sample_count"],
		report["evidence_sha256"],
	])
	return true

func _sha256(value: Variant) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(JSON.stringify(value).to_utf8_buffer())
	return context.finish().hex_encode()


func _fail(message: String) -> void:
	printerr("PROBE ERROR: " + message)
	quit(1)


func _cleanup() -> void:
	if _retarget != null:
		var donor: Node = _retarget.get("_donor")
		if is_instance_valid(donor):
			donor.queue_free()
	if is_instance_valid(_model):
		_model.queue_free()
