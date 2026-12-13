extends SceneTree
## Actual authored ArenaLab geometry, extracted from PackedScene state without
## instantiating gameplay scripts, players, AI, physics collision or network nodes.
const ARENA := "res://labs/arena_lab/arena_lab.tscn"
const PAD := "res://labs/arena_lab/arena_jump_pad.tscn"
const ARENA_SHA := "e5982175e5d3e11dddb9a762e4410f34a4131bd880840e359a2f5458c3c874a3"
const PAD_SHA := "dfc47fad0f1469317840fb47f41626badec4a1a7dbde6f657ed0ce4208ecd254"
const REVIEW := "res://.godot/material-compressed-review/run04-final18"
const MANIFEST_SHA := "02cb89d3c3cae9af9ca73ee4883cc8d090a1456faeab932c6b6cb5a02d5b7e53"
const MAPS := ["albedo.png", "normal.png", "orm.png"]
const SIZE := Vector2i(1920, 1080)
const WARMUP := 60
const SAMPLES := 180
const POSES := [0, 45, 90, 135]
const VISUAL_TYPES := ["Node3D", "CSGBox3D", "MeshInstance3D", "WorldEnvironment", "DirectionalLight3D", "Label3D", "OmniLight3D"]
const VISUAL_PROPERTIES := ["transform", "position", "rotation", "rotation_degrees", "scale", "visible",
	"size", "material", "mesh", "material_override", "environment", "light_color", "light_energy",
	"shadow_enabled", "directional_shadow_max_distance", "omni_range", "text", "font_size",
	"pixel_size", "modulate", "billboard", "cast_shadow"]
const STAT_KEYS := ["frame_ms", "gpu_ms", "cpu_ms", "visible_draws", "shadow_draws", "visible_primitives"]
var _materials: Dictionary = {}
var _selection: Dictionary = {}
var _surface_rows: Array[Dictionary] = []
var _textures: Array[Dictionary] = []
var _viewport: SubViewport
var _camera: Camera3D
var _verify_only := false
var _out := ""
var _mode := "compressed"


func _initialize() -> void:
	_run.call_deferred()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func _parse() -> bool:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		match args[i]:
			"--verify-only":
				_verify_only = true
			"--out":
				i += 1
				if i >= args.size():
					return false
				_out = args[i]
			"--mode":
				i += 1
				if i >= args.size():
					return false
				_mode = args[i]
			_:
				return false
		i += 1
	if _mode not in ["compressed", "raw"]:
		return false
	if _verify_only:
		return true
	if _out.begins_with("res://"):
		_out = _out.trim_prefix("res://")
	if not _out.begins_with(".godot/material-gameplay-review/") or ".." in _out or _out.ends_with("/"):
		return false
	_out = "res://" + _out
	for arg: String in OS.get_cmdline_args():
		if arg.begins_with("--fixed-fps") or arg == "--disable-render-loop":
			return false
	return DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus" \
		and RenderingServer.get_video_adapter_type() != RenderingDevice.DEVICE_TYPE_CPU


func _verify_selection() -> bool:
	var path := REVIEW + "/review_manifest.json"
	if FileAccess.get_sha256(path) != MANIFEST_SHA:
		return false
	var report: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not report is Dictionary or report.get("contract") != "compressed-review-project-v1" or report["materials"].size() != 18:
		return false
	for entry: Dictionary in report["materials"]:
		var id: String = entry["id"]
		if _selection.has(id):
			return false
		for key: String in ["albedo.png", "normal.png", "orm.png", "depth.png"]:
			var row: Dictionary = entry["maps"][key]
			if row["path"] != "textures/" + id + "/" + key or FileAccess.get_sha256(REVIEW + "/" + row["path"]) != row["sha256"]:
				return false
		_selection[id] = entry
	return true


func _material_id(identity: String, path: String) -> String:
	match identity:
		"Asphalt":
			return "asphalt_road"
		"Concrete":
			return "concrete_smooth" if path.begins_with("Warehouse/") else "concrete_rough"
		"Roof":
			return "concrete_smooth"
		"Steel":
			return "steel_plate"
		"Cover":
			return "wood_oak" if "Crate" in path else "concrete_rough"
		"Body":
			return "aluminum_painted"
	return ""


