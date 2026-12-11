extends SceneTree
## Standalone, noncanonical Brow Raise feasibility prototype.
##
## Part 1 preserves the original brow-only experiment: a duplicate HumanBrows
## mesh moves while the canonical body stays still, which is the negative
## reference.
##
## Part 2 duplicates the neutral canonical body surface and the brows, then
## applies one smooth spatial displacement field to both. The body skin around
## the brow/forehead region moves with the brows while the canonical skin,
## skin resources, skeleton and materials remain untouched.
##
## This is not an artistic validation, not a canonical facial rig, and not a
## lab integration. Neutral V8 only: the in-memory duplicate intentionally
## carries no identity morphs. The canonical GLB, manifest, DNA, appearance,
## pose frame and lab are never edited.
##
## Run:
##   godot --headless --path prototypes/fps-sandbox \
##     --script res://tools/human/animation/check_brow_raise_prototype.gd \
##     -- --out="%TEMP%/brow_raise.json"
##
## With a real renderer and an absolute capture directory, add:
##   --capture-dir="%TEMP%/brow-raise-captures"

const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const BODY_PART := "HumanBody"
const BROW_PART := "HumanBrows"
const CAPTURE_SIZE := Vector2i(1280, 720)
const CAPTURE_FOV := 28.0
const CAPTURE_DISTANCE_M := 0.52
const NEUTRAL_EPSILON_M := 0.000001
const RAISE_MIN_M := 0.001
const RAISE_MAX_M := 0.006
const ATTACHMENT_TOLERANCE_M := 0.001
const METRIC_SCOPE := "standalone noncanonical brow-raise feasibility; neutral V8; deterministic experimental field; no identity, canonical, lab or artistic-validation claim"

var _options: Dictionary = {"out": "", "capture_dir": ""}
var _checks: Array = []
var _failures: Array = []
var _capture_failures: Array = []
var _help_requested := false
var _model: Node3D
var _skeleton: Skeleton3D
var _body: MeshInstance3D
var _brows: MeshInstance3D
var _brow_only_overlay: MeshInstance3D
var _attached_brow_overlay: MeshInstance3D
var _body_overlay: MeshInstance3D
var _body_base_arrays: Array = []
var _body_base_vertices: PackedVector3Array = []
var _brow_base_arrays: Array = []
var _brow_base_vertices: PackedVector3Array = []
var _body_attached_deltas: PackedVector3Array = []
var _brow_only_deltas: PackedVector3Array = []
var _attached_brow_deltas: PackedVector3Array = []
var _brow_only_body_deltas: PackedVector3Array = []
var _attached_brow_body_deltas: PackedVector3Array = []
var _brow_body_base: PackedVector3Array = []
var _body_base: PackedVector3Array = []
var _nearest_body_indices: PackedInt32Array = []
var _raise_amount := 0.0
var _measured_brow_only_displacement := 0.0
var _measured_body_displacement := 0.0
var _measured_brow_displacement := 0.0
var _brow_only_attachment_delta := 0.0
var _attached_attachment_delta := 0.0
var _field: Dictionary = {}
var _head_index := -1
var _body_visible_neutral := true
var _brow_visible_neutral := true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_options = _parse_options()
	if _options.is_empty():
		if not _help_requested:
			_printerr("BROW RAISE ERROR: invalid options")
			quit(1)
		return
	var started := Time.get_ticks_usec()
	_model = MODEL.instantiate()
	root.add_child(_model)
	var skeletons := _model.find_children("*", "Skeleton3D", true, false)
	var body_nodes := _model.find_children(BODY_PART, "MeshInstance3D", true, false)
	var brow_nodes := _model.find_children(BROW_PART, "MeshInstance3D", true, false)
	if skeletons.size() != 1 or body_nodes.size() != 1 or brow_nodes.size() != 1:
		_fail("foundation must contain one skeleton, one HumanBody and one HumanBrows")
		return
	_skeleton = skeletons[0] as Skeleton3D
	_body = body_nodes[0] as MeshInstance3D
	_brows = brow_nodes[0] as MeshInstance3D
	_head_index = _skeleton.find_bone("head")
	if _body.mesh == null or _body.skin == null or _body.mesh.get_surface_count() != 1:
		_fail("HumanBody must have one surface and a skin")
		return
	if _brows.mesh == null or _brows.skin == null or _head_index < 0:
		_fail("HumanBrows mesh/skin or head bone is missing")
		return
	_body_base_arrays = _body.mesh.surface_get_arrays(0)
	_brow_base_arrays = _brows.mesh.surface_get_arrays(0)
	_body_base_vertices = _body_base_arrays[Mesh.ARRAY_VERTEX]
	_brow_base_vertices = _brow_base_arrays[Mesh.ARRAY_VERTEX]
	if _body_base_vertices.is_empty() or _brow_base_vertices.is_empty():
		_fail("HumanBody or HumanBrows has no base vertices")
		return
	_body_visible_neutral = _body.visible
	_brow_visible_neutral = _brows.visible
	_build_brow_only_deltas()
	_build_attached_field()
	_make_overlays()
	_check_bindings()
	_check_brow_only_neutral()
	_check_attached_neutral()
	_check_attachment()
	_check_head_follow()
	if not _capture_requested():
		_capture_failures.append("headless or no absolute --capture-dir")
	elif not await _capture():
		pass
	_restore_neutral()
	var report := _build_report((Time.get_ticks_usec() - started) / 1000)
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
			print("Usage: godot --path <project> [--rendering-method forward_plus] --script res://tools/human/animation/check_brow_raise_prototype.gd -- [--out=file] [--capture-dir=absolute_dir]")
			print("Compares brow-only motion with a body+brow smooth-field prototype; neutral V8 only.")
			print("Not artistic validation; canonical resources are never edited.")
			_help_requested = true
			quit(0)
			return {}
		else:
			_printerr("BROW RAISE ERROR: unknown option: " + argument)
			return {}
	return _options


