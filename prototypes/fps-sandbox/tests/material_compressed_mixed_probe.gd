extends SceneTree
## Standalone mixed-material benchmark; run each mode in a separate process.
## Depth is resident but not sampled, matching the native triplanar PBR baseline.
const MANIFEST := "res://review_manifest.json"
const SIZE := Vector2i(1920, 1080)
const WARMUP := 60
const SAMPLES := 180
const MAPS := ["albedo.png", "normal.png", "orm.png", "depth.png"]
const IDS := ["concrete_smooth", "concrete_rough", "asphalt_road", "soil_dry",
	"rock_natural", "sand_dry", "grass_ground", "steel_plate", "steel_corroded",
	"aluminum_painted", "carbon_composite", "technical_polymer", "wood_oak",
	"leather", "fabric_technical"]
const METRICS := ["frame_ms", "gpu_ms", "cpu_ms", "visible_draws", "shadow_draws",
	"visible_primitives", "engine_video_bytes", "engine_texture_bytes"]
const CAPTURE_POSES := [0, 60, 120]

const LEGACY_IDS := ["brick_red","cobble_stone","plaster_aged"]
var _mode := ""
var _tag := ""
var _architecture := false
var _patterns: Dictionary = {}
var _viewport: SubViewport
var _camera: Camera3D
var _world: Node3D
var _materials: Dictionary = {}
var _textures: Array[Texture2D] = []
var _payload: Array[Dictionary] = []
var _mesh_count := 0


func _initialize() -> void:
	_run.call_deferred()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func _parse() -> bool:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [2,4] or args[0] != "--mode" or args[1] not in ["compressed", "raw"]:
		return false
	_mode = args[1]
	if args.size() == 4:
		if args[2] != "--tag" or RegEx.create_from_string("^[a-zA-Z0-9_-]{1,32}$").search(args[3]) == null:
			return false
		_tag = "_" + args[3]
	for arg: String in OS.get_cmdline_args():
		if arg.begins_with("--fixed-fps") or arg == "--disable-render-loop":
			return false
	return DisplayServer.get_name() != "headless" \
		and RenderingServer.get_current_rendering_method() == "forward_plus" \
		and RenderingServer.get_video_adapter_type() != RenderingDevice.DEVICE_TYPE_CPU


func _output(suffix: String) -> String:
	return "res://mixed_" + _mode + _tag + "_" + suffix


func _load_texture(mid: String, key: String, entry: Dictionary, dimension: int) -> Texture2D:
	var path := "res://textures/" + mid + "/" + key
	if entry.get("path") != path.trim_prefix("res://") \
			or FileAccess.get_sha256(path) != entry.get("sha256"):
		return null
	var texture: Texture2D
	var pixels: Image
	if _mode == "compressed":
		texture = ResourceLoader.load(path, "CompressedTexture2D", ResourceLoader.CACHE_MODE_IGNORE) as CompressedTexture2D
		if texture == null:
			return null
		pixels = texture.get_image()
	else:
		pixels = Image.load_from_file(path)
		if pixels == null or pixels.is_empty():
			return null
		if pixels.generate_mipmaps(key == "normal.png") != OK:
			return null
		texture = ImageTexture.create_from_image(pixels)
	if pixels == null or pixels.get_size() != Vector2i(dimension, dimension) \
			or not pixels.has_mipmaps() or pixels.get_mipmap_count() != int(log(float(dimension)) / log(2.0) + 0.5):
		return null
	if pixels.is_compressed() != (_mode == "compressed" and key != "depth.png"):
		return null
	_payload.append({"id": mid, "map": key, "sha256": entry["sha256"],
		"format": pixels.get_format(), "payload_bytes": pixels.get_data().size(),
		"mip_levels": pixels.get_mipmap_count() + 1, "sampled_by_material": key != "depth.png"})
	_textures.append(texture)
	return texture


func _load_material(entry: Dictionary) -> bool:
	var mid: String = entry.get("id", "")
	if (mid not in IDS and not (_architecture and mid in LEGACY_IDS)) or _materials.has(mid):
		return false
	var tile: Array = entry.get("tile_meters", [])
	if tile.size() != 2 or float(tile[0]) <= 0.0 or tile[0] != tile[1]:
		return false
	var size: Array = entry.get("runtime_size",[1024,1024])
	if size.size() != 2 or float(size[0]) not in [1024.0, 2048.0] or float(size[0]) != float(size[1]):
		return false
	var maps: Dictionary = entry.get("maps", {})
	var loaded: Dictionary = {}
	for key: String in MAPS:
		if not maps.has(key):
			return false
		var texture := _load_texture(mid, key, maps[key], int(size[0]))
		if texture == null:
			return false
		loaded[key] = texture
	var material := ORMMaterial3D.new()
	material.albedo_texture = loaded["albedo.png"]
	material.orm_texture = loaded["orm.png"]
	material.metallic = 1.0
	material.roughness = 1.0
	material.ao_enabled = true
	material.normal_enabled = true
	material.normal_texture = loaded["normal.png"]
	material.uv1_scale = Vector3.ONE / float(tile[0])
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	if _architecture:
		var pattern: String = entry.get("pattern","organic")
		if pattern not in ["organic","directional","structured"]:
			return false
		_patterns[mid] = pattern
		if pattern != "organic":
			material.uv1_triplanar = false
			material.uv1_world_triplanar = false
		if mid == "steel_plate":
			material.anisotropy_enabled = true
			material.anisotropy = 0.65
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_materials[mid] = material
	return true


