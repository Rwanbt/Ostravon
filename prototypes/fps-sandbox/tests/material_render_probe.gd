extends SceneTree
## Real Forward+ only. Writes local screenshots and JSON under ignored .godot/.

const PROOF := "res://.godot/paver-v2-proof"
const WARMUP := 24
const SAMPLES := 45

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("A real GPU display is required.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PROOF))
	var lab = load("res://labs/material_lab/material_lab.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	var results: Array[Dictionary] = []
	for index in lab._ids.size():
		if lab.catalog.entry(lab._ids[index])["visual_kind"] != "original":
			continue
		lab._material_select.select(index)
		lab._select_material(index)
		for frame in WARMUP:
			await RenderingServer.frame_post_draw
		var path := "%s/%s.png" % [PROOF, lab._ids[index]]
		var image := root.get_texture().get_image()
		if image.save_png(path) != OK:
			push_error("Cannot save " + path)
			quit(1)
			return
		print("RENDERED ", lab._ids[index])
	var brick: int = lab._ids.find(&"brick_red")
	lab._material_select.select(brick)
	lab._select_material(brick)
	lab._shape_select.select(1)
	lab._select_shape(1)
	for quality in [0, 2, 3]:
		lab._quality_select.select(quality)
		lab._select_quality(quality)
		lab._wetness.value = 0.0
		results.append(await _measure(lab, "dry_q%d" % quality))
		lab._wetness.value = 0.8
		results.append(await _measure(lab, "wet_q%d" % quality))
	lab._light_select.select(3)
	lab._select_light(3)
	for frame in WARMUP:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(PROOF + "/wet_industrial.png")
	var paver: int = lab._ids.find(&"cobble_stone")
	lab._material_select.select(paver)
	lab._select_material(paver)
	lab._shape_select.select(6)
	lab._select_shape(6)
	lab._quality_select.select(2)
	lab._select_quality(2)
	lab._light_select.select(0)
	lab._select_light(0)
	lab._wetness.value = 0.0
	lab._floor_angle.value = 35.0
	lab._variation_select.select(0)
	lab._refresh_variant()
	results.append(await _measure(lab, "paver_native"))
	lab._variation_select.select(1)
	lab._macro_strength.value = 0.14
	lab._stone_strength.value = 0.0
	lab._refresh_variant()
	results.append(await _measure(lab, "paver_macro"))
	lab._stone_strength.value = 0.10
	lab._refresh_variant()
	results.append(await _measure(lab, "paver_macro_grid"))
	if root.get_texture().get_image().save_png(PROOF + "/paver_grid_20m.png") != OK:
		push_error("Cannot save paver proof")
		quit(1)
		return
	var result := {"adapter": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"resolution": str(root.size), "samples": SAMPLES, "cases": results}
	var file := FileAccess.open(PROOF + "/results.json", FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	print(JSON.stringify(result))
	quit()

func _measure(lab, label: String) -> Dictionary:
	for frame in WARMUP:
		await RenderingServer.frame_post_draw
	var frame_times: Array[float] = []
	var gpu_a: Array[float] = []
	var gpu_b: Array[float] = []
	var cpu_a: Array[float] = []
	var cpu_b: Array[float] = []
	var left: RID = lab._viewports[0].get_viewport_rid()
	var right: RID = lab._viewports[1].get_viewport_rid()
	var previous := Time.get_ticks_usec()
	for frame in SAMPLES:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frame_times.append(float(now - previous) / 1000.0)
		previous = now
		gpu_a.append(RenderingServer.viewport_get_measured_render_time_gpu(left))
		gpu_b.append(RenderingServer.viewport_get_measured_render_time_gpu(right))
		cpu_a.append(RenderingServer.viewport_get_measured_render_time_cpu(left))
		cpu_b.append(RenderingServer.viewport_get_measured_render_time_cpu(right))
	return {"case": label, "frame_ms": _percentiles(frame_times),
		"gpu_a_ms": _percentiles(gpu_a), "gpu_b_ms": _percentiles(gpu_b),
		"cpu_a_ms": _percentiles(cpu_a), "cpu_b_ms": _percentiles(cpu_b),
		"engine_vram_mib": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
		"engine_ram_mib": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"draws_a": lab._draw_calls(left), "draws_b": lab._draw_calls(right),
		"viewport": str(lab._viewports[0].size)}

func _percentiles(values: Array[float]) -> Dictionary:
	values.sort()
	return {"p50": values[ceili(0.50 * values.size()) - 1],
		"p95": values[ceili(0.95 * values.size()) - 1],
		"p99": values[ceili(0.99 * values.size()) - 1]}
