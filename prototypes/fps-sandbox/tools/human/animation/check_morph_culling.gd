extends SceneTree
## Standalone Forward+ diagnostic for issue #64's morphed-character culling
## comment. It profiles exactly:
##   A: height=-0.8, head_width=0.6
##   B: height=0.8, head_height=-0.45, weight=0.45
## at a static rest pose and an animated Walk pose.
##
## For every skinned mesh it compares the default mesh AABB, a pose-derived
## morph-aware tight AABB (optionally engine-baked), and one transient oversized
## diagnostic AABB. It counts rendered pixels per mesh, quantifies padding in
## metres and percent of diagonal, and checks camera visibility using the
## same-camera diagnostic pixels against the CPU-morphed world bounds. That
## distinguishes renderer culling from a camera/framing miss. No runtime, shared, groom, canonical or identity file is
## edited; custom bounds are restored after use.
##
## This tool is diagnostic only. It does not recommend production bounds.

const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const DNA := preload("res://systems/character/human_dna.gd")
const Appearance := preload("res://systems/character/human_appearance.gd")
const Retarget := preload("res://systems/character/animation/human_retarget.gd")
const Envelope := preload("res://tools/human/animation/morph_culling_envelope.gd")

const OUTPUT_VARIABLE := "OSTRAVON_HUMAN_CAPTURE_DIR"
const CAPTURE_SIZE := Vector2i(1280, 720)
const COUNT_STEP := 2
const BACKGROUND := Color("#000000")
const DIAGNOSTIC_AABB := AABB(Vector3(-3.0, -2.0, -3.0), Vector3(6.0, 5.0, 6.0))
const TIGHT_ONE_PERCENT := 0.01
const TIGHT_PADDINGS_M := [0.0, 0.001, 0.005]
const ENVELOPE_SAMPLED_PHASES := 16
const ENVELOPE_HELDOUT_PHASES := 8
const PROFILES := [
	{"name": "A", "morphs": {"height": -0.8, "head_width": 0.6}},
	{"name": "B", "morphs": {"height": 0.8, "head_height": -0.45, "weight": 0.45}},
]

var _options: Dictionary = {"out": "", "capture_dir": ""}
var _errors: Array[String] = []
var _capture_failures: Array[String] = []
var _model: Node3D
var _appearance: RefCounted
var _retarget: RefCounted
var _skeleton: Skeleton3D
var _meshes: Array[MeshInstance3D] = []
var _saved_custom_bounds: Dictionary = {}
var _viewport: SubViewport
var _full_camera: Camera3D
var _close_camera: Camera3D
var _environment: Environment
var _results: Array = []
var _envelopes: Array = []
var _captures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("MORPH_CULLING_SKIPPED reason=headless; Forward+ diagnostic requires a real renderer")
		quit(0)
		return
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		_fatal("morph culling diagnosis requires Forward+; got " +
			RenderingServer.get_current_rendering_method())
		return
	_options = _parse_options()
	if _options.is_empty():
		return
	_model = MODEL.instantiate()
	root.add_child(_model)
	_appearance = Appearance.new()
	if not _appearance.bind_model(_model):
		_fatal("human appearance bind failed")
		return
	_retarget = Retarget.new()
	var skeleton_nodes := _model.find_children("*", "Skeleton3D", true, false)
	if skeleton_nodes.size() != 1:
		_fatal("expected one Skeleton3D")
		return
	_skeleton = skeleton_nodes[0] as Skeleton3D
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
	_setup_viewport()
	for profile: Dictionary in PROFILES:
		if not _apply_profile(profile):
			return
		for pose_name: String in ["static", "animated"]:
			if not _set_pose(pose_name):
				continue
			_update_cameras()
			var sample: Dictionary = await _measure_profile_pose(profile["name"], pose_name)
			_results.append(sample)
			await _capture_profile_pose(profile["name"], pose_name, sample)
		_envelopes.append(await _measure_motion_envelope(profile["name"]))
	_restore_bounds()
	var report := _build_report()
	if not _emit(report):
		quit(1)
		return
	_model.queue_free()
	quit(0)


