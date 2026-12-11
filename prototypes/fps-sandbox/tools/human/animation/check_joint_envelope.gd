extends SceneTree
## Standalone V8 per-joint envelope experiment.
##
## CPU verification is independent of rendering: every mesh surface is read,
## morph targets are applied, per-joint bind-space AABBs are built, the union
## is reconstructed from bone_global_pose * bind_pose per joint, and every
## actual CPU-skinned vertex is tested for containment.
##
## Rendered coordinate stress is a separate Forward+ section. It applies
## non-identity model transforms and compares the envelope AABB against the
## oversized diagnostic AABB in pixels. It does not substitute for the CPU proof.
##
## No runtime, canonical, groom, shared or identity file is edited; custom AABBs
## are transient and restored. No production bounds are adopted.

const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const DNA := preload("res://systems/character/human_dna.gd")
const Appearance := preload("res://systems/character/human_appearance.gd")
const Retarget := preload("res://systems/character/animation/human_retarget.gd")
const EnvelopeMath := preload("res://tools/human/animation/morph_culling_envelope.gd")
const JointEnvelope := preload("res://systems/character/animation/human_joint_envelope.gd")

const PROFILES := [
	{"name": "A", "morphs": {"height": -0.8, "head_width": 0.6}},
	{"name": "B", "morphs": {"height": 0.8, "head_height": -0.45, "weight": 0.45}},
]
const SAMPLED_PHASES := 16
const HELDOUT_PHASES := 8
const UPDATE_ITERATIONS := 1000
const EXPECTED_V8_SURFACES := 6
const EXPECTED_V8_VERTICES := 20461
const DIAGNOSTIC_AABB := AABB(Vector3(-3.0, -2.0, -3.0), Vector3(6.0, 5.0, 6.0))
const BACKGROUND := Color("#000000")
const COUNT_STEP := 2
const CAPTURE_SIZE := Vector2i(1280, 720)

var _options: Dictionary = {"out": ""}
var _headless := false
var _model: Node3D
var _appearance: RefCounted
var _retarget: RefCounted
var _skeleton: Skeleton3D
var _meshes: Array[MeshInstance3D] = []
var _saved_custom_bounds: Dictionary = {}
var _profile_cache: Dictionary = {}
var _cpu_results: Array = []
var _render_results: Array = []
var _failures: Array[String] = []
var _viewport: SubViewport
var _full_camera: Camera3D
var _close_camera: Camera3D
var _environment: Environment


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_options = _parse_options()
	if _options.is_empty():
		return
	_headless = DisplayServer.get_name() == "headless"
	_model = MODEL.instantiate()
	root.add_child(_model)
	_appearance = Appearance.new()
	if not _appearance.bind_model(_model):
		_fatal("human appearance bind failed")
		return
	_retarget = Retarget.new()
	var skeletons := _model.find_children("*", "Skeleton3D", true, false)
	if skeletons.size() != 1:
		_fatal("expected one Skeleton3D")
		return
	_skeleton = skeletons[0] as Skeleton3D
	if not _retarget.bind(root, _skeleton):
		_fatal("retarget bind failed")
		return
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.skin != null and mesh.mesh != null:
			_meshes.append(mesh)
	if _meshes.size() != 5:
		_fatal("expected five skinned meshes, got " + str(_meshes.size()))
		return
	for mesh: MeshInstance3D in _meshes:
		_saved_custom_bounds[mesh] = mesh.custom_aabb
	for profile: Dictionary in PROFILES:
		if not _apply_profile(profile):
			return
		var built := _build_profile_bounds(profile["name"])
		_profile_cache[profile["name"]] = built
		var containment := await _verify_cpu_containment(profile["name"], built)
		var timing := _time_updates(built)
		var compactness := _compactness_at_probe(built)
		_cpu_results.append({
			"profile": profile["name"],
			"build_ms": built["build_ms"],
			"surface_count": built["surface_count"],
			"vertices": built["vertices"],
			"joint_count": built["joint_count"],
			"all_surfaces": built["surface_count"] == EXPECTED_V8_SURFACES,
			"all_vertices": built["vertices"] == EXPECTED_V8_VERTICES,
			"containment": containment,
			"timing": timing,
			"compactness": compactness,
			"per_mesh": _mesh_summary(built),
		})
	var cpu_passed := true
	for result: Dictionary in _cpu_results:
		if int(result["containment"]["outside"]) != 0:
			cpu_passed = false
			_failures.append("CPU containment failed for profile " + String(result["profile"]))
		if not bool(result["all_surfaces"]):
			cpu_passed = false
			_failures.append("surface count mismatch for profile " + String(result["profile"]))
		if not bool(result["all_vertices"]):
			cpu_passed = false
			_failures.append("vertex count mismatch for profile " + String(result["profile"]))
	if not _headless:
		await _render_coordinate_stress()
	else:
		_render_results = []
	var report := _build_report(cpu_passed)
	_restore_bounds()
	if not _emit(report):
		quit(1)
		return
	_model.queue_free()
	quit(0 if cpu_passed else 1)


