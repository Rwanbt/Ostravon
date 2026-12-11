extends SceneTree
## Standalone runtime neutral facial audit and fixed close-up capture.
##
## Read-only with respect to the canonical asset: it instantiates
## assets/characters/human/human_foundation.glb, applies a neutral HumanDNA with no
## groom backend, audits the canonical face rig/morphs, and optionally captures fixed
## close-ups through the real renderer. It never animates identity controls as
## expressions and never writes inside the project. Capture output goes to
## OSTRAVON_HUMAN_CAPTURE_DIR (absolute path) or --capture-dir.
##
## Headless: the audit runs and captures are skipped with a reported reason.
## Non-headless: captures are requested only when an absolute capture directory is
## available. A capture failure is an error; an unavailable display or directory is
## reported, not silently ignored.

const DNA := preload("res://systems/character/human_dna.gd")
const Appearance := preload("res://systems/character/human_appearance.gd")
const Catalog := preload("res://systems/character/anatomy/human_catalog.gd")
const FaceStyle := preload("res://systems/character/surface/human_face_style.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")

const SCHEMA_VERSION := 1
const TOOL_NAME := "check_face_neutral"
const METRIC_SCOPE := "runtime neutral facial audit; canonical GLB read-only; identity controls are not animated and no expression claim is made"
const CAPTURE_SIZE := Vector2i(1280, 720)
const CAPTURE_FOV := 30.0
const CAPTURE_DISTANCE_M := 0.55
const FACE_PART_NAMES: Array[String] = ["HumanEyes", "HumanBrows", "HumanLashes", "HumanTeeth"]
const EXPECTED_FACE_MORPHS := {
	"HumanEyes": 46,
	"HumanBrows": 109,
	"HumanLashes": 56,
	"HumanTeeth": 27,
}
const EXPECTED_BODY_MORPHS := 294
const EXPECTED_BONES := 53
const EXPECTED_IDENTITY_PARAMETERS := 155
const EXPECTED_FACIAL_PARAMETERS := 148
const EXPECTED_SURFACE_CONTROLS := 10
const EXPECTED_DNA_SCHEMA := 8
const HEAD_WEIGHT_TOLERANCE := 0.0001
const POSE_FINITE_EPSILON := 0.000001
const EXPRESSION_TERMS: Array[String] = [
	"blink", "smile", "jaw_open", "eyelid", "gaze", "frown", "emotion",
	"mouth_open", "squint", "kiss", "anger", "joy", "sad", "surprise",
]
const DEDICATED_FACE_BONE_TERMS: Array[String] = [
	"jaw", "eye", "eyelid", "lid", "brow", "lash", "tongue", "teeth",
]
const CAPTURE_VIEWS := [
	{"name": "front", "offset": Vector3(0.0, 0.0, CAPTURE_DISTANCE_M)},
	{"name": "left", "offset": Vector3(-CAPTURE_DISTANCE_M, 0.0, 0.0)},
	{"name": "right", "offset": Vector3(CAPTURE_DISTANCE_M, 0.0, 0.0)},
	{"name": "three_quarter", "offset": Vector3(-0.39, 0.0, 0.39)},
]