func _build_brow_only_deltas() -> void:
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for vertex: Vector3 in _brow_base_vertices:
		minimum = minimum.min(vertex)
		maximum = maximum.max(vertex)
	var brow_height := maxf(maximum.y - minimum.y, 0.0001)
	var center_x := (minimum.x + maximum.x) * 0.5
	var half_width := maxf((maximum.x - minimum.x) * 0.5, 0.0001)
	_raise_amount = clampf(brow_height * 0.34, RAISE_MIN_M, RAISE_MAX_M)
	_brow_only_deltas.resize(_brow_base_vertices.size())
	for index: int in _brow_base_vertices.size():
		var vertex := _brow_base_vertices[index]
		var side := signf(vertex.x - center_x)
		var lateral := clampf(absf(vertex.x - center_x) / half_width, 0.0, 1.0)
		var inner_weight := 1.0 - 0.38 * lateral
		var delta := Vector3(0.0, _raise_amount * inner_weight, 0.0)
		delta.x = side * _raise_amount * 0.08 * lateral
		_brow_only_deltas[index] = delta


func _build_attached_field() -> void:
	var brow_to_body := _body.global_transform.affine_inverse() * _brows.global_transform
	var body_to_brow := brow_to_body.affine_inverse()
	_brow_body_base.resize(_brow_base_vertices.size())
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for index: int in _brow_base_vertices.size():
		var point := brow_to_body * _brow_base_vertices[index]
		_brow_body_base[index] = point
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	var center := (minimum + maximum) * 0.5
	var half_width := maxf((maximum.x - minimum.x) * 0.5, 0.001)
	var half_height := maxf((maximum.y - minimum.y) * 0.5, 0.001)
	var half_depth := maxf((maximum.z - minimum.z) * 0.5, 0.004)
	var radius_x := half_width * 1.10
	var radius_y := maxf(half_height * 3.0, 0.018)
	var radius_z := maxf(half_depth * 3.0, 0.025)
	_field = {
		"center_body_space": [center.x, center.y, center.z],
		"radius_x_m": radius_x,
		"radius_y_m": radius_y,
		"radius_z_m": radius_z,
	}
	_body_base = _body_base_vertices.duplicate()
	_body_attached_deltas.resize(_body_base_vertices.size())
	_attached_brow_deltas.resize(_brow_base_vertices.size())
	_attached_brow_body_deltas.resize(_brow_base_vertices.size())
	var body_moved := 0
	for index: int in _body_base_vertices.size():
		var weight := _field_weight(_body_base_vertices[index], center, radius_x, radius_y, radius_z)
		var delta := Vector3.UP * _raise_amount * weight
		_body_attached_deltas[index] = delta
		if delta.length() >= RAISE_MIN_M:
			body_moved += 1
	var brow_moved := 0
	for index: int in _brow_base_vertices.size():
		var point := _brow_body_base[index]
		var weight := _field_weight(point, center, radius_x, radius_y, radius_z)
		var body_delta := Vector3.UP * _raise_amount * weight
		_attached_brow_body_deltas[index] = body_delta
		_attached_brow_deltas[index] = body_to_brow.basis * body_delta
		if body_delta.length() >= RAISE_MIN_M:
			brow_moved += 1
	_field["body_vertices_moved"] = body_moved
	_field["brow_vertices_moved"] = brow_moved
	_brow_only_body_deltas.resize(_brow_base_vertices.size())
	for index: int in _brow_base_vertices.size():
		_brow_only_body_deltas[index] = body_to_brow.affine_inverse().basis * _brow_only_deltas[index]