func _parse_options() -> Dictionary:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_options["out"] = argument.trim_prefix("--out=")
		elif argument == "--help":
			print("Usage: godot --path <project> --script res://tools/human/animation/check_joint_envelope.gd -- [--out=file]")
			return {}
		else:
			_fatal("unknown option: " + argument)
			return {}
	return _options


func _fatal(message: String) -> void:
	printerr("JOINT_ENVELOPE ERROR: " + message)
	quit(1)


func _apply_profile(profile: Dictionary) -> bool:
	var dna: RefCounted = DNA.new()
	for key: String in profile["morphs"]:
		if not dna.set_morph(key, float(profile["morphs"][key])):
			_fatal("invalid morph " + key)
			return false
	if not _appearance.apply(dna):
		_fatal("appearance apply failed for profile " + String(profile["name"]))
		return false
	return true


func _build_profile_bounds(profile_name: String) -> Dictionary:
	var start := Time.get_ticks_usec()
	var per_mesh: Dictionary = {}
	var total_surfaces := 0
	var total_vertices := 0
	var total_joints := 0
	for mesh: MeshInstance3D in _meshes:
		var envelope := JointEnvelope.new()
		var surface_data: Array = []
		var mesh_surfaces := mesh.mesh.get_surface_count()
		for surface_index: int in mesh_surfaces:
			surface_data.append(_surface_morph_data(mesh, surface_index))
		var fitted := envelope.fit_mesh(mesh)
		total_surfaces += int(fitted["surfaces"])
		total_vertices += int(fitted["vertices"])
		total_joints += envelope.joint_count()
		per_mesh[String(mesh.name)] = {
			"envelope": envelope,
			"surfaces": surface_data,
			"surface_count": mesh_surfaces,
			"vertices": _surface_vertex_total(surface_data),
			"joints": envelope.joint_count(),
		}
	return {
		"profile": profile_name,
		"per_mesh": per_mesh,
		"surface_count": total_surfaces,
		"vertices": total_vertices,
		"joint_count": total_joints,
		"build_ms": (Time.get_ticks_usec() - start) / 1000.0,
	}


func _surface_morph_data(mesh: MeshInstance3D, surface_index: int) -> Dictionary:
	var arrays: Array = mesh.mesh.surface_get_arrays(surface_index)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var shape_arrays: Array = mesh.mesh.surface_get_blend_shape_arrays(surface_index)
	var active_shapes: Array = []
	for shape_index: int in mini(mesh.mesh.get_blend_shape_count(), shape_arrays.size()):
		var value := mesh.get_blend_shape_value(shape_index)
		if absf(value) <= 0.000001:
			continue
		var shape: Array = shape_arrays[shape_index]
		if shape.is_empty() or shape[Mesh.ARRAY_VERTEX] == null:
			continue
		active_shapes.append({"value": value, "vertices": shape[Mesh.ARRAY_VERTEX]})
	var morphed := PackedVector3Array()
	morphed.resize(positions.size())
	for index: int in positions.size():
		var vertex := positions[index]
		for shape: Dictionary in active_shapes:
			var shape_vertices: PackedVector3Array = shape["vertices"]
			if index < shape_vertices.size():
				vertex += float(shape["value"]) * (shape_vertices[index] - positions[index])
		morphed[index] = vertex
	return {
		"vertices": morphed,
		"joints": joints,
		"weights": weights,
		"shape_array_count": shape_arrays.size(),
	}