var _appearance: RefCounted
var _model: Node3D
var _body: MeshInstance3D
var _skeleton: Skeleton3D
var _options: Dictionary = {}
var _checks: Array = []
var _failures: Array = []
var _capture_failures: Array = []
var _help_requested: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_options = _parse_options()
	if _options.is_empty():
		if not _help_requested:
			_fail("invalid options")
		return
	var started := Time.get_ticks_usec()
	var headless := DisplayServer.get_name() == "headless"
	var capture_dir := _resolve_capture_dir()
	var capture_requested := not headless and not capture_dir.is_empty() \
		and capture_dir.is_absolute_path()
	var viewport: SubViewport = null
	var stage := Node3D.new()
	stage.name = "FaceAuditStage"
	if capture_requested:
		viewport = SubViewport.new()
		viewport.name = "FaceCaptureViewport"
		viewport.size = CAPTURE_SIZE
		viewport.own_world_3d = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		viewport.msaa_3d = Viewport.MSAA_4X
		root.add_child(viewport)
		viewport.add_child(stage)
	else:
		root.add_child(stage)
	_model = MODEL.instantiate()
	stage.add_child(_model)
	_appearance = Appearance.new()
	if not _appearance.bind_model(_model):
		_fail("cannot bind the canonical human model")
		return
	if not _appearance.apply(DNA.new()):
		_fail("cannot apply neutral HumanDNA")
		return
	_skeleton = _appearance.adaptive_rig.skeleton
	_body = _appearance.body_mesh()
	if _skeleton == null or _body == null:
		_fail("canonical human skeleton or body is missing")
		return
	var audit := _audit_neutral()
	var captures := {}
	if capture_requested:
		captures = await _capture_neutral(viewport, stage, capture_dir)
	else:
		var reason := "headless"
		if not headless:
			reason = "no absolute capture directory"
		captures = {
			"requested": false,
			"skipped_reason": reason,
			"resolution": [CAPTURE_SIZE.x, CAPTURE_SIZE.y],
			"files": [],
		}
	var report := _build_report(audit, captures, started)
	var emitted := _emit(report)
	_cleanup()
	if not emitted:
		quit(1)
		return
	quit(0 if _failures.is_empty() and _capture_failures.is_empty() else 1)


func _parse_options() -> Dictionary:
	var options := {
		"out": "",
		"capture_dir": OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR"),
	}
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			options["out"] = argument.trim_prefix("--out=")
		elif argument.begins_with("--capture-dir="):
			options["capture_dir"] = argument.trim_prefix("--capture-dir=")
		elif argument == "--help":
			print("Usage: godot --path <project> [--rendering-method forward_plus] --script res://tools/human/animation/check_face_neutral.gd -- [--out=file] [--capture-dir=absolute_dir]")
			print("Headless runs the audit only. Non-headless captures four fixed close-ups")
			print("(front, left, right, three-quarter) when an absolute capture directory is available.")
			print("Identity controls are never animated; this is a neutral audit.")
			_help_requested = true
			quit(0)
			return {}
		else:
			printerr("FACE AUDIT ERROR: unknown option: ", argument)
			return {}
	return options


func _resolve_capture_dir() -> String:
	var value: String = _options["capture_dir"]
	if value.is_empty():
		return ""
	return value


func _expect(condition: bool, name: String, detail: String = "") -> void:
	var entry := {"name": name, "ok": condition, "detail": detail}
	_checks.append(entry)
	if not condition:
		_failures.append(name + ("" if detail.is_empty() else ": " + detail))
		printerr("FAIL: ", name, "" if detail.is_empty() else ": " + detail)