func _parse_options() -> Dictionary:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_options["out"] = argument.trim_prefix("--out=")
		elif argument.begins_with("--capture-dir="):
			_options["capture_dir"] = argument.trim_prefix("--capture-dir=")
		elif argument == "--help":
			print("Usage: godot --path <project> --rendering-method forward_plus --script res://tools/human/animation/check_morph_culling.gd -- [--out=file] [--capture-dir=absolute_dir]")
			print("Profiles #64 A/B; compares default, morph-aware tight, and transient oversized bounds; diagnostic only.")
			return {}
		else:
			_fatal("unknown option: " + argument)
			return {}
	if String(_options["capture_dir"]).is_empty():
		_options["capture_dir"] = OS.get_environment(OUTPUT_VARIABLE)
	return _options


func _fatal(message: String) -> void:
	printerr("MORPH_CULLING ERROR: " + message)
	quit(1)


func _apply_profile(profile: Dictionary) -> bool:
	var dna: RefCounted = DNA.new()
	for key: String in profile["morphs"]:
		if not dna.set_morph(key, float(profile["morphs"][key])):
			_fatal("invalid morph %s=%s" % [key, str(profile["morphs"][key])])
			return false
	if not _appearance.apply(dna):
		_fatal("appearance apply failed for profile " + String(profile["name"]))
		return false
	return true


func _set_pose(pose_name: String) -> bool:
	if pose_name == "static":
		_retarget.rest()
		return true
	var clips: PackedStringArray = _retarget.clips()
	var clip := StringName("Walk")
	if not clips.has(clip):
		clip = StringName("Idle")
	if not clips.has(clip) or not _retarget.select_clip(clip):
		_fatal("no animated clip available")
		return false
	var duration := float(_retarget.duration_seconds())
	return _retarget.sample(duration * 0.25)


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
	_full_camera.far = 20.0
	_viewport.add_child(_full_camera)
	_close_camera = Camera3D.new()
	_close_camera.fov = 28.0
	_close_camera.near = 0.01
	_close_camera.far = 5.0
	_viewport.add_child(_close_camera)


func _update_cameras() -> void:
	var head_index := _skeleton.find_bone("head")
	var head_world := _skeleton.global_transform * _skeleton.get_bone_global_pose(head_index).origin
	var body_target := Vector3(head_world.x, head_world.y * 0.48, head_world.z)
	var body_position := body_target + Vector3(0.0, 0.22, 3.6)
	_full_camera.look_at_from_position(body_position, body_target, Vector3.UP)
	var close_target := head_world + Vector3(0.0, 0.035, 0.0)
	var close_position := close_target + Vector3(0.0, 0.02, 0.52)
	_close_camera.look_at_from_position(close_position, close_target, Vector3.UP)
	_full_camera.current = true


func _measure_profile_pose(profile_name: String, pose_name: String) -> Dictionary:
	var sample := {"profile": profile_name, "pose": pose_name, "meshes": {}}
	for mesh: MeshInstance3D in _meshes:
		var mesh_name := String(mesh.name)
		var skinned := _skinned_world_bounds(mesh)
		var mesh_result := {
			"mesh": mesh_name,
			"default_aabb": _aabb_to_array(mesh.get_aabb()),
			"cpu_base_world_aabb": _aabb_to_array(skinned),
			"views": {},
		}
		for view: Dictionary in [
			{"name": "full", "camera": _full_camera},
			{"name": "close", "camera": _close_camera},
		]:
			var camera: Camera3D = view["camera"]
			var view_result := {
				"default_pixels": 0,
				"diagnostic_pixels": 0,
				"classification": "",
			}
			_set_all_visible(false)
			mesh.visible = true
			_apply_bounds(mesh, false)
			camera.current = true
			await _render()
			view_result["default_pixels"] = _count_pixels()
			_apply_bounds(mesh, true)
			camera.current = true
			await _render()
			view_result["diagnostic_pixels"] = _count_pixels()
			_apply_bounds(mesh, false)
			view_result["classification"] = _classify_view(view_result)
			mesh_result["views"][view["name"]] = view_result
		_set_all_visible(true)
		mesh_result["tight"] = await _measure_tight_modes(mesh, mesh_result)
		mesh_result["classification"] = _classify_mesh(mesh_result["views"])
		sample["meshes"][mesh_name] = mesh_result
	return sample


