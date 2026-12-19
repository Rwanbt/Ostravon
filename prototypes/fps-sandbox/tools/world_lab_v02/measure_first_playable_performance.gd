extends SceneTree

## Windowed frame-time probe for the real First Playable opened through the
## main menu. Run with `--disable-vsync`, an isolated APPDATA and
## OSTRAVON_PERF_OUT pointing to a writable JSON path. Pass `-- --v05-opening`
## or `-- --legacy-opening` to measure another opening mode.
##
## Three deterministic ground paths (trail, forest edge, refuge approach) are
## sampled after a warm-up; per-frame samples cover frame time, draw calls,
## primitives and object count. Nothing is injected into the scene.

const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const RESOLUTION := Vector2i(1280, 720)
const WARMUP_FRAMES := 150
const PATH_SETTLE_FRAMES := 90
const MEASURE_FRAMES := 720
const PATHS := [
	{"name": "sentier", "from": Vector2(0.0, 12.0), "to": Vector2(17.94, 29.41),
		"look": Vector3(50.0, 2.3, 48.0)},
	{"name": "lisiere", "from": Vector2(17.94, 29.41), "to": Vector2(30.0, 40.5),
		"look": Vector3(6.0, 2.2, 26.0)},
	{"name": "refuge", "from": Vector2(30.0, 40.5), "to": Vector2(41.5, 46.8),
		"look": Vector3(50.0, 3.0, 48.0)},
]

