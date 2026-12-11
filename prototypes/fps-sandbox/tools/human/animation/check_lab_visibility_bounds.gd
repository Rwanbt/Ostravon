extends SceneTree
## Lab-only validation for opt-in fitted visibility bounds.
##
## CPU/state checks run headless. Forward+ adds exact-profile visual checks:
## disabled baseline, enabled fitted bounds, restoration, and actual close-up
## culling cases. No runtime, shared, canonical or production file is edited.

const LAB: PackedScene = preload("res://labs/animation_lab/animation_lab.tscn")
const PROFILES := [
	{"name": "A", "values": {"height": -0.8, "head_width": 0.6}},
	{"name": "B", "values": {"height": 0.8, "head_height": -0.45, "weight": 0.45}},
]

var _lab: Control
var _results: Dictionary = {"state": {}, "visual": {}}
var _failures: Array[String] = []
var _capture_index := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not await _load_lab():
		_fatal("lab did not become ready")
		return
	if not await _state_checks():
		_finish(false)
		return
	if not await _profile_checks(false):
		_finish(false)
		return
	if DisplayServer.get_name() != "headless":
		if RenderingServer.get_current_rendering_method() != "forward_plus":
			_results["visual"]["status"] = "skipped_not_forward_plus"
		else:
			_results["visual"]["status"] = "run"
			for profile: Dictionary in PROFILES:
				if not await _profile_checks(true):
					_finish(false)
					return
	else:
		_results["visual"]["status"] = "skipped_headless"
	_finish(_failures.is_empty())


func _load_lab() -> bool:
	root.size = Vector2i(1280, 720)
	_lab = LAB.instantiate()
	root.add_child(_lab)
	for _frame: int in 60:
		await process_frame
		if bool(_lab.get("ready_to_sample")):
			_lab.preview.container.custom_minimum_size = Vector2(960, 720)
			await process_frame
			return true
	return false


func _state_checks() -> bool:
	var meshes := _mesh_list()
	if meshes.size() != 5:
		_fail("expected 5 skinned meshes, got " + str(meshes.size()))
		return false
	var originals: Dictionary = {}
	for mesh: MeshInstance3D in meshes:
		originals[mesh] = mesh.custom_aabb
		if mesh.custom_aabb != AABB():
			_fail("raw default custom_aabb is not empty: " + String(mesh.name))
			return false
	_results["state"]["raw_custom_aabbs_empty"] = true
	var enabled := _set_bounds(true)
	if not enabled:
		_fail("valid V8 layout was rejected: " + _lab.visibility_bounds_status())
		return false
	_results["state"]["enabled"] = true
	_results["state"]["build_count_initial"] = _lab.visibility_bounds_build_count()
	for mesh: MeshInstance3D in meshes:
		if mesh.custom_aabb == AABB():
			_fail("fitted custom_aabb empty: " + String(mesh.name))
			return false
	for _frame: int in 10:
		_lab.refresh_visibility_bounds()
		await process_frame
	if _lab.visibility_bounds_build_count() != _results["state"]["build_count_initial"]:
		_fail("per-pose update rebuilt the envelope")
		return false
	_results["state"]["no_per_frame_rebuild"] = true
	var build_before: int = _lab.visibility_bounds_build_count()
	_lab._change_morph(0.25, "height")
	await process_frame
	if _lab.visibility_bounds_build_count() <= build_before:
		_fail("morphology change did not rebuild the envelope")
		return false
	_results["state"]["rebuild_on_morphology"] = true
	_lab.set_visibility_bounds_enabled(false)
	await process_frame
	for mesh: MeshInstance3D in meshes:
		if not mesh.custom_aabb.is_equal_approx(originals[mesh]):
			_fail("disable did not restore custom_aabb: " + String(mesh.name))
			return false
	_results["state"]["restored_on_disable"] = true
	if not _layout_validation_check():
		return false
	return true


func _layout_validation_check() -> bool:
	var meshes := _mesh_list()
	var probe: MeshInstance3D = meshes[0]
	var saved := probe.position
	probe.position += Vector3(0.2, 0.0, 0.0)
	var enabled := _set_bounds(true)
	probe.position = saved
	if enabled:
		_lab.set_visibility_bounds_enabled(false)
		_fail("unsupported mesh/skeleton transform was accepted")
		return false
	_results["state"]["unsupported_layout_rejected"] = true
	return true