func _audit_neutral() -> Dictionary:
	_expect(_skeleton.get_bone_count() == EXPECTED_BONES,
		"skeleton has the canonical bone count",
		"expected %d, got %d" % [EXPECTED_BONES, _skeleton.get_bone_count()])
	var bone_names: Array[String] = []
	for index: int in _skeleton.get_bone_count():
		bone_names.append(String(_skeleton.get_bone_name(index)))
	var face_bones: Array[String] = []
	var dedicated_face_bones: Array[String] = []
	for bone_name: String in bone_names:
		var lower := bone_name.to_lower()
		if lower == "head" or lower == "neck_01" or _matches_any(lower, DEDICATED_FACE_BONE_TERMS):
			face_bones.append(bone_name)
		if _matches_any(lower, DEDICATED_FACE_BONE_TERMS):
			dedicated_face_bones.append(bone_name)
	_expect(face_bones.has("head"), "canonical head bone exists")
	_expect(dedicated_face_bones.is_empty(), "no dedicated facial bones",
		"found " + str(dedicated_face_bones))
	var face_parts := {}
	var expression_names: Array[String] = []
	var total_face_morphs := 0
	for part_name: String in FACE_PART_NAMES:
		var part: MeshInstance3D = _model.find_child(part_name, true, false) as MeshInstance3D
		_expect(part != null, "face part exists: " + part_name)
		if part == null:
			continue
		var part_audit := _audit_face_part(part_name, part)
		face_parts[part_name] = part_audit
		total_face_morphs += int(part_audit["morph_count"])
		for expression_name: String in part_audit["expression_like_names"]:
			if not expression_names.has(expression_name):
				expression_names.append(expression_name)
	_expect(face_parts.size() == FACE_PART_NAMES.size(),
		"all four canonical face parts are present")
	_expect(int(total_face_morphs) == 238, "face-part morph target total is canonical",
		"expected 238, got %d" % total_face_morphs)
	var body_morphs: int = _body.mesh.get_blend_shape_count() if _body.mesh != null else -1
	_expect(body_morphs == EXPECTED_BODY_MORPHS, "body morph target count is canonical",
		"expected %d, got %d" % [EXPECTED_BODY_MORPHS, body_morphs])
	var body_neutral_error := _blend_shape_neutral_error(_body)
	_expect(body_neutral_error <= 0.0000001, "body morphs are neutral",
		"max |value| %.9f" % body_neutral_error)
	if _body.mesh != null:
		for index: int in _body.mesh.get_blend_shape_count():
			var expression_name := String(_body.mesh.get_blend_shape_name(index))
			if _is_expression_name(expression_name) and not expression_names.has(expression_name):
				expression_names.append(expression_name)
	_expect(expression_names.is_empty(), "no expression-like morph target names",
		"found " + str(expression_names))
	var animation_players := _model.find_children("*", "AnimationPlayer", true, false)
	_expect(animation_players.is_empty(), "canonical GLB contains no animation player",
		"found %d" % animation_players.size())
	var facial_parameters := 0
	for parameter: String in DNA.PARAMETERS:
		if Catalog.META.has(parameter) and String(Catalog.META[parameter]["group"]) != "Body":
			facial_parameters += 1
	_expect(DNA.PARAMETERS.size() == EXPECTED_IDENTITY_PARAMETERS,
		"identity parameter count is canonical",
		"expected %d, got %d" % [EXPECTED_IDENTITY_PARAMETERS, DNA.PARAMETERS.size()])
	_expect(facial_parameters == EXPECTED_FACIAL_PARAMETERS,
		"facial identity parameter count is canonical",
		"expected %d, got %d" % [EXPECTED_FACIAL_PARAMETERS, facial_parameters])
	var surface_controls := FaceStyle.COLORS.size() + FaceStyle.RANGES.size()
	_expect(surface_controls == EXPECTED_SURFACE_CONTROLS,
		"face surface control count is canonical",
		"expected %d, got %d" % [EXPECTED_SURFACE_CONTROLS, surface_controls])
	_expect(DNA.SCHEMA_VERSION == EXPECTED_DNA_SCHEMA, "DNA schema version is expected",
		"expected %d, got %d" % [EXPECTED_DNA_SCHEMA, DNA.SCHEMA_VERSION])
	var frame: RefCounted = _appearance.pose_frame(0.0)
	var frame_ok := frame != null
	_expect(frame_ok, "neutral HumanPoseFrame exists")
	if frame != null:
		_expect(frame.pose.size() == EXPECTED_BONES, "neutral pose frame covers every bone",
			"got %d" % frame.pose.size())
		var finite := true
		for name: StringName in frame.pose:
			var transform: Transform3D = frame.pose[name]
			finite = finite and transform.origin.is_finite() and transform.basis.x.is_finite() \
				and transform.basis.y.is_finite() and transform.basis.z.is_finite()
		_expect(finite, "neutral pose frame is finite")
	var manifest := _read_manifest_face_fit()
	if manifest.has("face_fit_error_m"):
		var fit: Dictionary = manifest["face_fit_error_m"]
		for part_name: String in face_parts:
			if fit.has(part_name):
				face_parts[part_name]["manifest_fit_error_m"] = float(fit[part_name])
	return {
		"dna": {
			"schema_version": DNA.SCHEMA_VERSION,
			"parameters": DNA.PARAMETERS.size(),
			"facial_parameters": facial_parameters,
			"neutral_morphs_zero": body_neutral_error <= 0.0000001,
		},
		"skeleton": {
			"bone_count": _skeleton.get_bone_count(),
			"face_bones": face_bones,
			"dedicated_facial_bones": dedicated_face_bones,
			"animation_players": animation_players.size(),
		},
		"face_parts": face_parts,
		"body": {
			"morph_count": body_morphs,
			"neutral_max_abs_morph": body_neutral_error,
			"runtime_vertices": _body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() \
				if _body.mesh != null and _body.mesh.get_surface_count() > 0 else 0,
		},
		"identity": {
			"facial_parameters": facial_parameters,
			"surface_controls": surface_controls,
		},
		"expression_like_morph_names": expression_names,
		"manifest": manifest,
		"checks": _checks.duplicate(true),
		"failures": _failures.duplicate(),
	}