func _box(mid: String, position: Vector3, dimensions: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var instance := MeshInstance3D.new()
	if _architecture and _patterns[mid] != "organic":
		# UVs in metres on every face, with tangents recomputed for the new mapping.
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs := PackedVector2Array()
		for i in vertices.size():
			var n := normals[i]
			var v := vertices[i]
			var axis_u := Vector3.RIGHT if absf(n.x) < 0.5 else Vector3.FORWARD
			var axis_v := n.cross(axis_u)
			uvs.append(Vector2(v.dot(axis_u), -v.dot(axis_v)))
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TANGENT] = null
		var metric := ArrayMesh.new()
		metric.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var surface := SurfaceTool.new()
		surface.create_from(metric,0)
		surface.generate_tangents()
		instance.mesh = surface.commit()
	else:
		instance.mesh = mesh
	instance.material_override = _materials[mid]
	instance.position = position
	_world.add_child(instance)
	_mesh_count += 1


func _build_geometry() -> void:
	# A 40 m road, four adjacent terrain strips, two concrete enclosure walls.
	_box("asphalt_road", Vector3(0, -0.15, 0), Vector3(6, 0.3, 40))
	for row: int in 2:
		var z := -10.0 + 20.0 * row
		_box("soil_dry" if row == 0 else "grass_ground", Vector3(-6.5, -0.15, z), Vector3(7, 0.3, 20))
		_box("sand_dry" if row == 0 else "rock_natural", Vector3(6.5, -0.15, z), Vector3(7, 0.3, 20))
	_box("concrete_rough", Vector3(-10.2, 1.7, 0), Vector3(0.4, 3.4, 40))
	_box("concrete_smooth", Vector3(10.2, 1.7, 0), Vector3(0.4, 3.4, 40))
	_box("concrete_smooth", Vector3(0, 1.7, -20.2), Vector3(20.8, 3.4, 0.4))
	_box("concrete_rough", Vector3(0, 1.7, 20.2), Vector3(20.8, 3.4, 0.4))
	# Alternating equipment housings, panels and seats, repeated along the road.
	for row: int in 4:
		var z := -15.0 + row * 10.0
		_box("steel_plate", Vector3(-5.0, 0.8, z), Vector3(2.0, 1.6, 2.4))
		_box("steel_corroded", Vector3(-7.8, 0.65, z + 2.5), Vector3(1.6, 1.3, 1.8))
		_box("aluminum_painted", Vector3(5.0, 0.9, z), Vector3(1.8, 1.8, 2.0))
		_box("carbon_composite", Vector3(5.0, 1.85, z), Vector3(1.9, 0.1, 2.1))
		_box("technical_polymer", Vector3(-5.0, 1.75, z), Vector3(1.8, 0.3, 2.0))
		_box("wood_oak", Vector3(7.5, 0.45, z + 3.0), Vector3(1.8, 0.9, 1.0))
		_box("leather", Vector3(7.5, 0.98, z + 3.0), Vector3(1.8, 0.16, 1.0))
		_box("fabric_technical", Vector3(7.5, 1.35, z + 3.42), Vector3(1.8, 0.7, 0.16))


func _build_architecture() -> void:
	# Two masonry structures and a paved sidewalk; deliberately simple geometry.
	for z: float in [-10.0,10.0]:
		_box("brick_red",Vector3(-8.8,1.5,z),Vector3(0.35,3.0,6.0))
		_box("plaster_aged",Vector3(-6.0,1.5,z+3.0),Vector3(5.6,3.0,0.35))
		_box("cobble_stone",Vector3(3.55,0.02,z),Vector3(1.0,0.08,18.0))


func _build_scene() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(640, 360)
	root.disable_3d = true
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.scaling_3d_scale = 1.0
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.use_taa = false
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	root.add_child(_viewport)
	_world = Node3D.new()
	_world.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_viewport.add_child(_world)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.48, 0.57, 0.67)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.80, 0.86, 0.94)
	environment.ambient_light_energy = 0.65
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_world.add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	_world.add_child(sun)
	_build_geometry()
	if _architecture:
		_build_architecture()
	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.near = 0.08
	_camera.far = 80.0
	_world.add_child(_camera)
	_camera.make_current()
	var preview := TextureRect.new()
	preview.texture = _viewport.get_texture()
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RenderingServer.viewport_set_measure_render_time(_viewport.get_viewport_rid(), true)