func _surface_vertex_total(surface_data: Array) -> int:
	var total := 0
	for data: Dictionary in surface_data:
		total += (data["vertices"] as PackedVector3Array).size()
	return total


func _verify_cpu_containment(profile_name: String, built: Dictionary) -> Dictionary:
	if not _set_pose("animated"):
		return {"checks": 0, "outside": 1, "max_outside_m": 0.0, "error": "no animated clip"}
	var duration := float(_retarget.duration_seconds())
	var sampled := _phase_list(SAMPLED_PHASES, 0.0)
	var heldout := _phase_list(HELDOUT_PHASES, 0.5)
	var checks := 0
	var outside := 0
	var max_outside := 0.0
	for phase: float in sampled + heldout:
		if not _retarget.sample(duration * phase):
			return {"checks": checks, "outside": outside + 1, "max_outside_m": max_outside,
				"error": "sample failed"}
		for mesh: MeshInstance3D in _meshes:
			var mesh_data: Dictionary = built["per_mesh"][String(mesh.name)]
			var union: AABB = mesh_data["envelope"].build_union(mesh.skin, _skeleton)
			for data: Dictionary in mesh_data["surfaces"]:
				var vertices: PackedVector3Array = data["vertices"]
				var joints: PackedInt32Array = data["joints"]
				var weights: PackedFloat32Array = data["weights"]
				for index: int in vertices.size():
					var actual := _skin_vertex(vertices[index], index, joints, weights, mesh.skin)
					checks += 1
					if not union.has_point(actual):
						outside += 1
						max_outside = maxf(max_outside, _outside_distance(union, actual))
	return {
		"checks": checks,
		"outside": outside,
		"max_outside_m": max_outside,
		"sampled_phases": sampled.size(),
		"heldout_phases": heldout.size(),
	}


func _skin_vertex(vertex: Vector3, index: int, joints: PackedInt32Array,
		weights: PackedFloat32Array, skin: Skin) -> Vector3:
	var stride := joints.size() / maxi(int(weights.size() / 4), 1)
	var skinned := Vector3.ZERO
	var total := 0.0
	for slot: int in stride:
		var weight := weights[index * stride + slot]
		if weight <= 0.0:
			continue
		var bind_index := joints[index * stride + slot]
		var bone_index := skin.get_bind_bone(bind_index)
		if bone_index < 0:
			var bone_name := skin.get_bind_name(bind_index)
			bone_index = _skeleton.find_bone(bone_name)
		if bone_index < 0:
			continue
		skinned += weight * (_skeleton.get_bone_global_pose(bone_index) * skin.get_bind_pose(bind_index) * vertex)
		total += weight
	if total <= 0.0:
		return vertex
	return skinned / total


func _mesh_summary(built: Dictionary) -> Dictionary:
	var summary: Dictionary = {}
	for mesh_name: String in built["per_mesh"]:
		var mesh_data: Dictionary = built["per_mesh"][mesh_name]
		summary[mesh_name] = {
			"surface_count": mesh_data["surface_count"],
			"vertices": mesh_data["vertices"],
			"joint_count": mesh_data["joints"],
		}
	return summary


func _time_updates(built: Dictionary) -> Dictionary:
	var samples_us: Array = []
	for _iteration: int in UPDATE_ITERATIONS:
		var start := Time.get_ticks_usec()
		for mesh: MeshInstance3D in _meshes:
			var mesh_data: Dictionary = built["per_mesh"][String(mesh.name)]
			mesh_data["envelope"].build_union(mesh.skin, _skeleton)
		samples_us.append(Time.get_ticks_usec() - start)
	return {"update": EnvelopeMath.new().timing(samples_us), "iterations": UPDATE_ITERATIONS}


func _compactness_at_probe(built: Dictionary) -> Dictionary:
	var math := EnvelopeMath.new()
	var per_mesh: Dictionary = {}
	for mesh: MeshInstance3D in _meshes:
		var mesh_data: Dictionary = built["per_mesh"][String(mesh.name)]
		var union: AABB = mesh_data["envelope"].build_union(mesh.skin, _skeleton)
		per_mesh[String(mesh.name)] = math.compactness(union, DIAGNOSTIC_AABB)
	return {"per_mesh": per_mesh}