func _field_weight(point: Vector3, center: Vector3, radius_x: float,
		radius_y: float, radius_z: float) -> float:
	var normalized := Vector3(
		(point.x - center.x) / radius_x,
		(point.y - center.y) / radius_y,
		(point.z - center.z) / radius_z)
	var distance := normalized.length()
	if distance >= 1.0:
		return 0.0
	return 1.0 - distance * distance * (3.0 - 2.0 * distance)


func _make_overlays() -> void:
	_brow_only_overlay = _make_overlay("BrowOnlyOverlay", _brows)
	_attached_brow_overlay = _make_overlay("BrowForeheadOverlay", _brows)
	_body_overlay = _make_overlay("BrowForeheadBodyOverlay", _body)
	_brow_only_overlay.mesh = _build_brow_mesh(0.0, _brow_only_deltas)
	_attached_brow_overlay.mesh = _build_brow_mesh(0.0, _attached_brow_deltas)
	_body_overlay.mesh = _build_body_mesh(0.0)
	_hide_all_overlays()


func _make_overlay(overlay_name: String, source: MeshInstance3D) -> MeshInstance3D:
	var overlay := MeshInstance3D.new()
	overlay.name = overlay_name
	overlay.skin = source.skin
	overlay.skeleton = source.skeleton
	overlay.transform = source.transform
	overlay.cast_shadow = source.cast_shadow
	source.get_parent().add_child(overlay)
	overlay.visible = false
	return overlay


func _build_brow_mesh(weight: float, deltas: PackedVector3Array) -> ArrayMesh:
	var arrays: Array = _brow_base_arrays.duplicate(true)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for index: int in vertices.size():
		vertices[index] = _brow_base_vertices[index] + deltas[index] * weight
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material: Material = _brows.get_active_material(0)
	if material == null:
		material = _brows.mesh.surface_get_material(0)
	if material != null:
		mesh.surface_set_material(0, material)
	return mesh


func _build_body_mesh(weight: float) -> ArrayMesh:
	var arrays: Array = _body_base_arrays.duplicate(true)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for index: int in vertices.size():
		vertices[index] = _body_base_vertices[index] + _body_attached_deltas[index] * weight
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material: Material = _body.get_active_material(0)
	if material == null:
		material = _body.mesh.surface_get_material(0)
	if material != null:
		mesh.surface_set_material(0, material)
	return mesh