func _texture(entry: Dictionary, key: String) -> Texture2D:
	var row: Dictionary = entry["maps"][key]
	var texture: Texture2D
	var image: Image
	if _mode == "compressed":
		var ending := ".s3tc.ctex" if key == "normal.png" else ".bptc.ctex"
		var artifact := ""
		for candidate: String in row["expected_import_files"]:
			if candidate.ends_with(ending):
				artifact = REVIEW + "/" + candidate.trim_prefix("res://")
		if artifact.is_empty() or not FileAccess.file_exists(artifact):
			return null
		var native := CompressedTexture2D.new()
		if native.load(artifact) != OK:
			return null
		texture = native
		image = texture.get_image()
	else:
		image = Image.load_from_file(REVIEW + "/" + row["path"])
		if image == null or image.is_empty() or image.generate_mipmaps(key == "normal.png") != OK:
			return null
		texture = ImageTexture.create_from_image(image)
	var expected: Array = entry["runtime_size"]
	if image == null or image.get_size() != Vector2i(int(expected[0]), int(expected[1])) \
			or not image.has_mipmaps() or image.is_compressed() != (_mode == "compressed"):
		return null
	_textures.append({"id":entry["id"], "map":key, "sha256":row["sha256"],
		"format":image.get_format(), "payload_bytes":image.get_data().size()})
	return texture


func _candidate(id: String) -> ORMMaterial3D:
	if _materials.has(id):
		return _materials[id]
	if not _selection.has(id):
		return null
	var entry: Dictionary = _selection[id]
	var maps: Dictionary = {}
	for key: String in MAPS:
		var texture := _texture(entry, key)
		if texture == null:
			return null
		maps[key] = texture
	var tile: Array = entry["tile_meters"]
	if tile.size() != 2 or float(tile[0]) <= 0.0 or tile[0] != tile[1]:
		return null
	var material := ORMMaterial3D.new()
	material.albedo_texture = maps["albedo.png"]
	material.orm_texture = maps["orm.png"]
	material.normal_texture = maps["normal.png"]
	material.ao_enabled = true
	material.normal_enabled = true
	material.roughness = 1.0
	material.metallic = 1.0
	material.uv1_scale = Vector3.ONE / float(tile[0])
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_materials[id] = material
	return material


func _assign(node: Node, path: String) -> bool:
	var original: Material
	if node is CSGBox3D:
		original = node.material
		node.use_collision = false
	elif node is MeshInstance3D:
		original = node.material_override
		if original == null and node.mesh != null and node.mesh.get_surface_count() == 1:
			original = node.mesh.surface_get_material(0)
	else:
		return true
	if original == null:
		return false
	var identity := original.resource_path.get_slice("::", 1)
	var id := _material_id(identity, path)
	if id.is_empty() and identity not in ["West", "East", "Lane", "Stripe"]:
		push_error("Unexpected authored surface " + path + ": " + identity)
		return false
	var row := {"node":path, "authored_material":identity, "candidate":id,
		"preserved":id.is_empty()}
	if not id.is_empty():
		if not _selection.has(id):
			return false
		row["revision"] = _selection[id]["revision"]
		row["tile_meters"] = _selection[id]["tile_meters"]
		if not _verify_only:
			var replacement := _candidate(id)
			if replacement == null:
				return false
			if node is CSGBox3D:
				node.material = replacement
			else:
				node.material_override = replacement
	_surface_rows.append(row)
	return true


func _copy_properties(state: SceneState, index: int, node: Node) -> void:
	for p: int in state.get_node_property_count(index):
		var key := String(state.get_node_property_name(index, p))
		if key in VISUAL_PROPERTIES:
			node.set(key, state.get_node_property_value(index, p))


func _extract(scene: PackedScene, prefix: String) -> Node3D:
	var state := scene.get_state()
	var result := Node3D.new()
	result.name = state.get_node_name(0)
	_copy_properties(state, 0, result)
	var nodes: Dictionary = {".":result}
	for i: int in range(1, state.get_node_count()):
		var path := str(state.get_node_path(i))
		var parent_path := str(state.get_node_path(i, true))
		if not nodes.has(parent_path):
			continue
		var kind := String(state.get_node_type(i))
		var child: Node
		var subscene := state.get_node_instance(i)
		if subscene != null:
			if subscene.resource_path != PAD:
				continue
			child = _extract(subscene, prefix + path + "/")
		elif kind in VISUAL_TYPES:
			child = ClassDB.instantiate(kind) as Node
		else:
			continue
		if child == null:
			result.free()
			return null
		child.name = state.get_node_name(i)
		_copy_properties(state, i, child)
		nodes[parent_path].add_child(child)
		nodes[path] = child
		if not _assign(child, prefix + path):
			result.free()
			return null
	return result