func _phase_list(count: int, offset: float) -> Array:
	var phases: Array = []
	for index: int in count:
		phases.append((float(index) + offset) / count)
	return phases


func _set_pose(pose_name: String) -> bool:
	if pose_name == "static":
		_retarget.rest()
		return true
	var clips: PackedStringArray = _retarget.clips()
	var clip := StringName("Walk")
	if not clips.has(clip):
		clip = StringName("Idle")
	if not clips.has(clip) or not _retarget.select_clip(clip):
		return false
	return _retarget.sample(float(_retarget.duration_seconds()) * 0.25)


func _render_coordinate_stress() -> void:
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		return
	_setup_viewport()
	var transforms: Array = [
		{"name": "identity", "transform": Transform3D.IDENTITY},
		{"name": "offset_rotation_scale", "transform": Transform3D(
			Basis(Vector3.UP, deg_to_rad(27.0)).scaled(Vector3(1.2, 1.2, 1.2)),
			Vector3(0.6, 0.12, -0.35))},
	]
	for profile: Dictionary in PROFILES:
		if not _apply_profile(profile):
			return
		_profile_cache[profile["name"]] = _build_profile_bounds(profile["name"])
		if not _set_pose("animated"):
			return
		for stress: Dictionary in transforms:
			_model.transform = stress["transform"]
			_update_cameras()
			var meshes: Dictionary = {}
			for mesh: MeshInstance3D in _meshes:
				var mesh_data: Dictionary = _profile_cache[profile["name"]]["per_mesh"][String(mesh.name)]
				var union: AABB = mesh_data["envelope"].build_union(mesh.skin, _skeleton)
				_set_all_visible(false)
				mesh.visible = true
				mesh.custom_aabb = union
				_close_camera.current = true
				await _render()
				var union_pixels := _count_pixels()
				mesh.custom_aabb = DIAGNOSTIC_AABB
				_close_camera.current = true
				await _render()
				var control_pixels := _count_pixels()
				mesh.custom_aabb = AABB()
				meshes[String(mesh.name)] = {
					"union_pixels": union_pixels,
					"control_pixels": control_pixels,
					"status": _pixel_status(union_pixels, control_pixels),
				}
			_render_results.append({
				"profile": profile["name"],
				"stress": stress["name"],
				"transform": _transform_to_array(stress["transform"]),
				"meshes": meshes,
			})
		_model.transform = Transform3D.IDENTITY
	_set_all_visible(true)
	for mesh: MeshInstance3D in _meshes:
		mesh.custom_aabb = _saved_custom_bounds.get(mesh, AABB())


func _pixel_status(union_pixels: int, control_pixels: int) -> String:
	if control_pixels <= 0:
		return "control_zero"
	return "equivalent" if union_pixels == control_pixels else "mismatch"


func _setup_viewport() -> void:
	_viewport = SubViewport.new()
	_viewport.size = CAPTURE_SIZE
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_model.reparent(_viewport)
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_COLOR
	_environment.background_color = BACKGROUND
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color("#aab4be")
	_environment.ambient_light_energy = 0.55
	var world_environment := WorldEnvironment.new()
	world_environment.environment = _environment
	_viewport.add_child(world_environment)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30.0, -25.0, 0.0)
	key.light_energy = 1.7
	_viewport.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-5.0, 155.0, 0.0)
	fill.light_energy = 0.75
	_viewport.add_child(fill)
	_full_camera = Camera3D.new()
	_full_camera.fov = 38.0
	_full_camera.near = 0.03
	_full_camera.far = 40.0
	_viewport.add_child(_full_camera)
	_close_camera = Camera3D.new()
	_close_camera.fov = 28.0
	_close_camera.near = 0.01
	_close_camera.far = 10.0
	_viewport.add_child(_close_camera)


func _update_cameras() -> void:
	var head_index := _skeleton.find_bone("head")
	var head_world := _skeleton.global_transform * _skeleton.get_bone_global_pose(head_index).origin
	var scale := _model.transform.basis.get_scale().x
	var body_target := Vector3(head_world.x, head_world.y * 0.48, head_world.z)
	_full_camera.look_at_from_position(
		body_target + Vector3(0.0, 0.22 * scale, 3.6 * scale), body_target, Vector3.UP)
	var close_target := head_world + Vector3(0.0, 0.035 * scale, 0.0)
	_close_camera.look_at_from_position(
		close_target + Vector3(0.0, 0.02 * scale, 0.52 * scale), close_target, Vector3.UP)