func _audit_face_part(part_name: String, part: MeshInstance3D) -> Dictionary:
	var mesh: Mesh = part.mesh
	var morph_count: int = mesh.get_blend_shape_count() if mesh != null else -1
	var expected_morphs: int = EXPECTED_FACE_MORPHS.get(part_name, -1)
	_expect(morph_count == expected_morphs, "face-part morph count: " + part_name,
		"expected %d, got %d" % [expected_morphs, morph_count])
	_expect(part.skin != null, "face part has a skin: " + part_name)
	var neutral_error := _blend_shape_neutral_error(part)
	_expect(neutral_error <= 0.0000001, "face-part morphs are neutral: " + part_name,
		"max |value| %.9f" % neutral_error)
	var expression_names: Array[String] = []
	if mesh != null:
		for index: int in mesh.get_blend_shape_count():
			var name := String(mesh.get_blend_shape_name(index))
			if _is_expression_name(name):
				expression_names.append(name)
	_expect(expression_names.is_empty(), "no expression-like morph names: " + part_name,
		"found " + str(expression_names))
	if mesh == null or part.skin == null:
		return {
			"morph_count": morph_count,
			"surface_count": 0,
			"runtime_vertices": 0,
			"neutral_max_abs_morph": neutral_error,
			"head_weighted": false,
			"max_weight_sum_error": 1.0,
			"max_influences": 0,
			"expression_like_names": expression_names,
			"manifest_fit_error_m": 0.0,
		}
	var weight_audit := _audit_part_weights(part)
	_expect(int(weight_audit["non_head_influences"]) == 0,
		"face part is head-weighted: " + part_name,
		"non-head influences %d" % weight_audit["non_head_influences"])
	_expect(float(weight_audit["max_weight_sum_error"]) <= HEAD_WEIGHT_TOLERANCE,
		"face-part weights sum to one: " + part_name,
		"max error %.9f" % weight_audit["max_weight_sum_error"])
	return {
		"morph_count": morph_count,
		"surface_count": mesh.get_surface_count() if mesh != null else 0,
		"runtime_vertices": weight_audit["vertices"],
		"neutral_max_abs_morph": neutral_error,
		"head_weighted": int(weight_audit["non_head_influences"]) == 0,
		"max_weight_sum_error": weight_audit["max_weight_sum_error"],
		"max_influences": weight_audit["max_influences"],
		"expression_like_names": expression_names,
		"manifest_fit_error_m": 0.0,
	}


