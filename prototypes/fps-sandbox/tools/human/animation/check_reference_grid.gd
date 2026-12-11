extends SceneTree
## Minimal validation for the extracted Animation Lab reference grid.
## Headless checks structure, API, default state and pose isolation.
## Forward+ adds the disabled/enabled visual baseline check.

const LAB: PackedScene = preload("res://labs/animation_lab/animation_lab.tscn")

var _lab: Control
var _results: Dictionary = {}
var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not await _load_lab():
		_finish(false)
		return
	if not _structure_checks():
		_finish(false)
		return
	if not await _pose_isolation_check():
		_finish(false)
		return
	if DisplayServer.get_name() != "headless":
		if RenderingServer.get_current_rendering_method() == "forward_plus":
			_results["visual_status"] = "run"
			if not await _visual_checks():
				_finish(false)
				return
		else:
			_results["visual_status"] = "skipped_not_forward_plus"
	else:
		_results["visual_status"] = "skipped_headless"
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
	_fail("lab did not become ready")
	return false


func _structure_checks() -> bool:
	if _lab.reference_grid_enabled:
		_fail("reference_grid_enabled is not false by default")
		return false
	if _lab.reference_grid_visible():
		_fail("reference grid is visible by default")
		return false
	var grid: Node3D = _lab.reference_grid
	if not is_instance_valid(grid):
		_fail("reference_grid node is missing")
		return false
	if grid.name != "ReferenceGrid":
		_fail("reference grid node name changed: " + String(grid.name))
		return false
	if grid.get_parent() != _lab.preview.stage:
		_fail("reference grid is not attached to preview.stage")
		return false
	if grid.position != Vector3.ZERO:
		_fail("reference grid position is not origin")
		return false
	var lines := grid.get_node_or_null("GridLines") as MeshInstance3D
	if lines == null:
		_fail("GridLines mesh is missing")
		return false
	if lines.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		_fail("grid shadows are not disabled")
		return false
	var mesh := lines.mesh as ImmediateMesh
	if mesh == null or mesh.get_surface_count() != 1:
		_fail("grid mesh is not one ImmediateMesh surface")
		return false
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.size() != 36:
		_fail("grid line vertex count changed: " + str(vertices.size()))
		return false
	var material := mesh.surface_get_material(0) as StandardMaterial3D
	if material == null:
		_fail("grid material is missing")
		return false
	if material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
		_fail("grid material is not unshaded")
		return false
	if not material.vertex_color_use_as_albedo:
		_fail("grid material does not use vertex colors")
		return false
	if material.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA:
		_fail("grid material is not alpha-transparent")
		return false
	_lab.set_reference_grid(true)
	if not _lab.reference_grid_visible() or not grid.visible:
		_fail("set_reference_grid(true) did not show the grid")
		return false
	_lab.set_reference_grid(false)
	if _lab.reference_grid_visible() or grid.visible:
		_fail("set_reference_grid(false) did not hide the grid")
		return false
	var key := InputEventKey.new()
	key.keycode = KEY_G
	key.pressed = true
	_lab._unhandled_key_input(key)
	if not _lab.reference_grid_visible():
		_fail("G key did not show the grid")
		return false
	_lab._unhandled_key_input(key)
	if _lab.reference_grid_visible():
		_fail("G key did not hide the grid")
		return false
	_results["structure"] = "pass"
	return true


func _pose_isolation_check() -> bool:
	var skeleton: Skeleton3D = _lab.appearance.adaptive_rig.skeleton
	var before := _pose_hash(skeleton)
	_lab.set_reference_grid(true)
	await process_frame
	var after := _pose_hash(skeleton)
	_lab.set_reference_grid(false)
	await process_frame
	var after_disable := _pose_hash(skeleton)
	if before != after or before != after_disable:
		_fail("grid toggle changed the published pose")
		return false
	_results["pose_isolation"] = true
	return true


func _pose_hash(skeleton: Skeleton3D) -> int:
	var transforms: Array = []
	for index: int in skeleton.get_bone_count():
		transforms.append(skeleton.get_bone_global_pose(index))
	return hash(transforms)


func _visual_checks() -> bool:
	var baseline: Dictionary = await _capture()
	_lab.set_reference_grid(true)
	var enabled: Dictionary = await _capture()
	_lab.set_reference_grid(false)
	var restored: Dictionary = await _capture()
	_results["baseline_hash"] = baseline["hash"]
	_results["enabled_hash"] = enabled["hash"]
	_results["restored_hash"] = restored["hash"]
	if baseline["hash"] != restored["hash"]:
		_fail("disabled visual baseline changed after grid toggle")
		return false
	if baseline["hash"] == enabled["hash"]:
		_fail("grid enabled did not change the rendered image")
		return false
	_results["visual_baseline_restored"] = true
	return true


func _capture() -> Dictionary:
	for _frame: int in 10:
		await process_frame
	var image: Image = _lab.preview.viewport.get_texture().get_image()
	return {"hash": hash(image.get_data())}


func _fail(message: String) -> void:
	_failures.append(message)
	printerr("REFERENCE_GRID FAIL: " + message)


func _finish(passed: bool) -> void:
	_results["passed"] = passed
	_results["failures"] = _failures
	print(JSON.stringify(_results, "\t"))
	print("REFERENCE_GRID %s visual=%s failures=%d" % [
		"PASS" if passed else "FAIL", _results.get("visual_status", "none"), _failures.size()])
	quit(0 if passed else 1)