func _set_all_visible(visible: bool) -> void:
	for mesh: MeshInstance3D in _meshes:
		mesh.visible = visible


func _count_pixels() -> int:
	var image := _viewport.get_texture().get_image()
	var count := 0
	for y: int in range(0, image.get_height(), COUNT_STEP):
		for x: int in range(0, image.get_width(), COUNT_STEP):
			var color := image.get_pixel(x, y)
			if maxf(color.r, maxf(color.g, color.b)) > 0.02:
				count += 1
	return count


func _render() -> void:
	for _frame: int in 4:
		await process_frame


func _restore_bounds() -> void:
	for mesh: MeshInstance3D in _meshes:
		mesh.custom_aabb = _saved_custom_bounds.get(mesh, AABB())


func _outside_distance(bounds: AABB, point: Vector3) -> float:
	var minimum := bounds.position
	var maximum := bounds.position + bounds.size
	return point.distance_to(point.clamp(minimum, maximum))


func _transform_to_array(transform: Transform3D) -> Array:
	var basis := transform.basis
	return [
		[basis.x.x, basis.x.y, basis.x.z],
		[basis.y.x, basis.y.y, basis.y.z],
		[basis.z.x, basis.z.y, basis.z.z],
		[transform.origin.x, transform.origin.y, transform.origin.z],
	]


func _build_report(cpu_passed: bool) -> Dictionary:
	var render_status := "skipped_headless"
	if not _headless:
		render_status = "run" if RenderingServer.get_current_rendering_method() == "forward_plus" else "skipped_not_forward_plus"
	return {
		"schema_version": 1,
		"tool": "check_joint_envelope",
		"cpu_verification": {
			"status": "pass" if cpu_passed else "fail",
			"coordinate_frame": "MeshInstance-local morphed bind vertices; bone_global_pose * bind_pose union.",
			"all_surfaces": _cpu_results[0]["all_surfaces"] if not _cpu_results.is_empty() else false,
			"all_vertices": _cpu_results[0]["all_vertices"] if not _cpu_results.is_empty() else false,
			"surface_count": _cpu_results[0]["surface_count"] if not _cpu_results.is_empty() else 0,
			"vertices": _cpu_results[0]["vertices"] if not _cpu_results.is_empty() else 0,
			"profiles": _cpu_results,
			"note": "This is numeric containment of actual CPU-skinned vertices; it is not a rendered validation.",
		},
		"rendered_coordinate_stress": {
			"status": render_status,
			"results": _render_results,
			"note": "Separate Forward+ check of custom_aabb under world translation/rotation/scale; not a substitute for CPU containment.",
		},
		"failures": _failures,
		"note": "Diagnostic only; no runtime or production bound adoption.",
	}


func _emit(report: Dictionary) -> bool:
	var text := JSON.stringify(report, "\t")
	var out_path := String(_options["out"])
	if out_path.is_empty():
		print(text)
	else:
		var directory := out_path.get_base_dir()
		if not directory.is_empty():
			DirAccess.make_dir_recursive_absolute(directory)
		var file := FileAccess.open(out_path, FileAccess.WRITE)
		if file == null:
			_fatal("cannot write " + out_path)
			return false
		file.store_string(text)
		file.close()
	var render_count: int = report["rendered_coordinate_stress"]["results"].size()
	print("JOINT_ENVELOPE cpu=%s surfaces=%s vertices=%s render=%s render_results=%s" % [
		report["cpu_verification"]["status"],
		report["cpu_verification"]["surface_count"],
		report["cpu_verification"]["vertices"],
		report["rendered_coordinate_stress"]["status"], render_count])
	for result: Dictionary in report["cpu_verification"]["profiles"]:
		print("JOINT_ENVELOPE profile=%s outside=%s max_out=%s build_ms=%.2f update_avg_ms=%.4f" % [
			result["profile"], result["containment"]["outside"],
			result["containment"]["max_outside_m"], result["build_ms"],
			result["timing"]["update"]["average_ms"]])
	return _failures.is_empty()