func _set_brow_only_weight(weight: float) -> void:
	_brow_only_overlay.mesh = _build_brow_mesh(clampf(weight, 0.0, 1.0), _brow_only_deltas)


func _set_attached_weight(weight: float) -> void:
	var clamped := clampf(weight, 0.0, 1.0)
	_attached_brow_overlay.mesh = _build_brow_mesh(clamped, _attached_brow_deltas)
	_body_overlay.mesh = _build_body_mesh(clamped)


func _show_brow_only() -> void:
	_body.visible = true
	_body_overlay.visible = false
	_brows.visible = false
	_brow_only_overlay.visible = true
	_attached_brow_overlay.visible = false


func _show_attached() -> void:
	_body.visible = false
	_body_overlay.visible = true
	_brows.visible = false
	_brow_only_overlay.visible = false
	_attached_brow_overlay.visible = true


func _hide_all_overlays() -> void:
	if _brow_only_overlay != null:
		_brow_only_overlay.visible = false
	if _attached_brow_overlay != null:
		_attached_brow_overlay.visible = false
	if _body_overlay != null:
		_body_overlay.visible = false


func _restore_neutral() -> void:
	_hide_all_overlays()
	_body.visible = _body_visible_neutral
	_brows.visible = _brow_visible_neutral


func _check_bindings() -> void:
	_expect(_brow_only_overlay.skin == _brows.skin, "brow-only overlay shares canonical brow skin")
	_expect(_attached_brow_overlay.skin == _brows.skin, "forehead brow overlay shares canonical brow skin")
	_expect(_body_overlay.skin == _body.skin, "forehead body overlay shares canonical body skin")
	_expect(_brow_only_overlay.skeleton == _brows.skeleton, "brow-only overlay targets the same skeleton")
	_expect(_attached_brow_overlay.skeleton == _brows.skeleton, "forehead brow overlay targets the same skeleton")
	_expect(_body_overlay.skeleton == _body.skeleton, "forehead body overlay targets the same skeleton")


func _check_brow_only_neutral() -> void:
	_show_brow_only()
	_set_brow_only_weight(0.0)
	_expect(_mesh_matches_base(_brow_only_overlay, _brow_base_vertices),
		"brow-only weight 0 restores neutral brow vertices")
	_set_brow_only_weight(1.0)
	var maximum := _mesh_max_displacement(_brow_only_overlay, _brow_base_vertices)
	_measured_brow_only_displacement = maximum
	_expect(maximum >= RAISE_MIN_M, "brow-only weight 1 is measurable")
	_set_brow_only_weight(0.0)
	_expect(_mesh_matches_base(_brow_only_overlay, _brow_base_vertices),
		"brow-only weight 0 restores neutral after expression")
	_restore_neutral()
	_expect(_body.visible and _brows.visible, "brow-only neutral restores canonical visibility")
	_expect(not _brow_only_overlay.visible and not _attached_brow_overlay.visible
		and not _body_overlay.visible, "brow-only neutral hides overlays")
	_set_brow_only_weight(0.0)
	_show_brow_only()


func _check_attached_neutral() -> void:
	_show_attached()
	_set_attached_weight(0.0)
	_expect(_mesh_matches_base(_body_overlay, _body_base_vertices),
		"forehead body weight 0 restores neutral body vertices")
	_expect(_mesh_matches_base(_attached_brow_overlay, _brow_base_vertices),
		"forehead brow weight 0 restores neutral brow vertices")
	_set_attached_weight(1.0)
	_measured_body_displacement = _mesh_max_displacement(_body_overlay, _body_base_vertices)
	_measured_brow_displacement = _mesh_max_displacement(_attached_brow_overlay, _brow_base_vertices)
	_expect(_measured_body_displacement >= RAISE_MIN_M,
		"forehead body weight 1 moves body skin")
	_expect(_measured_brow_displacement >= RAISE_MIN_M,
		"forehead brow weight 1 moves brows")
	_set_attached_weight(0.0)
	_expect(_mesh_matches_base(_body_overlay, _body_base_vertices),
		"forehead body weight 0 restores neutral after expression")
	_expect(_mesh_matches_base(_attached_brow_overlay, _brow_base_vertices),
		"forehead brow weight 0 restores neutral after expression")
	_restore_neutral()
	_expect(_body.visible and _brows.visible, "forehead neutral restores canonical visibility")
	_expect(not _body_overlay.visible and not _attached_brow_overlay.visible
		and not _brow_only_overlay.visible, "forehead neutral hides overlays")