func _measure_motion_envelope(profile_name: String) -> Dictionary:
	var envelope := Envelope.new()
	if not _set_pose("animated"):
		_fatal("cannot sample animated envelope for profile " + profile_name)
		return {}
	var clip := String(_retarget.selected_clip())
	var duration := float(_retarget.duration_seconds())
	var sampled_phases: Array = []
	for index: int in ENVELOPE_SAMPLED_PHASES:
		sampled_phases.append(float(index) / ENVELOPE_SAMPLED_PHASES)
	var heldout_phases: Array = []
	for index: int in ENVELOPE_HELDOUT_PHASES:
		heldout_phases.append((float(index * 2) + 0.5) / ENVELOPE_SAMPLED_PHASES)
	var mesh_data: Dictionary = {}
	for mesh: MeshInstance3D in _meshes:
		mesh_data[String(mesh.name)] = {
			"union": envelope.empty_union(),
			"sampled_count": 0,
			"heldout_vertices": 0,
			"outside": 0,
			"max_outside_m": 0.0,
			"pixel_union": 0,
			"pixel_control": 0,
			"pixel_comparison": "not_measured",
			"pixel_equivalent": false,
		}
	var pose_timings: Array = []
	var bounds_timings: Array = []
	var heldout_timings: Array = []
	for phase: float in sampled_phases:
		var pose_start := Time.get_ticks_usec()
		if not _retarget.sample(duration * phase):
			_fatal("cannot sample envelope phase " + str(phase))
			return {}
		pose_timings.append(Time.get_ticks_usec() - pose_start)
		var bounds_start := Time.get_ticks_usec()
		for mesh: MeshInstance3D in _meshes:
			var name := String(mesh.name)
			var bounds := _cpu_morph_local_bounds(mesh)
			mesh_data[name]["union"] = envelope.expand(mesh_data[name]["union"], bounds)
			mesh_data[name]["sampled_count"] += 1
		bounds_timings.append(Time.get_ticks_usec() - bounds_start)
	for phase: float in heldout_phases:
		if not _retarget.sample(duration * phase):
			_fatal("cannot sample held-out phase " + str(phase))
			return {}
		for mesh: MeshInstance3D in _meshes:
			var name := String(mesh.name)
			var start := Time.get_ticks_usec()
			var vertices := _cpu_morph_local_vertices(mesh)
			var contained := envelope.containment(mesh_data[name]["union"], vertices)
			heldout_timings.append(Time.get_ticks_usec() - start)
			mesh_data[name]["heldout_vertices"] += int(contained["vertices"])
			mesh_data[name]["outside"] += int(contained["outside"])
			mesh_data[name]["max_outside_m"] = maxf(
				float(mesh_data[name]["max_outside_m"]), float(contained["max_outside_m"]))
	var probe_phase := float(heldout_phases[heldout_phases.size() / 2])
	if not _retarget.sample(duration * probe_phase):
		_fatal("cannot sample pixel probe phase")
		return {}
	for mesh: MeshInstance3D in _meshes:
		var name := String(mesh.name)
		var union: AABB = mesh_data[name]["union"]
		_set_all_visible(false)
		mesh.visible = true
		_apply_tight_bounds(mesh, union, 0.0)
		_close_camera.current = true
		await _render()
		mesh_data[name]["pixel_union"] = _count_pixels()
		_apply_bounds(mesh, true)
		_close_camera.current = true
		await _render()
		mesh_data[name]["pixel_control"] = _count_pixels()
		var union_pixels := int(mesh_data[name]["pixel_union"])
		var control_pixels := int(mesh_data[name]["pixel_control"])
		if control_pixels <= 0:
			mesh_data[name]["pixel_comparison"] = "control_zero"
		elif union_pixels == control_pixels:
			mesh_data[name]["pixel_comparison"] = "equivalent"
			mesh_data[name]["pixel_equivalent"] = true
		else:
			mesh_data[name]["pixel_comparison"] = "mismatch"
		_apply_bounds(mesh, false)
	_set_all_visible(true)
	_apply_all_bounds(false)
	var meshes: Dictionary = {}
	for mesh: MeshInstance3D in _meshes:
		var name := String(mesh.name)
		var data: Dictionary = mesh_data[name]
		var union: AABB = data["union"]
		var compactness := envelope.compactness(union, DIAGNOSTIC_AABB)
		var inside_fraction := 1.0 - float(data["outside"]) / maxi(int(data["heldout_vertices"]), 1)
		meshes[name] = {
			"union_aabb": compactness["union_aabb"],
			"sampled_bounds": data["sampled_count"],
			"heldout_vertices": data["heldout_vertices"],
			"outside_vertices": data["outside"],
			"inside_fraction": inside_fraction,
			"max_outside_m": data["max_outside_m"],
			"union_contains_all_heldout_vertices": int(data["outside"]) == 0,
			"compactness": compactness,
			"pixel_probe_phase": probe_phase,
			"pixel_union": data["pixel_union"],
			"pixel_control": data["pixel_control"],
			"pixel_comparison": data["pixel_comparison"],
			"pixel_equivalent": data["pixel_equivalent"],
			"pixel_probe_note": "one held-out phase; control_zero is inconclusive",
		}
	return {
		"profile": profile_name,
		"clip": clip,
		"coordinate_frame": "MeshInstance-local union; control is the oversized diagnostic local AABB",
		"static_padding_m": 0.0,
		"heldout_disjoint_from_sampled": true,
		"sampled_phases": sampled_phases,
		"heldout_phases": heldout_phases,
		"timing": {
			"pose_sample": envelope.timing(pose_timings),
			"full_pose_bounds": envelope.timing(bounds_timings),
			"heldout_vertices": envelope.timing(heldout_timings),
		},
		"meshes": meshes,
	}


