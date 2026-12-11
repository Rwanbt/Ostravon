extends SceneTree
## Standalone qualification for static Idle grounding.
##
## Tool-only sole sampler: it repeats the verified probe arithmetic so the
## runtime grounding module contains no vertex/skin code. A shared owning
## extraction would require changing the probe, which is out of this task's
## scope; the calibration table is injected into the runtime module instead.
##
## Run:
##   godot --headless --path prototypes/fps-sandbox \
##     --script res://tools/human/animation/check_idle_grounding.gd
## Add --emit to print a pasteable DEFAULT_CALIBRATION table and skip tests.

const DNA := preload("res://systems/character/human_dna.gd")
const Appearance := preload("res://systems/character/human_appearance.gd")
const Retarget := preload("res://systems/character/animation/human_retarget.gd")
const Grounding := preload("res://systems/character/animation/human_idle_grounding.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const LAB: PackedScene = preload("res://labs/animation_lab/animation_lab.tscn")

const SAMPLE_COUNT := 24
const PHASE_TOLERANCE := 0.0001
const GROUND_TOLERANCE := 0.0001
const FRAME_TOLERANCE := 0.00001
const SIDE_BONES := {
	"left": ["foot_l", "ball_l"],
	"right": ["foot_r", "ball_r"],
}
const VARIANTS := [
	{"key": "neutral", "morphs": {}},
	{"key": "height_min", "morphs": {"height": -1.0}},
	{"key": "height_max", "morphs": {"height": 1.0}},
]

var checks: int = 0
var failures: int = 0
var _appearance: RefCounted
var _retarget: RefCounted
var _model: Node3D
var _body: MeshInstance3D
var _skeleton: Skeleton3D
var _skin: Skin
var _to_body := Transform3D.IDENTITY
var _vertex_count: int = 0
var _mixed := PackedVector3Array()
var _vertex_binds: Array[PackedInt32Array] = []
var _vertex_weights: Array[PackedFloat32Array] = []
var _bind_bones := PackedInt32Array()
var _sole_indices := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var emit_only := OS.get_cmdline_user_args().has("--emit")
	if not _bind_scene():
		_fail("cannot bind the canonical human or retarget donor")
		return
	var measured := _measure_calibration()
	if measured.is_empty():
		_fail("cannot sample the Idle clip")
		return
	if emit_only:
		_emit_calibration(measured)
		_cleanup()
		quit(0)
		return
	var grounding := Grounding.new()
	_expect(grounding.set_calibration(measured), "measured calibration is accepted")
	_check_default_table(grounding, measured)
	_check_ab_exact_frames(grounding, measured)
	_check_uncalibrated_refusal(grounding)
	await _check_lab_path(measured)
	print("Idle grounding: %d passed, %d failed" % [checks - failures, failures])
	_cleanup()
	quit(0 if failures == 0 else 1)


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
	return _prepare_skin()


func _prepare_skin() -> bool:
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
	for side: String in SIDE_BONES:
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
		var bone_name := String(_skeleton.get_bone_name(_bind_bones[dominant_bind]))
		for side: String in SIDE_BONES:
			if not SIDE_BONES[side].has(bone_name):
				continue
			var indices: PackedInt32Array = _sole_indices[side]
			indices.append(vertex)
			_sole_indices[side] = indices
	return not (_sole_indices["left"] as PackedInt32Array).is_empty() \
		and not (_sole_indices["right"] as PackedInt32Array).is_empty()


func _build_mixed_vertices() -> PackedVector3Array:
	var arrays: Array = _body.mesh.surface_get_arrays(0)
	var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var mixed: PackedVector3Array = base.duplicate()
	var shapes: Array = _body.mesh.surface_get_blend_shape_arrays(0)
	var normalized: bool = _body.mesh.get_blend_shape_mode() == Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for shape_index: int in _body.mesh.get_blend_shape_count():
		var weight: float = _body.get_blend_shape_value(shape_index)
		if is_zero_approx(weight):
			continue
		var vertices: PackedVector3Array = shapes[shape_index][Mesh.ARRAY_VERTEX]
		for vertex: int in base.size():
			var delta: Vector3 = vertices[vertex]
			if normalized:
				delta -= base[vertex]
			mixed[vertex] += delta * weight
	return mixed


func _measure_calibration() -> Dictionary:
	var table := {}
	for variant: Dictionary in VARIANTS:
		var values := _measure_variant(variant["morphs"])
		if values.is_empty():
			return {}
		table[variant["key"]] = {"morphs": variant["morphs"], "sole_min_y_m": values}
	return table


func _measure_variant(morphs: Dictionary) -> Array:
	var dna: RefCounted = DNA.new()
	for key: String in morphs:
		dna.set_morph(key, morphs[key])
	if not _appearance.apply(dna):
		return []
	_retarget.rest()
	_mixed = _build_mixed_vertices()
	if not _retarget.select_clip(&"Idle"):
		return []
	var duration: float = _retarget.duration_seconds()
	var values: Array[float] = []
	for index: int in SAMPLE_COUNT:
		var phase := float(index) / float(SAMPLE_COUNT - 1)
		if not _retarget.sample(phase * duration):
			return []
		values.append(_measure_sole_min())
	return values


func _measure_sole_min() -> float:
	var transforms := _skinning_transforms()
	var minimum := INF
	for side: String in SIDE_BONES:
		var indices: PackedInt32Array = _sole_indices[side]
		for vertex: int in indices:
			var local := _mixed[vertex]
			var skinned := Vector3.ZERO
			var influence_binds: PackedInt32Array = _vertex_binds[vertex]
			var influence_weights: PackedFloat32Array = _vertex_weights[vertex]
			for influence: int in influence_binds.size():
				skinned += (transforms[influence_binds[influence]] * local) * influence_weights[influence]
			minimum = minf(minimum, (_body.global_transform * skinned).y)
	return minimum


func _skinning_transforms() -> Array[Transform3D]:
	var transforms: Array[Transform3D] = []
	transforms.resize(_skin.get_bind_count())
	for bind: int in _skin.get_bind_count():
		transforms[bind] = _to_body * _skeleton.get_bone_global_pose(_bind_bones[bind]) * _skin.get_bind_pose(bind)
	return transforms


func _emit_calibration(measured: Dictionary) -> void:
	print("const DEFAULT_CALIBRATION := {")
	for variant: Dictionary in VARIANTS:
		var key: String = variant["key"]
		var values: Array = measured[key]["sole_min_y_m"]
		var formatted: PackedStringArray = []
		for value: float in values:
			formatted.append("%.7f" % value)
		print("\t\"%s\": {\"morphs\": %s, \"sole_min_y_m\": [%s]}," % [
			key, JSON.stringify(variant["morphs"]), ", ".join(formatted),
		])
	print("}")


func _check_default_table(grounding: RefCounted, measured: Dictionary) -> void:
	var defaults: Dictionary = grounding.default_calibration()
	for variant: Dictionary in VARIANTS:
		var key: String = variant["key"]
		var stored: Array = defaults[key]["sole_min_y_m"]
		var expected: Array = measured[key]["sole_min_y_m"]
		_expect(stored.size() == expected.size(), key + ": default table phase count")
		var count := mini(stored.size(), expected.size())
		var max_delta := 0.0
		for index: int in count:
			max_delta = maxf(max_delta, absf(float(stored[index]) - float(expected[index])))
		_expect(max_delta < 0.00001, key + ": default table matches measured sole (max %.7f m)" % max_delta)


func _check_ab_exact_frames(grounding: RefCounted, measured: Dictionary) -> void:
	for variant: Dictionary in VARIANTS:
		var key: String = variant["key"]
		if not _apply_variant(variant["morphs"]):
			_expect(false, key + ": variant applies")
			continue
		var duration: float = _retarget.duration_seconds()
		for index: int in SAMPLE_COUNT:
			var phase := float(index) / float(SAMPLE_COUNT - 1)
			_expect(_retarget.sample(phase * duration), key + ": sample %.3f" % phase)
			var raw_min := _measure_sole_min()
			var expected_offset := -float(measured[key]["sole_min_y_m"][index])
			_expect(absf((-raw_min) - expected_offset) < PHASE_TOLERANCE,
				key + ": raw sole matches calibration at %.3f" % phase)
			var raw_frame: RefCounted = _appearance.pose_frame(0.0)
			var base := _model.position
			var offset: float = grounding.apply(_model, base, key, phase)
			_expect(absf(offset - expected_offset) < PHASE_TOLERANCE,
				key + ": applied offset matches measurement at %.3f" % phase)
			var grounded_min := _measure_sole_min()
			_expect(absf(grounded_min) < GROUND_TOLERANCE,
				key + ": grounded sole is on Y=0 at %.3f (%.6f m)" % [phase, grounded_min])
			var grounded_frame: RefCounted = _appearance.pose_frame(0.0)
			_check_frame_pair(raw_frame, grounded_frame, offset, key + " @ %.3f" % phase)
			grounding.restore(_model)
			_expect(_model.position.is_equal_approx(base), key + ": restore returns base at %.3f" % phase)


func _check_frame_pair(raw: RefCounted, grounded: RefCounted, offset: float, label: String) -> void:
	_expect(raw != null and grounded != null, label + ": frames available")
	if raw == null or grounded == null:
		return
	_expect(raw.delta_seconds == grounded.delta_seconds, label + ": delta_seconds unchanged")
	_expect(_dictionaries_close(raw.rest, grounded.rest), label + ": rest snapshot unchanged")
	_expect(_dictionaries_close(raw.pose, grounded.pose), label + ": final pose unchanged")
	_expect(_bases_close(raw.body_world_transform.basis, grounded.body_world_transform.basis),
		label + ": body basis unchanged")
	_expect(absf(raw.body_world_transform.origin.x - grounded.body_world_transform.origin.x) < FRAME_TOLERANCE,
		label + ": body X unchanged")
	_expect(absf(raw.body_world_transform.origin.z - grounded.body_world_transform.origin.z) < FRAME_TOLERANCE,
		label + ": body Z unchanged")
	_expect(absf((grounded.body_world_transform.origin.y - raw.body_world_transform.origin.y) - offset) < FRAME_TOLERANCE,
		label + ": body Y moved by exactly the grounding offset")
	for bone: StringName in [&"head", &"foot_l", &"foot_r"]:
		_expect(raw.skin_transform(bone).is_equal_approx(grounded.skin_transform(bone)),
			label + ": skin transform preserved for " + String(bone))


func _check_uncalibrated_refusal(grounding: RefCounted) -> void:
	grounding.restore(_model)
	var base := _model.position
	var unknown: float = grounding.apply(_model, base, "uncalibrated", 0.0)
	_expect(absf(unknown) < 0.000001 and _model.position.is_equal_approx(base),
		"unknown morphology is not guessed")


func _check_lab_path(measured: Dictionary) -> void:
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	_expect(lab.ready_to_sample, "lab booted")
	_expect(not lab.grounding_toggle.visible, "lab grounding controls stay hidden by default")
	var idle_index := -1
	for index: int in lab.clip_menu.item_count:
		if lab.clip_menu.get_item_text(index) == "Idle":
			idle_index = index
			break
	_expect(idle_index > 0, "lab exposes the Idle clip")
	if idle_index <= 0:
		lab.queue_free()
		return
	for variant: Dictionary in VARIANTS:
		var key: String = variant["key"]
		lab._reset_morphs()
		var height: float = float(variant["morphs"].get("height", 0.0))
		(lab.morph_controls["height"] as HSlider).value = height
		lab.select_clip(idle_index)
		var raw_frame: RefCounted = lab.appearance.pose_frame(0.0)
		var base: Vector3 = lab.preview.model.position
		lab.set_idle_grounding(true)
		_expect(lab.grounding_applied(), key + ": lab grounding applies")
		var offset: float = lab.grounding_offset()
		_expect(absf(offset + float(measured[key]["sole_min_y_m"][0])) < PHASE_TOLERANCE,
			key + ": lab offset matches phase-0 calibration")
		var grounded_frame: RefCounted = lab.appearance.pose_frame(0.0)
		_check_frame_pair(raw_frame, grounded_frame, offset, "lab " + key)
		lab.set_idle_grounding(false)
		_expect(not lab.grounding_applied(), key + ": lab grounding restores")
		_expect(lab.preview.model.position.is_equal_approx(base), key + ": lab model restored")
		lab.toggle_idle_grounding()
		_expect(lab.grounding_applied() and lab.grounding_toggle.visible,
			key + ": lab keyboard A/B reveals controls and grounds")
		lab.set_idle_grounding(false)
		lab.play_toggle.button_pressed = true
		_expect(not lab.grounding_applied(), key + ": playback does not auto-correct")
		lab.play_toggle.button_pressed = false
	lab.queue_free()


func _apply_variant(morphs: Dictionary) -> bool:
	var dna: RefCounted = DNA.new()
	for key: String in morphs:
		dna.set_morph(key, morphs[key])
	if not _appearance.apply(dna):
		return false
	_retarget.rest()
	_mixed = _build_mixed_vertices()
	return _retarget.select_clip(&"Idle")


func _dictionaries_close(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for key: Variant in a:
		if not b.has(key):
			return false
		var first: Transform3D = a[key]
		var second: Transform3D = b[key]
		if not first.is_equal_approx(second):
			return false
	return true


func _bases_close(a: Basis, b: Basis) -> bool:
	return a.x.distance_to(b.x) < FRAME_TOLERANCE \
		and a.y.distance_to(b.y) < FRAME_TOLERANCE \
		and a.z.distance_to(b.z) < FRAME_TOLERANCE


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
	if _retarget != null:
		var donor: Node = _retarget.get("_donor")
		if is_instance_valid(donor):
			donor.queue_free()
	if is_instance_valid(_model):
		_model.queue_free()