func _check_attachment() -> void:
	_brow_only_attachment_delta = _attachment_gap_delta(_body_base, _brow_body_base,
		PackedVector3Array(), _brow_only_body_deltas)
	_attached_attachment_delta = _attachment_gap_delta(_body_base, _brow_body_base,
		_body_attached_deltas, _attached_brow_body_deltas)
	_expect(_brow_only_attachment_delta > ATTACHMENT_TOLERANCE_M,
		"brow-only negative comparison separates brows from skin")
	_expect(_attached_attachment_delta < _brow_only_attachment_delta,
		"forehead field reduces brow-to-skin separation")
	_expect(_attached_attachment_delta < ATTACHMENT_TOLERANCE_M,
		"forehead field keeps brow-to-skin separation bounded")


func _attachment_gap_delta(body_base: PackedVector3Array, brow_base: PackedVector3Array,
		body_deltas: PackedVector3Array, brow_deltas: PackedVector3Array) -> float:
	if _nearest_body_indices.is_empty():
		_nearest_body_indices.resize(brow_base.size())
		for brow_index: int in brow_base.size():
			var nearest := 0
			var nearest_distance := INF
			for body_index: int in body_base.size():
				var distance := brow_base[brow_index].distance_squared_to(body_base[body_index])
				if distance < nearest_distance:
					nearest_distance = distance
					nearest = body_index
			_nearest_body_indices[brow_index] = nearest
	var maximum := 0.0
	for brow_index: int in brow_base.size():
		var body_index := _nearest_body_indices[brow_index]
		var before := brow_base[brow_index].distance_to(body_base[body_index])
		var after_brow := brow_base[brow_index] + brow_deltas[brow_index]
		var body_delta := Vector3.ZERO
		if body_deltas.size() == body_base.size():
			body_delta = body_deltas[body_index]
		var after_body := body_base[body_index] + body_delta
		var after := after_brow.distance_to(after_body)
		maximum = maxf(maximum, absf(after - before))
	return maximum


func _check_head_follow() -> void:
	_show_brow_only()
	_set_brow_only_weight(0.0)
	var brow_vertex := 0
	var before_brow := _skinned_position(_brows, brow_vertex)
	var head_before := _skeleton.get_bone_pose(_head_index)
	_skeleton.set_bone_pose_rotation(_head_index, Quaternion(Vector3.RIGHT, 0.35))
	_skeleton.force_update_all_bone_transforms()
	var after_brow := _skinned_position(_brows, brow_vertex)
	var overlay_after := _skinned_position(_brow_only_overlay, brow_vertex)
	_expect(before_brow.distance_to(after_brow) > 0.0001, "head rotation moves brow root")
	_expect(after_brow.distance_to(overlay_after) < 0.00001,
		"brow-only overlay follows the same head bind")

	_skeleton.set_bone_pose_rotation(_head_index, head_before.basis.get_rotation_quaternion())
	_skeleton.force_update_all_bone_transforms()
	_show_attached()
	_set_attached_weight(0.0)
	var body_vertex := _nearest_body_indices[brow_vertex]
	var before_body := _skinned_position(_body, body_vertex)
	_skeleton.set_bone_pose_rotation(_head_index, Quaternion(Vector3.RIGHT, 0.35))
	_skeleton.force_update_all_bone_transforms()
	var after_body := _skinned_position(_body, body_vertex)
	var body_overlay_after := _skinned_position(_body_overlay, body_vertex)
	var brow_canonical_after := _skinned_position(_brows, brow_vertex)
	var brow_overlay_after := _skinned_position(_attached_brow_overlay, brow_vertex)
	_expect(before_body.distance_to(after_body) > 0.0001, "head rotation moves body forehead")
	_expect(after_body.distance_to(body_overlay_after) < 0.00001,
		"forehead body overlay follows the same head bind")
	_expect(brow_canonical_after.distance_to(brow_overlay_after) < 0.00001,
		"forehead brow overlay follows the same head bind")
	_skeleton.set_bone_pose_rotation(_head_index, head_before.basis.get_rotation_quaternion())
	_skeleton.force_update_all_bone_transforms()
	_restore_neutral()


