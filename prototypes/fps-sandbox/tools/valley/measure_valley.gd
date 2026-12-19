extends SceneTree

## Identical-settings performance probe for the VS01 reference map and the
## Jalon A valley expedition. Opened through the real First Playable menu
## button (`-- --vs01-map` for the reference, `-- --valley-map` for the valley).
## Windowed 1920x1080, Forward+, vsync disabled, isolated APPDATA.
##   OSTRAVON_PERF_OUT=<report.json> OSTRAVON_PERF_LABEL=vs01|valley

const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const RESOLUTION := Vector2i(1920, 1080)
const WARMUP_FRAMES := 150
const PATH_SETTLE_FRAMES := 75
const MEASURE_FRAMES := 480
const VS01_PATHS := [
	{"name": "vs01_sentier", "from": Vector2(0.0, 12.0), "to": Vector2(17.94, 29.41),
		"look": Vector3(50.0, 2.3, 48.0)},
	{"name": "vs01_lisiere", "from": Vector2(17.94, 29.41), "to": Vector2(30.0, 40.5),
		"look": Vector3(6.0, 2.2, 26.0)},
	{"name": "vs01_refuge", "from": Vector2(30.0, 40.5), "to": Vector2(41.5, 46.8),
		"look": Vector3(50.0, 3.0, 48.0)},
	{"name": "vs01_station", "from": Vector2(-0.5, 23.5), "to": Vector2(-13.5, 17.8),
		"look": Vector3(-11.5, 2.8, 34.5)},
]
const VALLEY_PATHS := [
	{"name": "valley_vallon", "from": Vector2(-182.0, 546.0), "to": Vector2(-182.0, 524.0),
		"look": Vector3(-182.0, 53.0, 500.0)},
	{"name": "valley_bridge1", "from": Vector2(-320.0, 477.0), "to": Vector2(-372.0, 477.0),
		"look": Vector3(-400.0, 56.5, 477.0)},
	{"name": "valley_scierie", "from": Vector2(-546.0, 300.0), "to": Vector2(-557.0, 312.0),
		"look": Vector3(-561.0, 66.5, 311.0)},
	{"name": "valley_refuge", "from": Vector2(-54.0, 292.0), "to": Vector2(-37.0, 299.0),
		"look": Vector3(-29.0, 69.2, 300.0)},
]