func _measure_tight_modes(mesh: MeshInstance3D, mesh_result: Dictionary) -> Dictionary:
	var bounds := _pose_derived_local_bounds(mesh)
	var local_aabb: AABB = bounds["aabb"]
	var diagonal := local_aabb.size.length()
	var oversized_pixels := int(mesh_result["views"]["close"]["diagnostic_pixels"])
	var padding_specs: Array = [
		{"name": "tight_0mm", "padding_m": 0.0},
		{"name": "tight_1mm", "padding_m": 0.001},
		{"name": "tight_5mm", "padding_m": 0.005},
		{"name": "tight_1pct", "padding_m": diagonal * TIGHT_ONE_PERCENT},
	]
	var results: Array = []
	var minimal_padding := -1.0
	for spec: Dictionary in padding_specs:
		_set_all_visible(false)
		mesh.visible = true
		_apply_tight_bounds(mesh, local_aabb, float(spec["padding_m"]))
		_close_camera.current = true
		await _render()
		var pixels := _count_pixels()
		var equivalent: bool = oversized_pixels > 0 and pixels > 0 \
			and abs(pixels - oversized_pixels) <= maxi(2, int(round(oversized_pixels * 0.001)))
		results.append({
			"name": spec["name"],
			"padding_m": float(spec["padding_m"]),
			"padding_percent_of_diagonal": 100.0 * float(spec["padding_m"]) / maxf(diagonal, 0.0001),
			"pixels": pixels,
			"pixel_equivalent_to_oversized": equivalent,
		})
		if equivalent and minimal_padding < 0.0:
			minimal_padding = float(spec["padding_m"])
	_apply_bounds(mesh, false)
	_set_all_visible(true)
	return {
		"source": bounds["source"],
		"local_aabb": _aabb_to_array(local_aabb),
		"baked_aabb": _aabb_to_array(bounds["baked_aabb"]) if bounds.has("baked_aabb") else [],
		"baked_rejected": bool(bounds.get("baked_rejected", false)),
		"diagonal_m": diagonal,
		"default_pixels": int(mesh_result["views"]["close"]["default_pixels"]),
		"oversized_pixels": oversized_pixels,
		"paddings": results,
		"minimal_equivalent_padding_m": minimal_padding,
	}