func _skinned_position(instance: MeshInstance3D, vertex_index: int) -> Vector3:
	var mesh: Mesh = instance.mesh
	if mesh == null:
		return Vector3.INF
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if vertex_index < 0 or vertex_index >= vertices.size():
		return Vector3.INF
	var stride := bones.size() / maxi(vertices.size(), 1)
	var skinned := Vector3.ZERO
	var total_weight := 0.0
	for slot: int in stride:
		var weight := weights[vertex_index * stride + slot]
		if weight <= 0.0:
			continue
		var bind_index := bones[vertex_index * stride + slot]
		var bone_name := instance.skin.get_bind_name(bind_index)
		var bone_index := _skeleton.find_bone(bone_name) if not bone_name.is_empty() else instance.skin.get_bind_bone(bind_index)
		if bone_index < 0:
			continue
		var bind := instance.skin.get_bind_pose(bind_index)
		skinned += weight * (_skeleton.get_bone_global_pose(bone_index) * bind * vertices[vertex_index])
		total_weight += weight
	if total_weight <= 0.0:
		return instance.global_transform * vertices[vertex_index]
	return instance.global_transform * (skinned / total_weight)


func _mesh_matches_base(instance: MeshInstance3D, base: PackedVector3Array) -> bool:
	var arrays: Array = instance.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.size() != base.size():
		return false
	for index: int in vertices.size():
		if vertices[index].distance_to(base[index]) > NEUTRAL_EPSILON_M:
			return false
	return true


func _mesh_max_displacement(instance: MeshInstance3D, base: PackedVector3Array) -> float:
	var arrays: Array = instance.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var maximum := 0.0
	for index: int in vertices.size():
		maximum = maxf(maximum, vertices[index].distance_to(base[index]))
	return maximum


func _capture_requested() -> bool:
	return not DisplayServer.get_name().to_lower().contains("headless") \
		and not String(_options["capture_dir"]).is_empty() \
		and String(_options["capture_dir"]).is_absolute_path()


func _capture() -> bool:
	var directory := String(_options["capture_dir"])
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		_capture_failures.append("cannot create capture directory")
		return false
	var viewport := SubViewport.new()
	viewport.size = CAPTURE_SIZE
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	_model.reparent(viewport)
	_add_environment(viewport)
	var camera := Camera3D.new()
	camera.fov = CAPTURE_FOV
	camera.near = 0.01
	camera.far = 10.0
	viewport.add_child(camera)
	var head_world := _skeleton.global_transform * _skeleton.get_bone_global_pose(_head_index).origin
	var target := head_world + Vector3(0.0, 0.035, 0.0)
	var views := {
		"front": target + Vector3(0.0, 0.0, CAPTURE_DISTANCE_M),
		"three_quarter": target + Vector3(-CAPTURE_DISTANCE_M * 0.62, 0.035, CAPTURE_DISTANCE_M * 0.78),
	}
	var files: Array = []
	for mode: String in ["brow_only", "brow_forehead"]:
		if mode == "brow_only":
			_show_brow_only()
		else:
			_show_attached()
		for weight: float in [0.0, 1.0]:
			if mode == "brow_only":
				_set_brow_only_weight(weight)
			else:
				_set_attached_weight(weight)
			for view_name: String in ["front", "three_quarter"]:
				camera.look_at_from_position(views[view_name], target, Vector3.UP)
				for frame: int in 4:
					await process_frame
				var image := viewport.get_texture().get_image()
				var prefix := "brow" if mode == "brow_only" else "brow_forehead"
				var state := "raise" if weight > 0.5 else "neutral"
				var path := directory.path_join("%s_%s_%s.png" % [prefix, state, view_name])
				if image.save_png(path) != OK:
					_capture_failures.append("cannot save " + path)
				else:
					files.append(path)
	_restore_neutral()
	return files.size() == 8