func _pose(index: int) -> void:
	var t := TAU * float(index) / SAMPLES
	var position := Vector3(2.4 * sin(t), 1.8 + 0.35 * cos(2.0*t), 16.0 * cos(t))
	_camera.position = position
	_camera.look_at(Vector3(-3.0*sin(t), 0.9, position.z * 0.38 + 2.0*sin(t)))


func _measure() -> Array[Dictionary]:
	for i: int in WARMUP:
		_pose(roundi(float(i)*SAMPLES/WARMUP))
		await RenderingServer.frame_post_draw
	var frames: Array[Dictionary] = []
	var rid := _viewport.get_viewport_rid()
	var previous := Time.get_ticks_usec()
	for i: int in SAMPLES:
		_pose(i)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frames.append({"frame_ms": (now-previous)/1000.0,
			"gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(rid),
			"cpu_ms": RenderingServer.viewport_get_measured_render_time_cpu(rid),
			"visible_draws": RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			"shadow_draws": RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			"visible_primitives": RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			"engine_video_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
			"engine_texture_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)})
		previous = now
	return frames


func _summary(frames: Array[Dictionary]) -> Dictionary:
	var result: Dictionary = {}
	for key: String in METRICS:
		var values: Array[float] = []
		for frame: Dictionary in frames:
			var value := float(frame[key])
			if is_finite(value) and value >= 0.0 and (key not in ["gpu_ms","cpu_ms"] or value > 0.0):
				values.append(value)
		values.sort()
		var stats: Dictionary = {"valid": values.size()}
		if not values.is_empty():
			for q: float in [0.5, 0.95, 0.99]:
				stats["p%d" % roundi(q*100.0)] = values[ceili(q*values.size())-1]
			stats["max"] = values.back()
		result[key] = stats
	return result


func _capture() -> Array[String]:
	var paths: Array[String] = []
	for index: int in CAPTURE_POSES:
		_pose(index)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := _viewport.get_texture().get_image()
		var path := _output("pose_%03d.png" % index)
		if image == null or image.get_size() != SIZE or image.save_png(path) != OK:
			return []
		paths.append(path)
	return paths


func _run() -> void:
	if not _parse() or not FileAccess.file_exists(MANIFEST):
		_fail("Run in isolated Forward+ review project with -- --mode compressed|raw")
		return
	if FileAccess.file_exists(_output("report.json")):
		_fail("Report already exists")
		return
	for index: int in CAPTURE_POSES:
		if FileAccess.file_exists(_output("pose_%03d.png" % index)):
			_fail("Capture already exists")
			return
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if not manifest is Dictionary or manifest.get("contract") != "compressed-review-project-v1":
		_fail("Unknown review project")
		return
	_architecture = manifest["materials"].size() == 18
	for entry: Dictionary in manifest["materials"]:
		if not _load_material(entry):
			_fail("Invalid texture/material: " + str(entry.get("id")))
			return
	var count := IDS.size() + (LEGACY_IDS.size() if _architecture else 0)
	if _materials.size() != count or _payload.size() != count*MAPS.size():
		_fail("Incomplete material selection")
		return
	_build_scene()
	var frames := await _measure()
	var summary := _summary(frames)
	if int(summary["gpu_ms"]["valid"]) != SAMPLES or int(summary["cpu_ms"]["valid"]) != SAMPLES:
		_fail("Incomplete viewport timing samples")
		return
	var captures := await _capture()
	if captures.size() != CAPTURE_POSES.size():
		_fail("Capture failed")
		return
	var payload_bytes := 0
	var sampled_bytes := 0
	for entry: Dictionary in _payload:
		payload_bytes += int(entry["payload_bytes"])
		if entry["sampled_by_material"]:
			sampled_bytes += int(entry["payload_bytes"])
	var report := {"completed": true, "mode": _mode, "tag": _tag, "architecture": _architecture, "manifest_sha256": FileAccess.get_sha256(MANIFEST),
		"adapter": RenderingServer.get_video_adapter_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"engine": Engine.get_version_info(), "resolution": [SIZE.x, SIZE.y], "warmup": WARMUP,
		"samples": SAMPLES, "mesh_instances": _mesh_count, "material_count": _materials.size(),
		"texture_payload_bytes": payload_bytes, "sampled_texture_payload_bytes": sampled_bytes,
		"texture_payload": _payload, "summary": summary, "frames": frames, "captures": captures,
		"qualification": ("Mixed architectural metric UV PBR, structured/directional UV and organic triplanar; " if _architecture else "Mixed native triplanar PBR baseline; ") + "depth resident but not sampled. Image mip payload is not total VRAM. Separate processes; capture after timing."}
	var file := FileAccess.open(_output("report.json"), FileAccess.WRITE)
	if file == null:
		_fail("Cannot write benchmark report")
		return
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	print("MIXED ", _mode, " ", summary["gpu_ms"], " payload=", payload_bytes)
	quit(0)
