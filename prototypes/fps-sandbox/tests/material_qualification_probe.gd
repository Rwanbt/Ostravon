extends SceneTree
## Standalone actual-render comparison. Never run as a headless scenario.
## godot --path . --rendering-method forward_plus --script res://tests/material_qualification_probe.gd -- --short
const SIZE := Vector2i(1920, 1080)
const STAGE := preload("res://labs/material_lab/material_lab_stage.gd")
const ARCH_PATH := "res://systems/materials/architecture/material_architecture_reference.gd"
const DETAILS_PATH := "res://systems/materials/architecture/architectural_details.gd"
const TERRAIN_PATH := "res://systems/materials/terrain/material_terrain_reference.gd"
const PIPELINE_COUNTERS := [
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
	RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]
const METRICS := ["frame_ms", "viewport_gpu_ms", "viewport_cpu_ms", "visible_draws",
	"shadow_draws", "engine_video_memory_mib"]
var _warmup := 120
var _samples := 300
var _repetitions := 3
var _allow_software := false
var _reverse := false
var _short := false
var _output := ""
var _viewport: SubViewport
var _stage: MaterialLabStage
var _fixture: Node3D
var _catalog := MaterialCatalog.new()

func _initialize() -> void:
	_run.call_deferred()

func _parse() -> bool:
	for argument: String in OS.get_cmdline_user_args():
		match argument:
			"--short":
				_short = true
				_warmup = 12
				_samples = 24
				_repetitions = 1
			"--allow-software":
				_allow_software = true
			"--reverse":
				_reverse = true
			_:
				if argument.begins_with("--output="):
					_output = argument.trim_prefix("--output=")
					if _output.is_empty():
						return _fail("Empty output path")
				else:
					return _fail("Unknown argument: " + argument)
	if _output.is_empty():
		_output = "res://.godot/material-qualification-%d" % int(Time.get_unix_time_from_system())
	return true

func _fail(message: String) -> bool:
	push_error("MATERIAL QUALIFICATION: " + message)
	return false

func _software() -> bool:
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU:
		return true
	for marker: String in ["llvmpipe", "lavapipe", "swiftshader", "software", "softpipe",
			"basic render", "warp", "swrast", "cpu"]:
		if adapter.contains(marker):
			return true
	return false

func _check_backend() -> bool:
	if DisplayServer.get_name() == "headless":
		return _fail("Headless has no actual rendering; refused")
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		return _fail("Forward+ required for comparable GPU timing")
	for argument: String in OS.get_cmdline_args():
		if argument.begins_with("--fixed-fps") or argument == "--disable-render-loop":
			return _fail("Synthetic clock or disabled render loop refused")
	if Engine.time_scale != 1.0:
		return _fail("Real-time engine clock required")
	if _software() and not _allow_software:
		return _fail("Software renderer refused; --allow-software is smoke evidence only")
	return true

func _setup() -> void:
	# Session-only pacing; no saved player settings or project settings writes.
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(640, 360)
	root.disable_3d = true
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_stage = STAGE.new()
	_viewport.add_child(_stage)
	_stage.set_quality(2)
	# Present the same measured texture; root does only a small 2D copy.
	var preview := TextureRect.new()
	preview.texture = _viewport.get_texture()
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RenderingServer.viewport_set_measure_render_time(_viewport.get_viewport_rid(), true)