func _add_environment(viewport: SubViewport) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35.0, -20.0, 0.0)
	light.light_energy = 1.6
	viewport.add_child(light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10.0, 150.0, 0.0)
	fill.light_energy = 0.7
	viewport.add_child(fill)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#12171d")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#9aa6b2")
	environment.ambient_light_energy = 0.5
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	viewport.add_child(world_environment)


func _build_report(elapsed_ms: int) -> Dictionary:
	var captures: Array = []
	var directory := String(_options["capture_dir"])
	if _capture_requested() and DirAccess.dir_exists_absolute(directory):
		for mode: String in ["brow", "brow_forehead"]:
			for view_name: String in ["front", "three_quarter"]:
				for state: String in ["neutral", "raise"]:
					var candidate := directory.path_join("%s_%s_%s.png" % [mode, state, view_name])
					if FileAccess.file_exists(candidate):
						captures.append(candidate)
	var report := {
		"schema_version": 1,
		"tool": "check_brow_raise_prototype",
		"metric_scope": METRIC_SCOPE,
		"not_artistic_validation": true,
		"noncanonical": true,
		"neutral_v8_only": true,
		"identity_morphs_carried": false,
		"heuristic": "same smooth body+brow vertical field; old brow-only comparison preserved",
		"raise_amount_m": _raise_amount,
		"field": _field,
		"brow_only": {
			"max_displacement_m": _measured_brow_only_displacement,
			"attachment_gap_delta_m": _brow_only_attachment_delta,
		},
		"brow_forehead": {
			"body_max_displacement_m": _measured_body_displacement,
			"brow_max_displacement_m": _measured_brow_displacement,
			"attachment_gap_delta_m": _attached_attachment_delta,
			"body_vertices_moved": int(_field.get("body_vertices_moved", 0)),
			"brow_vertices_moved": int(_field.get("brow_vertices_moved", 0)),
		},
		"checks": {"passed": _checks.size(), "failed": _failures.size(), "failures": _failures},
		"captures": {"requested": _capture_requested(), "files": captures,
			"failures": _capture_failures},
		"elapsed_ms": elapsed_ms,
	}
	return report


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
			_printerr("BROW RAISE ERROR: cannot write " + out_path)
			return false
		file.store_string(text)
		file.close()
	print("BROW_RAISE_PROTOTYPE_CHECKS_OK checks=%d failed=%d captures=%d raise_mm=%.3f brow_only_gap_mm=%.3f attached_gap_mm=%.3f" % [
		_checks.size(), _failures.size(), int(report["captures"]["files"].size()),
		_raise_amount * 1000.0, _brow_only_attachment_delta * 1000.0,
		_attached_attachment_delta * 1000.0])
	var capture_ok := (not _capture_requested()) or _capture_failures.is_empty()
	return _failures.is_empty() and capture_ok


func _expect(condition: bool, message: String) -> void:
	_checks.append(message)
	if not condition:
		_failures.append(message)
		_printerr("FAIL: " + message)


func _fail(message: String) -> void:
	_failures.append(message)
	_printerr("BROW RAISE ERROR: " + message)
	quit(1)


func _printerr(message: String) -> void:
	printerr(message)
