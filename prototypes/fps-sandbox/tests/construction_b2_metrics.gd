extends SceneTree

## Real-render performance metrics for the P0.1.5/B.2 pilot scene. Run WITHOUT
## --headless, Godot 4.7.2, at 1280x720 or desired resolution. Measures draw
## calls, primitives, objects, video/texture/buffer memory, static memory and
## uncapped frame time over frames in the 3D overview camera.
## Usage: godot --path <project> --resolution 1280x720 --script res://tests/construction_b2_metrics.gd -- --out=<json path>

const B2_SCENE := "res://labs/construction_lab/construction_recette_b2.tscn"
const WARMUP_FRAMES := 30
const MEASURE_FRAMES := 180
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	_failures += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])


func _run() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var out_path := ProjectSettings.globalize_path("user://b2_metrics.json")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_path = arg.trim_prefix("--out=")
	var packed := load(B2_SCENE) as PackedScene
	_expect(packed != null, "B.2 scene loads for metrics")
	if packed == null:
		quit(1)
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	for index in 12:
		await process_frame
	scene.call("_apply_control_mode", "FREE_CAMERA")
	var hud := scene.get_node_or_null("Hud") as CanvasLayer
	if hud != null:
		hud.visible = false
	scene.set_process(false)
	for node_name: String in ["_preview", "_snap_marker", "_grid_mesh"]:
		var node: Variant = scene.get(node_name)
		if node is Node3D:
			(node as Node3D).visible = false
	var rig := scene.get("_rig") as Node3D
	if rig != null:
		rig.global_position = Vector3(0, 13, -11)
	var direction := Vector3(0, 1, 2) - Vector3(0, 13, -11)
	scene.set("_yaw", atan2(-direction.x, -direction.z))
	scene.set("_pitch", asin(direction.normalized().y))
	scene.call("_apply_look")
	var world := scene.get_node_or_null("World") as ConstructionWorld
	_expect(world != null, "B.2 world present in metrics scene")
	if world == null:
		quit(1)
		return
	var viewport_size := root.get_visible_rect().size
	for index in WARMUP_FRAMES:
		await process_frame
	var frame_times: Array[float] = []
	var draw_calls_sum := 0.0
	var primitives_sum := 0.0
	var objects_sum := 0.0
	var draw_calls_max := 0
	var primitives_max := 0
	var video_mem_max := 0
	var texture_mem_max := 0
	var buffer_mem_max := 0
	for index in MEASURE_FRAMES:
		var started := Time.get_ticks_usec()
		await process_frame
		frame_times.append(float(Time.get_ticks_usec() - started) / 1000.0)
		var draw_calls := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		var primitives := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		var objects := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
		draw_calls_sum += float(draw_calls)
		primitives_sum += float(primitives)
		objects_sum += float(objects)
		draw_calls_max = maxi(draw_calls_max, draw_calls)
		primitives_max = maxi(primitives_max, primitives)
		video_mem_max = maxi(video_mem_max, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)))
		texture_mem_max = maxi(texture_mem_max, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)))
		buffer_mem_max = maxi(buffer_mem_max, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)))
	frame_times.sort()
	var frame_sum := 0.0
	for value: float in frame_times:
		frame_sum += value
	var average_ms := frame_sum / float(frame_times.size())
	var p95_ms := frame_times[clampi(int(round(float(frame_times.size() - 1) * 0.95)), 0, frame_times.size() - 1)]
	var stats := _scene_stats(scene, world)
	var overlay_counts: Dictionary = {}
	if world.has_method("b2_overlay_counts"):
		var overlay_value: Variant = world.call("b2_overlay_counts")
		if overlay_value is Dictionary:
			overlay_counts = overlay_value as Dictionary
	var mat_stats: Dictionary = {}
	if world.has_method("b2_material_stats"):
		var mat_value: Variant = world.call("b2_material_stats")
		if mat_value is Dictionary:
			mat_stats = mat_value as Dictionary
	var report := {
		"schema_version": 1,
		"scene": B2_SCENE,
		"godot_version": Engine.get_version_info().get("string", ""),
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")),
		"resolution": [int(viewport_size.x), int(viewport_size.y)],
		"vsync_disabled": true,
		"camera": "overview (0,13,-11) target (0,1,2), HUD hidden, 3D scene only",
		"frames_measured": MEASURE_FRAMES,
		"frame_time_ms": {
			"avg": snappedf(average_ms, 0.001),
			"p95": snappedf(p95_ms, 0.001),
			"min": snappedf(frame_times[0], 0.001),
			"max": snappedf(frame_times[frame_times.size() - 1], 0.001),
			"fps_from_avg": snappedf(1000.0 / maxf(average_ms, 0.001), 0.01),
		},
		"rendering": {
			"draw_calls_avg": snappedf(draw_calls_sum / float(MEASURE_FRAMES), 0.1),
			"draw_calls_max": draw_calls_max,
			"primitives_avg": snappedf(primitives_sum / float(MEASURE_FRAMES), 0.1),
			"primitives_max": primitives_max,
			"objects_avg": snappedf(objects_sum / float(MEASURE_FRAMES), 0.1),
			"video_mem_bytes": video_mem_max,
			"texture_mem_bytes": texture_mem_max,
			"buffer_mem_bytes": buffer_mem_max,
		},
		"memory": {
			"static_mem_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
			"static_mem_max_bytes": Performance.get_monitor(Performance.MEMORY_STATIC_MAX),
			"node_count": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			"object_count": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
			"resource_count": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		},
		"scene_stats": stats,
		"overlay_counts": overlay_counts,
		"materials": mat_stats,
	}
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var file := FileAccess.open(out_path, FileAccess.WRITE)
	_expect(file != null, "Metrics JSON output is writable")
	if file != null:
		file.store_string(JSON.stringify(report, "\t") + "\n")
		file.close()
	_expect(average_ms > 0.0 and draw_calls_max > 0 and primitives_max > 0,
		"Real renderer reports positive frame time, draw calls and primitives")
	print("B2_METRICS " + JSON.stringify(report))
	print("Construction B.2 metrics: %d passed, %d failed." % [_checks - _failures, _failures])
	scene.queue_free()
	quit(0 if _failures == 0 else 1)


func _scene_stats(scene: Node, world: ConstructionWorld) -> Dictionary:
	var mesh_instances := 0
	var surfaces := 0
	var shared_overrides := 0
	var override_materials: Dictionary = {}
	var node_count := 0
	var rope_props := 0
	for candidate: Node in scene.find_children("*", "", true, false):
		node_count += 1
		if candidate is MeshInstance3D:
			var mesh_instance := candidate as MeshInstance3D
			mesh_instances += 1
			if mesh_instance.mesh != null:
				for surface in range(mesh_instance.mesh.get_surface_count()):
					surfaces += 1
					var override_material := mesh_instance.get_surface_override_material(surface)
					if override_material != null:
						shared_overrides += 1
						override_materials[override_material.get_instance_id()] = true
	for _rope_node: Node in world.find_children("B2RopeProp_*", "", true, false):
		rope_props += 1
	return {
		"nodes_in_scene": node_count,
		"mesh_instances": mesh_instances,
		"mesh_surfaces": surfaces,
		"surfaces_with_override_material": shared_overrides,
		"unique_override_materials": override_materials.size(),
		"state_pieces": world.state.piece_count(),
		"rope_props": rope_props,
	}