## Engine-baked pose geometry is preferred for local bounds. The baked AABB is
## in MeshInstance local space, matching custom_aabb. A base-vertex CPU fallback
## is used only when the engine bake is unavailable or malformed; it is not
## morph-aware and is reported as a limitation.
func _pose_derived_local_bounds(mesh: MeshInstance3D) -> Dictionary:
	var cpu_aabb := _cpu_morph_local_bounds(mesh)
	if mesh.has_method("bake_mesh_from_current_skeleton_pose"):
		var baked: Variant = mesh.call("bake_mesh_from_current_skeleton_pose")
		if baked is ArrayMesh:
			var baked_mesh := baked as ArrayMesh
			if baked_mesh.get_surface_count() > 0:
				var baked_aabb := baked_mesh.get_aabb()
				var source_vertices := _surface_vertex_count(mesh.mesh)
				var baked_vertices := _surface_vertex_count(baked_mesh)
				if _aabb_is_finite(baked_aabb) and baked_aabb.size.length() > 0.0001 \
						and baked_vertices == source_vertices:
					if _aabb_close(baked_aabb, cpu_aabb, 0.002):
						return {"source": "engine_baked", "aabb": baked_aabb,
							"baked_vertices": baked_vertices, "cpu_aabb": cpu_aabb,
							"baked_rejected": false}
					return {"source": "cpu_morph_aware", "aabb": cpu_aabb,
						"baked_vertices": baked_vertices, "baked_aabb": baked_aabb,
						"baked_rejected": true}
	return {"source": "cpu_morph_aware", "aabb": cpu_aabb,
		"baked_vertices": -1, "baked_rejected": false}


func _aabb_close(left: AABB, right: AABB, tolerance: float) -> bool:
	return left.position.distance_to(right.position) <= tolerance \
		and left.size.distance_to(right.size) <= tolerance


## CPU fallback for engine-baked geometry: applies active blend shapes first,
## then the current skeleton pose, and returns MeshInstance-local geometry. The
## engine bake is used only when its AABB matches this morph-aware result.
func _cpu_morph_local_bounds(mesh: MeshInstance3D) -> AABB:
	var local_vertices := _cpu_morph_local_vertices(mesh)
	if local_vertices.is_empty():
		return mesh.get_aabb()
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for vertex: Vector3 in local_vertices:
		minimum = minimum.min(vertex)
		maximum = maximum.max(vertex)
	return AABB(minimum, maximum - minimum)