func _environment() -> Dictionary:
	return {
		"engine": Engine.get_version_info(),
		"os": OS.get_name(), "cpu": OS.get_processor_name(),
		"processor_count": OS.get_processor_count(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"adapter_vendor": RenderingServer.get_video_adapter_vendor(),
		"adapter_type": RenderingServer.get_video_adapter_type(),
		"adapter_api": RenderingServer.get_video_adapter_api_version(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"display": DisplayServer.get_name(),
		"software_detected": _software(),
		"viewport_px": [_viewport.size.x, _viewport.size.y],
		"render_texture_px": [_viewport.get_texture().get_width(), _viewport.get_texture().get_height()],
		"effective_3d_px": [roundi(_viewport.size.x * _viewport.scaling_3d_scale),
			roundi(_viewport.size.y * _viewport.scaling_3d_scale)],
		"scaling_3d_mode": _viewport.scaling_3d_mode,
		"scaling_3d_scale": _viewport.scaling_3d_scale,
		"msaa_3d": _viewport.msaa_3d,
		"screen_space_aa": _viewport.screen_space_aa,
		"taa": _viewport.use_taa,
		"window_px": [root.size.x, root.size.y],
		"vsync_mode": DisplayServer.window_get_vsync_mode(),
		"refresh_hz": DisplayServer.screen_get_refresh_rate(),
		"max_fps": Engine.max_fps,
		"physics_ticks_per_second": Engine.physics_ticks_per_second,
		"low_processor_usage_mode": OS.low_processor_usage_mode,
		"cmdline": OS.get_cmdline_args()
	}

func _cases() -> Array[Dictionary]:
	var cases: Array[Dictionary] = []
	for id: StringName in _catalog.ids():
		var entry := _catalog.entry(id)
		if entry.get("visual_kind") != "original":
			continue
		var modes: Array[String] = ["native", "macro"]
		if entry.get("pattern") == "structured":
			modes.append("pom")
		elif entry.get("pattern") == "organic":
			modes.append("stochastic")
		for mode: String in modes:
			cases.append({"label": "%s_%s_near" % [id, mode], "kind": "surface",
				"id": String(id), "mode": mode, "distance": "near",
				"shape": 6 if entry.get("family") == "terrain" or id == &"cobble_stone" else 4})
			if mode in ["native", "macro", "pom"] and entry.get("pattern") == "structured":
				cases.append({"label": "%s_%s_far" % [id, mode], "kind": "surface",
					"id": String(id), "mode": mode, "distance": "far",
					"shape": 6 if entry.get("family") == "terrain" or id == &"cobble_stone" else 4})
	if ResourceLoader.exists(ARCH_PATH) and ResourceLoader.exists(DETAILS_PATH):
		cases.append({"label": "facade_wear_zero", "kind": "facade", "wear": 0.0, "details": false})
		cases.append({"label": "facade_wear_only", "kind": "facade", "wear": 0.8, "details": false})
		cases.append({"label": "facade_wear_trim_decals", "kind": "facade", "wear": 0.8, "details": true})
	if ResourceLoader.exists(TERRAIN_PATH):
		cases.append({"label": "terrain_procedural", "kind": "terrain", "wetness": 0.0,
			"macro_strength": 0.14, "textured": false})
		if _terrain_maps_ready():
			cases.append({"label": "terrain_textured", "kind": "terrain", "wetness": 0.0,
				"macro_strength": 0.14, "textured": true})
	return cases

func _terrain_maps_ready() -> bool:
	for id: StringName in [&"soil_dry", &"rock_natural", &"sand_dry", &"grass_ground"]:
		if _catalog.entry(id).get("visual_kind") != "original":
			return false
		for name: String in ["albedo", "normal", "orm"]:
			if not ResourceLoader.exists("res://assets/materials/library/%s/%s.png" % [id, name], "Texture2D"):
				return false
	return true

func _clear_fixture() -> void:
	if is_instance_valid(_fixture):
		_stage.remove_child(_fixture)
		_fixture.queue_free()
		_fixture = null
	_stage.set_sample_visible(true)
	_stage.set_ground_visible(true)
	_stage.set_light(0)

func _configure_surface(case: Dictionary) -> bool:
	var id := StringName(case.id)
	var master := MaterialVisuals.load_master(_catalog, id) as ORMMaterial3D
	if master == null:
		return _fail("Missing original master: " + String(id))
	var base := MaterialVisuals.variant(master, 20.0, 1.0) as ORMMaterial3D
	base.uv1_triplanar = false
	var material: Material = base
	match String(case.mode):
		"macro", "stochastic":
			material = MaterialVisuals.variation(_catalog, id, base,
				1 if case.mode == "macro" else 2, 0.0, 0.14, 0.0)
		"pom":
			material = MaterialVisuals.parallax(_catalog, id, base, 1.0, 1.0, 24, 0.0, 0.14, 0.0)
	if material == null:
		return _fail("Unsupported material mode: " + String(case.label))
	_stage.set_shape(int(case.shape))
	_stage.set_ground_visible(int(case.shape) != 6)
	_stage.set_material(material)
	_stage.set_distance(1.0)
	_stage.set_floor_angle(35.0)
	if case.distance == "near":
		var target := Vector3.ZERO if int(case.shape) == 6 else Vector3(0, 2.0, 0)
		var offset := Vector3(0, 2.2, 3.2) if int(case.shape) == 6 else Vector3(2.2, 0.7, 3.2)
		_stage._camera.position = target + offset
		_stage._camera.look_at(target)
	case["extent_m"] = [20.0, 20.0]
	case["catalog_entry"] = _catalog.entry(id)
	case["tile_scale"] = base.uv1_scale.x
	case["normal_strength"] = 1.0
	case["ao_enabled"] = base.ao_enabled
	case["normal_enabled"] = base.normal_enabled
	case["native_roughness_factor"] = base.roughness
	case["native_metallic_factor"] = base.metallic
	case["tint"] = str(base.albedo_color)
	case["uv_offset"] = str(base.uv1_offset)
	case["uv_triplanar"] = base.uv1_triplanar
	case["shader"] = material.shader.resource_path if material is ShaderMaterial else "native_orm"
	case["wetness"] = 0.0
	case["macro_strength"] = 0.0 if case.mode == "native" else 0.14
	case["stone_strength"] = 0.0
	case["pom_max_steps"] = 24 if case.mode == "pom" else 0
	case["pom_relief_strength"] = 1.0 if case.mode == "pom" else 0.0
	case["texture_paths"] = [base.albedo_texture.resource_path, base.normal_texture.resource_path,
		base.orm_texture.resource_path]
	if case.mode == "pom":
		case.texture_paths.append("res://assets/materials/library/%s/depth.png" % id)
	var hashes := {}
	for path: String in case.texture_paths:
		hashes[path] = FileAccess.get_sha256(path)
	case["source_sha256"] = hashes
	return true

func _configure_fixture(case: Dictionary) -> bool:
	_stage.set_sample_visible(false)
	_stage.set_ground_visible(case.kind == "facade")
	if case.kind == "facade":
		var architecture: GDScript = load(ARCH_PATH)
		_fixture = architecture.call("build", float(case.wear)) as Node3D
		if _fixture == null:
			return _fail("Facade build failed")
		if bool(case.details):
			var details: GDScript = load(DETAILS_PATH)
			if details.call("decorate", _fixture) == null:
				return _fail("Facade decoration failed")
		_stage._camera.position = Vector3(0, 1.6, 8.0)
		_stage._camera.look_at(Vector3(0, 1.5, 0))
		case["extent_m"] = [8.0, 3.0]
	else:
		var terrain: GDScript = load(TERRAIN_PATH)
		var builder := "build_textured" if bool(case.textured) else "build"
		_fixture = terrain.call(builder, float(case.wetness), float(case.macro_strength)) as Node3D
		if _fixture == null:
			return _fail("Terrain build failed")
		_stage._camera.position = Vector3(0, 9.0, 12.0)
		_stage._camera.look_at(Vector3.ZERO)
		case["extent_m"] = [16.0, 16.0]
		case["fixture_note"] = "Four-chunk original texture blend" if case.textured else "Procedural reference; not textured terrain budget"
	_stage.add_child(_fixture)
	return true

func _configure(case: Dictionary) -> bool:
	_clear_fixture()
	var ok := _configure_surface(case) if case.kind == "surface" else _configure_fixture(case)
	case["camera_position"] = str(_stage._camera.position)
	case["camera_rotation"] = str(_stage._camera.rotation)
	case["camera_fov"] = _stage._camera.fov
	case["light"] = "direct sunlight"
	case["quality"] = "high, scale 1, MSAA 2x, shadows on"
	return ok

func _pipeline() -> Array[int]:
	var counters: Array[int] = []
	for counter: int in PIPELINE_COUNTERS:
		counters.append(RenderingServer.get_rendering_info(counter))
	return counters

func _frame_values(interval_ms: float) -> Dictionary:
	var rid := _viewport.get_viewport_rid()
	return {"frame_ms": interval_ms,
		"viewport_gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(rid),
		"viewport_cpu_ms": RenderingServer.viewport_get_measured_render_time_cpu(rid),
		"visible_draws": RenderingServer.viewport_get_render_info(rid,
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"shadow_draws": RenderingServer.viewport_get_render_info(rid,
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"engine_video_memory_mib": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0}

func _summarize(frames: Array[Dictionary]) -> Dictionary:
	var result := {}
	for metric: String in METRICS:
		var values: Array[float] = []
		var zero_count := 0
		var unavailable_count := 0
		for frame: Dictionary in frames:
			if frame[metric] == null:
				unavailable_count += 1
				continue
			var value := float(frame[metric])
			if not is_finite(value) or value < 0:
				unavailable_count += 1
				continue
			zero_count += int(value == 0.0)
			if value == 0.0 and metric in ["viewport_gpu_ms", "viewport_cpu_ms"]:
				unavailable_count += 1
				continue
			values.append(value)
		values.sort()
		if values.is_empty():
			result[metric] = {"available": false, "valid_count": 0, "zero_count": zero_count,
				"unavailable_count": unavailable_count}
			continue
		result[metric] = {"available": true, "valid_count": values.size(), "zero_count": zero_count,
			"unavailable_count": unavailable_count,
			"p50": values[ceili(0.50 * values.size()) - 1],
			"p95": values[ceili(0.95 * values.size()) - 1],
			"p99": values[ceili(0.99 * values.size()) - 1], "max": values.back()}
	return result

func _measure(case: Dictionary, repetition: int) -> Dictionary:
	await RenderingServer.frame_post_draw
	var previous := Time.get_ticks_usec()
	var before := _pipeline()
	if not _configure(case):
		return {}
	var configured := Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	var first := Time.get_ticks_usec()
	var cold := _frame_values(float(first - previous) / 1000.0)
	cold["configuration_cpu_ms"] = float(configured - previous) / 1000.0
	cold["post_configuration_to_post_draw_ms"] = float(first - configured) / 1000.0
	cold["pipeline_before"] = before
	cold["pipeline_after"] = _pipeline()
	for index: int in _warmup:
		await RenderingServer.frame_post_draw
	var pipeline_warm := _pipeline()
	var frames: Array[Dictionary] = []
	previous = Time.get_ticks_usec()
	for index: int in _samples:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var frame := _frame_values(float(now - previous) / 1000.0)
		previous = now
		# Invalid metrics are explicitly null in JSON, never silently zeroed.
		for metric: String in METRICS:
			if not is_finite(float(frame[metric])) or float(frame[metric]) < 0:
				frame[metric] = null
		frames.append(frame)
	var summary := _summarize(frames)
	return {"repetition": repetition, "settings": case.duplicate(true),
		"first_frame_transition": cold, "pipeline_after_warmup": pipeline_warm,
		"pipeline_after_samples": _pipeline(), "frames": frames, "summary": summary,
		"display_after": _environment()}

func _write(report: Dictionary) -> bool:
	var file := FileAccess.open(_output + "/results.json", FileAccess.WRITE)
	if file == null:
		return _fail("Cannot open results.json")
	file.store_string(JSON.stringify(report, "\t"))
	var error := file.get_error()
	file.close()
	return error == OK or _fail("Cannot write results.json")

func _run() -> void:
	if not _parse() or not _check_backend() or _catalog.load_catalog() != OK:
		quit(1)
		return
	var absolute := ProjectSettings.globalize_path(_output)
	if DirAccess.dir_exists_absolute(absolute) or DirAccess.make_dir_recursive_absolute(absolute) != OK:
		_fail("Output directory exists or cannot be created: " + absolute)
		quit(1)
		return
	_setup()
	await RenderingServer.frame_post_draw
	var environment := _environment()
	if _viewport.size != SIZE or _viewport.get_texture().get_size() != Vector2(SIZE) \
			or not is_equal_approx(_viewport.scaling_3d_scale, 1.0):
		_fail("Effective viewport is not 1920x1080")
		quit(1)
		return
	var cases := _cases()
	var report := {"schema": 1, "complete": false, "environment": environment,
		"warmup_frames": _warmup, "samples_per_repetition": _samples, "repetitions": _repetitions,
		"short": _short, "allow_software": _allow_software, "reverse_initial_order": _reverse,
		"evidence_kind": "software_smoke" if _software() else ("hardware_smoke" if _short else "hardware_measurement"),
		"pipeline_counter_order": ["canvas", "mesh", "surface", "draw", "specialization"],
		"textured_terrain_available": _terrain_maps_ready(),
		"limitations": ["First-frame transition includes scene setup and may reuse driver caches; GPU counters can lag.",
			"Frame interval includes presentation, compositor pacing, measurement overhead and engine processing.",
			"Viewport render times are engine-reported; zero and invalid timing samples are excluded from timing percentiles and counted. Raw invalid samples are null.",
			"Video memory is renderer-wide engine accounting, not total system VRAM or per-case allocation.",
			"Cases share caches; alternating order, separate fresh-process runs and hardware isolation recommended.",
			"No automatic budget pass; inspect actual timing validity, caps and workload before qualification."],
		"runs": []}
	var valid := not cases.is_empty()
	for repetition: int in _repetitions:
		var ordered := cases.duplicate(true)
		if _reverse != (repetition % 2 == 1):
			ordered.reverse()
		for case: Dictionary in ordered:
			print("MATERIAL QUALIFICATION ", repetition + 1, "/", _repetitions, " ", case.label)
			var result := await _measure(case, repetition + 1)
			if result.is_empty():
				valid = false
				break
			report.runs.append(result)
			if _viewport.size != SIZE or _viewport.get_texture().get_size() != Vector2(SIZE) \
					or _viewport.scaling_3d_scale != 1.0:
				valid = false
				break
		if not valid:
			break
	report.complete = valid
	var written := _write(report)
	print("MATERIAL QUALIFICATION complete=", valid and written, " output=", absolute)
	quit(0 if valid and written else 1)