var _out := ""
var _player: FpsController
var _presentation: FpsPresentation
var _terrain_data: Object
var _prefix := "v051"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Performance probe requires a real renderer")
		quit(1)
		return
	_out = OS.get_environment("OSTRAVON_PERF_OUT")
	if _out.is_empty():
		push_error("OSTRAVON_PERF_OUT must be set")
		quit(1)
		return
	var user_args := OS.get_cmdline_user_args()
	if user_args.has("--legacy-opening"):
		_prefix = "v041"
	elif user_args.has("--v05-opening"):
		_prefix = "v05"
	root.mode = Window.MODE_WINDOWED
	root.size = RESOLUTION
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	change_scene_to_file(MENU_SCENE)
	await scene_changed
	await process_frame
	var button := _find_button(current_scene, MENU_LABEL)
	if button == null:
		push_error("First Playable button missing")
		quit(1)
		return
	var build_started := Time.get_ticks_msec()
	button.pressed.emit()
	await scene_changed
	for frame in range(20):
		await process_frame
	var build_ms := Time.get_ticks_msec() - build_started
	_player = current_scene.get_node("Player") as FpsController
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_terrain_data = current_scene.get_node("Terrain3D").get("data")
	_presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	var report := {
		"mode": _prefix, "resolution": [RESOLUTION.x, RESOLUTION.y],
		"renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"scene_build_ms": build_ms, "warmup_frames": WARMUP_FRAMES,
		"paths": [], "scene": _scene_metrics(),
	}
	await _pose(PATHS[0]["from"] as Vector2, PATHS[0]["look"] as Vector3)
	for frame in range(WARMUP_FRAMES):
		await RenderingServer.frame_post_draw
	for path: Dictionary in PATHS:
		var result := await _measure_path(path)
		(report["paths"] as Array).append(result)
		print("PERF ", _prefix, " ", result["name"],
			" median_ms=%.3f p95_ms=%.3f p99_ms=%.3f mean_ms=%.3f" % [
				result["frame_ms"]["median"], result["frame_ms"]["p95"],
				result["frame_ms"]["p99"], result["frame_ms"]["mean"]],
			" draws=%.1f prims=%.0f" % [result["draw_calls"]["median"],
				result["primitives"]["median"]])
	var file := FileAccess.open(_out, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write performance report: " + _out)
		quit(1)
		return
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print("PERF REPORT ", _out, " build_ms=", build_ms)
	quit(0)


func _measure_path(path: Dictionary) -> Dictionary:
	var from: Vector2 = path["from"]
	var to: Vector2 = path["to"]
	await _pose(from, path["look"] as Vector3)
	for frame in range(PATH_SETTLE_FRAMES):
		await RenderingServer.frame_post_draw
	var frames: Array[float] = []
	var draws: Array[float] = []
	var primitives: Array[float] = []
	var objects: Array[float] = []
	var last := Time.get_ticks_usec()
	var total_time := 0.0
	for index in range(MEASURE_FRAMES):
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var frame_ms := float(now - last) / 1000.0
		last = now
		total_time += frame_ms
		# The camera advances one step per rendered frame so every mode covers
		# the same path at the same sample positions.
		var progress := float(index + 1) / float(MEASURE_FRAMES)
		var point := from.lerp(to, progress)
		_player.global_position = Vector3(point.x,
			float(_terrain_data.call("get_height", Vector3(point.x, 0.0, point.y))) + 0.03,
			point.y)
		frames.append(frame_ms)
		draws.append(float(RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		primitives.append(float(RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
		objects.append(float(RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)))
	return {
		"name": str(path["name"]),
		"frames": MEASURE_FRAMES,
		"frame_ms": _stats(frames),
		"draw_calls": _stats(draws),
		"primitives": _stats(primitives),
		"objects": _stats(objects),
		"total_seconds": total_time / 1000.0,
	}


func _pose(flat: Vector2, look_target: Vector3) -> void:
	var ground := float(_terrain_data.call("get_height", Vector3(flat.x, 0.0, flat.y)))
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(flat.x, ground + 0.03, flat.y)))
	for frame in range(4):
		await physics_frame
	for iteration in range(18):
		await physics_frame
		var camera := _player.active_aim_camera()
		var forward := -camera.global_basis.z
		var desired := (look_target - camera.global_position).normalized()
		var yaw_error := wrapf(atan2(-desired.x, -desired.z) - atan2(-forward.x, -forward.z), -PI, PI)
		var pitch_error := atan2(desired.y, Vector2(desired.x, desired.z).length()) \
			- atan2(forward.y, Vector2(forward.x, forward.z).length())
		if absf(yaw_error) < 0.002 and absf(pitch_error) < 0.002:
			break
		_player.apply_look(yaw_error, pitch_error)
	for frame in range(6):
		await process_frame


func _scene_metrics() -> Dictionary:
	var scene := current_scene
	var metrics: Dictionary = {}
	var floor_cover := scene.get_node_or_null("ForestFloor")
	var batches := 0
	var plants := 0
	var ranges := {}
	if floor_cover != null:
		for child: Node in floor_cover.get_children():
			var field := child as MultiMeshInstance3D
			if field == null:
				continue
			batches += 1
			plants += field.multimesh.instance_count
			var key := str(field.visibility_range_end)
			ranges[key] = int(ranges.get(key, 0)) + 1
	metrics["forest_floor_batches"] = batches
	metrics["forest_floor_instances"] = plants
	metrics["forest_floor_range_batches"] = ranges
	var vegetation := scene.get_node_or_null("Vegetation")
	var groups := 0
	var cells := {}
	var pine_groups := 0
	if vegetation != null:
		groups = vegetation.get_child_count()
		for child: Node in vegetation.get_children():
			var parts := str(child.name).split("_")
			if parts.size() >= 5 and parts[0] == "pine":
				pine_groups += 1
				var cell := "%s_%s" % [parts[parts.size() - 2], parts[parts.size() - 1]]
				cells[cell] = int(cells.get(cell, 0)) + 1
	metrics["vegetation_groups"] = groups
	metrics["pine_groups"] = pine_groups
	metrics["pine_cells_64m"] = cells.size()
	var resources := scene.get_node("Resources")
	var timber := 0
	var edge := 0
	for child: Node in resources.get_children():
		if child is PhysicalTimber:
			timber += 1
			if str(child.name).begins_with("edge_pine_"):
				edge += 1
	metrics["timber_trees"] = timber
	metrics["edge_pines"] = edge
	var world := scene.get_node("WorldEnvironment").environment as Environment
	metrics["ssao_enabled"] = world.ssao_enabled
	metrics["fog_density"] = world.fog_density
	metrics["ambient_energy"] = world.ambient_light_energy
	metrics["saturation"] = world.adjustment_saturation
	metrics["sun_energy"] = (scene.get_node("Sun") as DirectionalLight3D).light_energy
	metrics["fill_energy"] = (scene.get_node("Fill") as DirectionalLight3D).light_energy
	return metrics


func _stats(values: Array[float]) -> Dictionary:
	var sorted := values.duplicate()
	sorted.sort()
	var count := sorted.size()
	var sum := 0.0
	for value in sorted:
		sum += value
	return {
		"count": count,
		"min": sorted[0],
		"median": sorted[int(floor(0.50 * float(count - 1)))],
		"p95": sorted[int(floor(0.95 * float(count - 1)))],
		"p99": sorted[int(floor(0.99 * float(count - 1)))],
		"max": sorted[count - 1],
		"mean": sum / float(count),
	}


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null