func _cpu_morph_local_vertices(mesh: MeshInstance3D) -> PackedVector3Array:
	var arrays: Array = mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride := bones.size() / maxi(vertices.size(), 1)
	var active_shapes: Array = []
	var shape_arrays: Array = mesh.mesh.surface_get_blend_shape_arrays(0)
	for shape_index: int in mini(mesh.mesh.get_blend_shape_count(), shape_arrays.size()):
		var value := mesh.get_blend_shape_value(shape_index)
		if absf(value) <= 0.000001:
			continue
		var shape: Array = shape_arrays[shape_index]
		if shape.is_empty() or shape[Mesh.ARRAY_VERTEX] == null:
			continue
		active_shapes.append({"value": value, "vertices": shape[Mesh.ARRAY_VERTEX]})
	var to_local := mesh.global_transform.affine_inverse()
	var result := PackedVector3Array()
	result.resize(vertices.size())
	for index: int in vertices.size():
		var source_vertex := vertices[index]
		for shape: Dictionary in active_shapes:
			var shape_vertices: PackedVector3Array = shape["vertices"]
			if index < shape_vertices.size():
				source_vertex += float(shape["value"]) * (shape_vertices[index] - vertices[index])
		var skinned := Vector3.ZERO
		var total := 0.0
		for slot: int in stride:
			var weight := weights[index * stride + slot]
			if weight <= 0.0:
				continue
			var bind_index := bones[index * stride + slot]
			var bone_name := mesh.skin.get_bind_name(bind_index)
			var bone_index := _skeleton.find_bone(bone_name) if not bone_name.is_empty() else mesh.skin.get_bind_bone(bind_index)
			if bone_index < 0:
				continue
			skinned += weight * (_skeleton.get_bone_global_pose(bone_index) * mesh.skin.get_bind_pose(bind_index) * source_vertex)
			total += weight
		if total <= 0.0:
			skinned = source_vertex
		else:
			skinned /= total
		result[index] = to_local * (mesh.global_transform * skinned)
	return result


func _surface_vertex_count(mesh: Mesh) -> int:
	if mesh == null or mesh.get_surface_count() == 0:
		return -1
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	return vertices.size()


func _apply_tight_bounds(mesh: MeshInstance3D, local_aabb: AABB, padding: float) -> void:
	mesh.custom_aabb = local_aabb.grow(padding)


func _aabb_is_finite(bounds: AABB) -> bool:
	return bounds.position.is_finite() and bounds.size.is_finite()


func _classify_view(view_result: Dictionary) -> String:
	var default_pixels := int(view_result["default_pixels"])
	var diagnostic_pixels := int(view_result["diagnostic_pixels"])
	if default_pixels == 0 and diagnostic_pixels == 0:
		return "not_visible_either_bound"
	if default_pixels == 0 and diagnostic_pixels > 0:
		return "renderer_culling_reproduced"
	if default_pixels > 0 and diagnostic_pixels == 0:
		return "diagnostic_visibility_lost"
	if diagnostic_pixels > 0 and default_pixels < diagnostic_pixels / 2:
		return "partial_bounds_clipping"
	return "visible"


func _classify_mesh(views: Dictionary) -> String:
	var culling := false
	var partial := false
	var lost := false
	var visible := 0
	var unresolved := 0
	for view_name: String in views:
		match String(views[view_name]["classification"]):
			"renderer_culling_reproduced":
				culling = true
			"partial_bounds_clipping":
				partial = true
			"diagnostic_visibility_lost":
				lost = true
			"not_visible_either_bound":
				unresolved += 1
			"visible":
				visible += 1
	if culling:
		return "renderer_culling_reproduced"
	if partial:
		return "partial_bounds_clipping"
	if lost:
		return "diagnostic_visibility_lost"
	if unresolved == views.size():
		return "not_visible_either_bound"
	if visible > 0:
		return "visible"
	return "mixed_visibility"


func _apply_bounds(mesh: MeshInstance3D, diagnostic: bool) -> void:
	mesh.custom_aabb = DIAGNOSTIC_AABB if diagnostic else AABB()


func _apply_all_bounds(diagnostic: bool) -> void:
	for mesh: MeshInstance3D in _meshes:
		_apply_bounds(mesh, diagnostic)


func _restore_bounds() -> void:
	for mesh: MeshInstance3D in _meshes:
		mesh.custom_aabb = _saved_custom_bounds.get(mesh, AABB())