func _profile_checks(render: bool) -> bool:
	var key := "visual" if render else "state"
	if not _results.has(key):
		_results[key] = {}
	var profile_results: Dictionary = _results[key]
	for profile: Dictionary in PROFILES:
		_lab.set_visibility_bounds_enabled(false)
		_lab._reset_morphs()
		for parameter: String in profile["values"]:
			_lab._change_morph(float(profile["values"][parameter]), parameter)
		await process_frame
		var identity_ok := true
		for parameter: String in profile["values"]:
			if not is_equal_approx(float(_lab.identity.morphs[parameter]), float(profile["values"][parameter])):
				identity_ok = false
		if not identity_ok:
			_fail("profile " + String(profile["name"]) + " did not apply exactly")
			return false
		_select_walk_probe()
		await process_frame
		var entry: Dictionary = {"profile": profile["name"], "identity": identity_ok}
		if render:
			var baseline: Dictionary = await _capture_probe("baseline_" + String(profile["name"]))
			var enabled := _set_bounds(true)
			if not enabled:
				_fail("visual profile " + String(profile["name"]) + " could not enable bounds")
				return false
			var fitted: Dictionary = await _capture_probe("fitted_" + String(profile["name"]))
			_lab.set_visibility_bounds_enabled(false)
			await process_frame
			var restored: Dictionary = await _capture_probe("restored_" + String(profile["name"]))
			entry["baseline_pixels"] = baseline["pixels"]
			entry["fitted_pixels"] = fitted["pixels"]
			entry["restored_pixels"] = restored["pixels"]
			entry["baseline_hash"] = baseline["hash"]
			entry["fitted_hash"] = fitted["hash"]
			entry["restored_hash"] = restored["hash"]
			entry["baseline_full_hash"] = baseline["full_hash"]
			entry["fitted_full_hash"] = fitted["full_hash"]
			entry["restored_full_hash"] = restored["full_hash"]
			entry["baseline_restored"] = baseline["full_hash"] == restored["full_hash"]
			entry["fitted_changes_image"] = baseline["full_hash"] != fitted["full_hash"]
			entry["fitted_has_more_pixels"] = fitted["pixels"] > baseline["pixels"]
			if not entry["baseline_restored"]:
				_fail("disabled visual baseline changed after restore: " + String(profile["name"]))
			if not entry["fitted_changes_image"]:
				_fail("fitted bounds did not change the visible image: " + String(profile["name"]))
			_lab.set_visibility_bounds_enabled(false)
		profile_results[String(profile["name"])] = entry
	return true


func _select_walk_probe() -> void:
	var index := -1
	for item: int in _lab.clip_menu.item_count:
		if _lab.clip_menu.get_item_text(item) == "Walk":
			index = item
			break
	if index >= 0:
		_lab.select_clip(index)
		_lab.scrub(0.25)
	var skeleton: Skeleton3D = _lab.appearance.adaptive_rig.skeleton
	var head := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("head")).origin
	_lab.preview.frame(head + Vector3(0.0, 0.03, 0.0), 0.38, true)
	_lab.refresh_visibility_bounds()


func _capture_probe(label: String) -> Dictionary:
	for _frame: int in 10:
		await process_frame
	var image: Image = _lab.preview.viewport.get_texture().get_image()
	var directory := OS.get_environment("TEMP").path_join("ostravon-lab-bounds-debug")
	DirAccess.make_dir_recursive_absolute(directory)
	image.save_png(directory.path_join("%02d_%s.png" % [_capture_index, label]))
	_capture_index += 1
	var background := Color("#202b35")
	var occupancy := PackedByteArray()
	var pixels := 0
	for y: int in range(0, image.get_height(), 2):
		for x: int in range(0, image.get_width(), 2):
			var color: Color = image.get_pixel(x, y)
			var distance := absf(color.r - background.r) + absf(color.g - background.g) \
				+ absf(color.b - background.b)
			if distance > 0.08:
				pixels += 1
				occupancy.append(1)
			else:
				occupancy.append(0)
	return {"pixels": pixels, "hash": hash(occupancy), "full_hash": hash(image.get_data())}


func _set_bounds(enabled: bool) -> bool:
	_lab.set_visibility_bounds_enabled(enabled)
	return not enabled or _lab.visibility_bounds_enabled()


func _mesh_list() -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for node: Node in _lab.preview.model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.skin != null and mesh.mesh != null:
			meshes.append(mesh)
	return meshes


func _fail(message: String) -> void:
	_failures.append(message)
	printerr("LAB_VISIBILITY_BOUNDS FAIL: " + message)


func _fatal(message: String) -> void:
	_fail(message)
	_finish(false)


func _finish(passed: bool) -> void:
	_results["passed"] = passed
	_results["failures"] = _failures
	var text := JSON.stringify(_results, "\t")
	print(text)
	print("LAB_VISIBILITY_BOUNDS %s state=%s visual=%s failures=%d" % [
		"PASS" if passed else "FAIL", _results["state"].get("enabled", false),
		_results["visual"].get("status", "none"), _failures.size()])
	quit(0 if passed else 1)