func _audit_part_weights(part: MeshInstance3D) -> Dictionary:
	var mesh: Mesh = part.mesh
	var skin: Skin = part.skin
	var vertices := 0
	var influences := 0
	var non_head := 0
	var max_error := 0.0
	var max_influences := 0
	for surface: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		if positions.is_empty() or bones.is_empty() or weights.is_empty():
			continue
		var stride := bones.size() / positions.size()
		for vertex: int in positions.size():
			var sum := 0.0
			var count := 0
			for slot: int in stride:
				var weight: float = weights[vertex * stride + slot]
				if weight <= 0.0:
					continue
				count += 1
				sum += weight
				var bind: int = bones[vertex * stride + slot]
				var bone_name: StringName = skin.get_bind_name(bind)
				var bone_index: int = _skeleton.find_bone(bone_name) if not bone_name.is_empty() else skin.get_bind_bone(bind)
				if bone_index < 0 or String(_skeleton.get_bone_name(bone_index)) != "head":
					non_head += 1
			vertices += 1
			influences += count
			max_influences = maxi(max_influences, count)
			max_error = maxf(max_error, absf(sum - 1.0))
	return {
		"vertices": vertices,
		"influences": influences,
		"non_head_influences": non_head,
		"max_weight_sum_error": max_error,
		"max_influences": max_influences,
	}


func _blend_shape_neutral_error(mesh_instance: MeshInstance3D) -> float:
	if mesh_instance == null or mesh_instance.mesh == null:
		return INF
	var maximum := 0.0
	for index: int in mesh_instance.mesh.get_blend_shape_count():
		maximum = maxf(maximum, absf(mesh_instance.get_blend_shape_value(index)))
	return maximum


func _read_manifest_face_fit() -> Dictionary:
	var path := "res://assets/characters/human/human_foundation.json"
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		_expect(false, "canonical foundation manifest parses")
		return {}
	var face_parts: Variant = parsed.get("face_parts")
	var fit := {}
	if face_parts is Dictionary:
		for part_name: String in FACE_PART_NAMES:
			if face_parts.has(part_name) and face_parts[part_name] is Dictionary:
				fit[part_name] = float(face_parts[part_name].get("fit_reference_max_error_m", -1.0))
	return {
		"glb_sha256": String(parsed.get("glb_sha256", "")),
		"face_fit_error_m": fit,
	}


func _is_expression_name(name: String) -> bool:
	return _matches_any(name.to_lower(), EXPRESSION_TERMS)


func _matches_any(value: String, terms: Array[String]) -> bool:
	for term: String in terms:
		if value.contains(term):
			return true
	return false


func _capture_neutral(viewport: SubViewport, stage: Node3D, capture_dir: String) -> Dictionary:
	var files: Array[String] = []
	var views: Array[String] = []
	if viewport == null:
		_capture_failures.append("capture requested without a viewport")
		return {"requested": true, "skipped_reason": "", "resolution": [CAPTURE_SIZE.x, CAPTURE_SIZE.y], "files": files, "views": views}
	if DirAccess.make_dir_recursive_absolute(capture_dir) != OK:
		_capture_failures.append("cannot create capture directory")
		return {"requested": true, "skipped_reason": "", "resolution": [CAPTURE_SIZE.x, CAPTURE_SIZE.y], "files": files, "views": views}
	var camera := Camera3D.new()
	camera.name = "FaceCaptureCamera"
	camera.fov = CAPTURE_FOV
	camera.near = 0.01
	camera.far = 10.0
	stage.add_child(camera)
	camera.current = true
	var head_index := _skeleton.find_bone("head")
	if head_index < 0:
		_capture_failures.append("head bone missing")
		return {"requested": true, "skipped_reason": "", "resolution": [CAPTURE_SIZE.x, CAPTURE_SIZE.y], "files": files, "views": views}
	var head_world := _skeleton.global_transform * _skeleton.get_bone_global_pose(head_index).origin
	var target := head_world + Vector3(0.0, 0.06, 0.02)
	_add_environment_and_lights(stage, target)
	for view: Dictionary in CAPTURE_VIEWS:
		var view_name: String = view["name"]
		var offset: Vector3 = view["offset"]
		camera.position = target + offset
		camera.look_at(target, Vector3.UP)
		for frame: int in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var image: Image = viewport.get_texture().get_image()
		if image == null or image.is_empty():
			_capture_failures.append("empty capture: " + view_name)
			continue
		var path := capture_dir.path_join("face_" + view_name + ".png")
		var error := image.save_png(path)
		if error != OK:
			_capture_failures.append("save failed: " + view_name)
			continue
		files.append(path)
		views.append(view_name)
	return {
		"requested": true,
		"skipped_reason": "",
		"resolution": [CAPTURE_SIZE.x, CAPTURE_SIZE.y],
		"files": files,
		"views": views,
		"target_world": [target.x, target.y, target.z],
	}