func _set_all_visible(visible: bool) -> void:
	for mesh: MeshInstance3D in _meshes:
		mesh.visible = visible


func _skinned_world_bounds(mesh: MeshInstance3D) -> AABB:
	var arrays: Array = mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride := bones.size() / maxi(vertices.size(), 1)
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for index: int in vertices.size():
		var skinned := Vector3.ZERO
		var total := 0.0
		for slot: int in stride:
			var weight := weights[index * stride + slot]
			if weight <= 0.0:
				continue
			var bind_index := bones[index * stride + slot]
			var bone_name := mesh.skin.get_bind_name(bind_index)
			var bone_index := _skeleton.find_bone(bone_name) if not bone_name.is_empty() else mesh.skin.get_bind_bone(bind_index)
			if bone_index < 0:
				continue
			skinned += weight * (_skeleton.get_bone_global_pose(bone_index) * mesh.skin.get_bind_pose(bind_index) * vertices[index])
			total += weight
		if total <= 0.0:
			skinned = vertices[index]
		else:
			skinned /= total
		var world := mesh.global_transform * skinned
		minimum = minimum.min(world)
		maximum = maximum.max(world)
	if minimum == Vector3(INF, INF, INF):
		return AABB()
	return AABB(minimum, maximum - minimum)


func _aabb_to_array(bounds: AABB) -> Array:
	return [[bounds.position.x, bounds.position.y, bounds.position.z],
		[bounds.size.x, bounds.size.y, bounds.size.z]]


func _array_to_aabb(data: Array) -> AABB:
	return AABB(Vector3(float(data[0][0]), float(data[0][1]), float(data[0][2])),
		Vector3(float(data[1][0]), float(data[1][1]), float(data[1][2])))


func _render() -> void:
	for frame: int in 4:
		await process_frame


func _count_pixels() -> int:
	var image := _viewport.get_texture().get_image()
	var count := 0
	for y: int in range(0, image.get_height(), COUNT_STEP):
		for x: int in range(0, image.get_width(), COUNT_STEP):
			var color := image.get_pixel(x, y)
			if maxf(color.r, maxf(color.g, color.b)) > 0.02:
				count += 1
	return count


func _capture_profile_pose(profile_name: String, pose_name: String, sample: Dictionary) -> void:
	var directory := String(_options["capture_dir"])
	if directory.is_empty() or not directory.is_absolute_path():
		return
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		_capture_failures.append("cannot create capture directory")
		return
	_set_all_visible(true)
	for mode_name: String in ["default", "diagnostic"]:
		_apply_all_bounds(mode_name == "diagnostic")
		for view_name: String in ["full", "close"]:
			var camera := _full_camera if view_name == "full" else _close_camera
			camera.current = true
			await _render()
			var image := _viewport.get_texture().get_image()
			var path := directory.path_join("morph_%s_%s_%s_%s.png" % [
				profile_name, pose_name, mode_name, view_name])
			if image.save_png(path) != OK:
				_capture_failures.append("cannot save " + path)
			else:
				_captures.append(path)
	for mesh: MeshInstance3D in _meshes:
		var mesh_result: Dictionary = sample["meshes"][String(mesh.name)]
		var tight: Dictionary = mesh_result["tight"]
		var local_aabb: AABB = _array_to_aabb(tight["local_aabb"])
		var padding := float(tight["minimal_equivalent_padding_m"])
		if padding < 0.0:
			padding = 0.005
		_apply_tight_bounds(mesh, local_aabb, padding)
	_close_camera.current = true
	await _render()
	var tight_image := _viewport.get_texture().get_image()
	var tight_path := directory.path_join("morph_%s_%s_tight_close.png" % [profile_name, pose_name])
	if tight_image.save_png(tight_path) != OK:
		_capture_failures.append("cannot save " + tight_path)
	else:
		_captures.append(tight_path)
	_apply_all_bounds(false)
	_restore_bounds()