var _out := ""
var _label := "run"
var _player: FpsController
var _presentation: FpsPresentation
var _terrain_data: Object
var _valley := false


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
	var env_label := OS.get_environment("OSTRAVON_PERF_LABEL")
	if not env_label.is_empty():
		_label = env_label
	_valley = OS.get_cmdline_user_args().has("--valley-map")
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
	var press_ms := Time.get_ticks_msec()
	button.pressed.emit()
	await scene_changed
	var scene_changed_ms := Time.get_ticks_msec() - press_ms
	for frame in range(24):
		await process_frame
	var loading_ms := Time.get_ticks_msec() - press_ms
	var scene := current_scene
	var pause := scene.get_node_or_null("PauseMenu")
	if pause != null:
		pause.set_process_mode(Node.PROCESS_MODE_DISABLED)
		if pause.has_method("resume") and bool(pause.call("is_open")):
			pause.call("resume")
	_player = scene.get_node("Player") as FpsController
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_terrain_data = scene.get_node("Terrain3D").get("data")
	_presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	var local := scene.get_node_or_null("Player/LocalInput")
	if local != null and not bool(local.call("is_captured")):
		local.call("set_capture", true)
	var paths: Array = VALLEY_PATHS if _valley else VS01_PATHS
	var report := {
		"label": _label, "scene": scene.name, "resolution": [RESOLUTION.x, RESOLUTION.y],
		"renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"vsync_disabled": true,
		"load_scene_changed_ms": scene_changed_ms, "loading_ms": loading_ms,
		"warmup_frames": WARMUP_FRAMES, "measure_frames_per_path": MEASURE_FRAMES,
		"memory_after_load_mb": _memory_mb(),
		"paths": [], "scene_metrics": _scene_metrics(scene), "memory_mb": {},
	}
	await _pose(paths[0]["from"] as Vector2, paths[0]["look"] as Vector3)
	for frame in range(WARMUP_FRAMES):
		await RenderingServer.frame_post_draw
	report["memory_mb"] = _memory_mb()
	for path: Dictionary in paths:
		var result := await _measure_path(path)
		(report["paths"] as Array).append(result)
		print("PERF ", _label, " ", result["name"],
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
	print("PERF_REPORT ", _label, " ", _out, " loading_ms=", loading_ms, " mem=", report["memory_mb"])
	quit(0)


func _memory_mb() -> Dictionary:
	return {
		"video_mem": snappedf(float(RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0, 0.1),
		"texture_mem": snappedf(float(RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0, 0.1),
		"buffer_mem": snappedf(float(RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)) / 1048576.0, 0.1),
		"static_mem": snappedf(float(OS.get_static_memory_usage()) / 1048576.0, 0.1),
	}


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
		"name": str(path["name"]), "frames": MEASURE_FRAMES,
		"frame_ms": _stats(frames), "draw_calls": _stats(draws),
		"primitives": _stats(primitives), "objects": _stats(objects),
		"fps_median": 1000.0 / maxf(0.001, float(_stats(frames)["median"])),
		"fps_p95_low": 1000.0 / maxf(0.001, float(_stats(frames)["p95"])),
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


func _scene_metrics(scene: Node) -> Dictionary:
	var metrics: Dictionary = {}
	var world := (scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	metrics["sky_material"] = world.sky.sky_material.get_class() if world.sky != null and world.sky.sky_material != null else ""
	metrics["ssao_enabled"] = world.ssao_enabled
	metrics["fog_density"] = world.fog_density
	metrics["ambient_energy"] = world.ambient_light_energy
	metrics["saturation"] = world.adjustment_saturation
	var sun := scene.get_node_or_null("Sun") as DirectionalLight3D
	var fill := scene.get_node_or_null("Fill") as DirectionalLight3D
	metrics["sun_energy"] = sun.light_energy if sun != null else 0.0
	metrics["fill_energy"] = fill.light_energy if fill != null else 0.0
	var terrain := scene.get_node_or_null("Terrain3D")
	metrics["terrain_regions"] = int(terrain.get("data").call("get_region_count")) if terrain != null else 0
	var resources := scene.get_node_or_null("Resources")
	var timber := 0
	var deposits := 0
	if resources != null:
		for child: Node in resources.get_children():
			if child is PhysicalTimber:
				timber += 1
			else:
				deposits += 1
	metrics["timber_trees"] = timber
	metrics["deposits"] = deposits
	var vegetation := scene.get_node_or_null("ValleyVegetation")
	if vegetation != null:
		var conifers := 0
		var cover := 0
		for child: Node in vegetation.get_children():
			if child is MultiMeshInstance3D:
				var field := child as MultiMeshInstance3D
				if field.name.begins_with("Conifers_"):
					conifers += field.multimesh.instance_count
				else:
					cover += field.multimesh.instance_count
		metrics["valley_conifers"] = conifers
		metrics["valley_cover_instances"] = cover
	return metrics


func _stats(values: Array[float]) -> Dictionary:
	var sorted := values.duplicate()
	sorted.sort()
	var count := sorted.size()
	var sum := 0.0
	for value: float in sorted:
		sum += value
	return {
		"count": count, "min": sorted[0],
		"median": sorted[int(floor(0.50 * float(count - 1)))],
		"p95": sorted[int(floor(0.95 * float(count - 1)))],
		"p99": sorted[int(floor(0.99 * float(count - 1)))],
		"max": sorted[count - 1], "mean": sum / float(count),
	}


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null