func _add_environment_and_lights(stage: Node3D, target: Vector3) -> void:
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#202b35")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#cbd8e8")
	environment.environment.ambient_light_energy = 0.3
	stage.add_child(environment)
	for light_data: Array in [
		[Vector3(-2, 2.5, 3), 0.9, Color("#fff8ef")],
		[Vector3(2, 1.7, 1), 0.45, Color("#e3edff")],
		[Vector3(0, 2.4, -2), 0.22, Color.WHITE],
	]:
		var light := DirectionalLight3D.new()
		var position: Vector3 = light_data[0]
		var energy: float = light_data[1]
		var color: Color = light_data[2]
		light.position = position
		light.light_energy = energy
		light.light_color = color
		stage.add_child(light)
		light.look_at(target, Vector3.UP)


func _build_report(audit: Dictionary, captures: Dictionary, started: int) -> Dictionary:
	var report := {
		"schema_version": SCHEMA_VERSION,
		"tool": TOOL_NAME,
		"metric_scope": METRIC_SCOPE,
		"model": "res://assets/characters/human/human_foundation.glb",
		"audit": audit,
		"captures": captures,
		"capture_failures": _capture_failures.duplicate(),
		"checks": {
			"passed": _checks.size() - _failures.size(),
			"failed": _failures.size(),
			"failures": _failures.duplicate(),
		},
		"evidence_sha256": "",
		"elapsed_ms": (Time.get_ticks_usec() - started) / 1000,
	}
	report["evidence_sha256"] = _sha256(audit)
	return report


func _emit(report: Dictionary) -> bool:
	var text := JSON.stringify(report, "\t")
	var out_path: String = _options["out"]
	if out_path.is_empty():
		print("FACE_AUDIT_JSON_BEGIN")
		print(text)
		print("FACE_AUDIT_JSON_END")
	else:
		var directory := out_path.get_base_dir()
		if not directory.is_empty():
			DirAccess.make_dir_recursive_absolute(directory)
		var file := FileAccess.open(out_path, FileAccess.WRITE)
		if file == null:
			printerr("FACE AUDIT ERROR: cannot write output: ", out_path)
			return false
		file.store_string(text)
		file.close()
	print("%s checks=%d failed=%d capture_failures=%d captures=%d hash=%s" % [
		"FACE_AUDIT_OK" if _failures.is_empty() and _capture_failures.is_empty() else "FACE_AUDIT_FAIL",
		report["checks"]["passed"], report["checks"]["failed"], _capture_failures.size(),
		report["captures"]["files"].size(), report["evidence_sha256"]])
	return true


func _sha256(value: Variant) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(JSON.stringify(value).to_utf8_buffer())
	return context.finish().hex_encode()


func _fail(message: String) -> void:
	printerr("FACE AUDIT ERROR: ", message)
	quit(1)


func _cleanup() -> void:
	if is_instance_valid(_model):
		_model.queue_free()