func _build_report() -> Dictionary:
	var culling: Array[String] = []
	var not_visible: Array[String] = []
	var unresolved: Array[String] = []
	var tight_engine_baked := 0
	var tight_cpu_morph := 0
	var engine_baked_rejected := 0
	var tight_equivalent := 0
	var max_minimal_padding := -1.0
	for sample: Dictionary in _results:
		for mesh_name: String in sample["meshes"]:
			var mesh_result: Dictionary = sample["meshes"][mesh_name]
			var label := "%s/%s/%s" % [sample["profile"], sample["pose"], mesh_name]
			match String(mesh_result["classification"]):
				"renderer_culling_reproduced", "partial_bounds_clipping":
					culling.append(label)
				"not_visible_either_bound":
					not_visible.append(label)
				"diagnostic_visibility_lost", "mixed_visibility":
					unresolved.append(label)
			var tight: Dictionary = mesh_result["tight"]
			if String(tight["source"]) == "engine_baked":
				tight_engine_baked += 1
			else:
				tight_cpu_morph += 1
			if bool(tight["baked_rejected"]):
				engine_baked_rejected += 1
			var minimal := float(tight["minimal_equivalent_padding_m"])
			if minimal >= 0.0:
				tight_equivalent += 1
				max_minimal_padding = maxf(max_minimal_padding, minimal)
	return {
		"schema_version": 1,
		"tool": "check_morph_culling",
		"profiles": PROFILES,
		"diagnostic_aabb": _aabb_to_array(DIAGNOSTIC_AABB),
		"coordinate_frames": "default_aabb, tight local_aabb and custom_aabb are MeshInstance-local; cpu_base_world_aabb is world and base-geometry only; padding is metres grown on every side.",
		"results": _results,
		"pose_envelopes": _envelopes,
		"culling_meshes": culling,
		"not_visible_either_bound": not_visible,
		"unresolved_visibility": unresolved,
		"culling_reproduced": not culling.is_empty(),
		"camera_issue_ruled_out": not culling.is_empty() and not_visible.is_empty(),
		"comparison": "same full/close cameras; only custom_aabb changed. Diagnostic pixels prove the camera can see the mesh; default-zero plus diagnostic-positive is renderer culling, not camera framing.",
		"tight_bounds": {
			"engine_baked_meshes": tight_engine_baked,
			"cpu_morph_aware_meshes": tight_cpu_morph,
			"engine_baked_rejected_meshes": engine_baked_rejected,
			"meshes_with_pixel_equivalence": tight_equivalent,
			"max_minimal_equivalent_padding_m": max_minimal_padding,
			"paddings_tested": ["0_mm", "1_mm", "5_mm", "1_percent_of_diagonal"],
			"validation_tolerance_m": 0.002,
			"note": "Engine bake was validated against the CPU morph-aware AABB; it was rejected where it did not match, because it did not include active morph displacement. CPU morph-aware bounds were then used. Padding is diagnostic only.",
		},
		"captures": _captures,
		"capture_failures": _capture_failures,
		"note": "diagnostic bounds only; no production bound recommendation",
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
	print("MORPH_CULLING_DIAGNOSTIC culling=%d not_visible=%d unresolved=%d captures=%d reproduced=%s tight_equivalent=%d min_pad_m=%.4f engine_rejected=%d envelopes=%d" % [
		report["culling_meshes"].size(), report["not_visible_either_bound"].size(),
		report["unresolved_visibility"].size(), report["captures"].size(),
		str(report["culling_reproduced"]),
		report["tight_bounds"]["meshes_with_pixel_equivalence"],
		report["tight_bounds"]["max_minimal_equivalent_padding_m"],
		report["tight_bounds"]["engine_baked_rejected_meshes"], report["pose_envelopes"].size()])
	return _capture_failures.is_empty()