func _pose(index: int) -> void:
	var t := TAU * float(index) / SAMPLES
	var p := Vector3(15.0 * sin(t), 4.6 + 0.7*cos(2.0*t), 11.0*cos(t))
	_camera.position = p
	_camera.look_at(Vector3(0, 1.4, 0))


func _summary(frames: Array[Dictionary]) -> Dictionary:
	var result := {}
	for key: String in STAT_KEYS:
		var values: Array[float] = []
		for frame: Dictionary in frames:
			var value := float(frame[key])
			if is_finite(value) and value >= 0.0 and (key not in ["gpu_ms","cpu_ms"] or value > 0.0):
				values.append(value)
		values.sort()
		var stats := {"valid":values.size()}
		if not values.is_empty():
			for q: float in [0.5, 0.95, 0.99]:
				stats["p%d" % roundi(q*100.0)] = values[ceili(q*values.size())-1]
			stats["max"] = values.back()
		result[key] = stats
	return result


func _run() -> void:
	if not _parse() or not _verify_selection() or FileAccess.get_sha256(ARENA) != ARENA_SHA or FileAccess.get_sha256(PAD) != PAD_SHA:
		_fail("Expected pinned arena + final run04 selection; use --verify-only or --out .godot/material-gameplay-review/<fresh>")
		return
	var source := load(ARENA) as PackedScene
	var arena := _extract(source, "")
	if arena == null or _surface_rows.is_empty():
		_fail("Static arena extraction failed")
		return
	var applied := 0
	var used := {}
	for row: Dictionary in _surface_rows:
		if not row["preserved"]:
			applied += 1
			used[row["candidate"]] = true
	if applied == 0 or used.size() < 5:
		arena.free()
		_fail("Incomplete arena material mapping")
		return
	if _verify_only:
		print("VERIFIED authored arena surfaces=", _surface_rows.size(), " mapped=", applied, " candidate IDs=", used.keys())
		arena.free()
		quit(0)
		return
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(_out)) or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out)) != OK:
		arena.free()
		_fail("Expected fresh output directory")
		return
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
	root.add_child(_viewport)
	_viewport.add_child(arena)
	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.far = 120.0
	arena.add_child(_camera)
	_camera.make_current()
	var preview := TextureRect.new()
	preview.texture = _viewport.get_texture()
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rid := _viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for i: int in WARMUP:
		_pose(i * 3)
		await RenderingServer.frame_post_draw
	var frames: Array[Dictionary] = []
	var previous := Time.get_ticks_usec()
	for i: int in SAMPLES:
		_pose(i)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frames.append({"frame_ms":(now-previous)/1000.0,
			"gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(rid),
			"cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(rid),
			"visible_draws":RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			"shadow_draws":RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			"visible_primitives":RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)})
		previous = now
	var summary := _summary(frames)
	if summary["gpu_ms"]["valid"] != SAMPLES or summary["cpu_ms"]["valid"] != SAMPLES:
		_fail("Incomplete render timing")
		return
	var captures: Array[String] = []
	for index: int in POSES:
		_pose(index)
		# Drain the render queue after the camera jump before reading back.
		for _settle in range(8):
			await process_frame
			await RenderingServer.frame_post_draw
		var path := _out.path_join("pose_%03d.png" % index)
		var image := _viewport.get_texture().get_image()
		if image == null or image.get_size() != SIZE or image.save_png(path) != OK:
			_fail("Capture failed")
			return
		captures.append(path)
	var report := {"completed":true, "scene":ARENA, "scene_sha256":ARENA_SHA, "pad_sha256":PAD_SHA,
		"manifest_sha256":MANIFEST_SHA, "mode":_mode, "adapter":RenderingServer.get_video_adapter_name(),
		"resolution":[SIZE.x,SIZE.y], "warmup":WARMUP, "samples":SAMPLES, "surfaces":_surface_rows,
		"used_candidate_ids":used.keys(), "mapped_surface_count":applied, "textures":_textures,
		"summary":summary, "frames":frames, "captures":captures,
		"qualification":"Static extraction of actual authored ArenaLab; native world-metric triplanar PBR, no gameplay actors, depth/parallax, collision or simulation. Material assignments are review-only artistic choices. Team/route/stripe colors retained."}
	var file := FileAccess.open(_out.path_join("report.json"), FileAccess.WRITE)
	if file == null:
		_fail("Report write failed")
		return
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	print("ARENA ", _mode, " mapped=", applied, " ", summary["gpu_ms"])
	quit(0)
