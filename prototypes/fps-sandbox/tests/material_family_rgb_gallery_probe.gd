extends SceneTree
## GPU-only review of explicitly supplied, staged family RGB candidates.
## Usage: -- res://.godot/input.json res://.godot/fresh_output
## Input: [{"id":"steel_plate","revision":"equipmentrgb_...","source_sha256":"..."}]
const SIZE := Vector2i(960, 540)
const MAX_ENTRIES := 32
const MAX_INPUT_BYTES := 32768
const WARMUP_FRAMES := 24
const CAPTURE_FRAMES := 6

var _viewport: SubViewport
var _stage: MaterialLabStage
var _output := ""
var _report: Dictionary = {}
var _sha_pattern := RegEx.create_from_string("^[0-9a-f]{64}$")
var _path_pattern := RegEx.create_from_string("^res://[.]godot/([a-zA-Z0-9_-]+/)*[a-zA-Z0-9_-]+([.][a-zA-Z0-9_-]+)?$")
var _revision_pattern := RegEx.create_from_string("^(organicrgb|equipmentrgb|terrainrgb|refinedrgb)_[0-9a-f]{12}$")


func _initialize() -> void:
	_run.call_deferred()


func _safe_path(path: String) -> bool:
	# All ancestors must already exist and must not be symlinks.
	if _path_pattern.search(path) == null:
		return false
	var parent := "res://"
	for component: String in path.trim_prefix("res://").get_base_dir().split("/", false):
		var dir := DirAccess.open(parent)
		if dir == null or dir.is_link(component) or not dir.dir_exists(component):
			return false
		parent = parent.path_join(component)
	var dir := DirAccess.open(parent)
	return dir != null and not dir.is_link(path.get_file())


func _write_report() -> bool:
	var tmp := _output.path_join("manifest.tmp")
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(_report, "\t") + "\n")
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	return ok and DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp),
		ProjectSettings.globalize_path(_output.path_join("manifest.json"))) == OK


func _fail(message: String) -> void:
	push_error(message)
	if not _report.is_empty():
		_report["completed"] = false
		_report["error"] = message
		if not _write_report():
			push_error("Cannot update incomplete gallery manifest")
	quit(1)


func _validate_entries(data: Variant, catalog: MaterialCatalog) -> bool:
	if not data is Array or data.is_empty() or data.size() > MAX_ENTRIES:
		return false
	var seen := {}
	for item: Variant in data:
		if not item is Dictionary or item.size() not in [3, 5]:
			return false
		for field: String in ["id", "revision", "source_sha256"]:
			if not item.get(field) is String:
				return false
		var id := StringName(item["id"])
		var profile := GeneratedPlasterPreview.rgb_profile(id)
		if not catalog.has(id) or profile.is_empty() or _revision_pattern.search(item["revision"]) == null:
			return false
		if (not item["revision"].begins_with(profile[4]) and not item["revision"].begins_with("refinedrgb_")) or _sha_pattern.search(item["source_sha256"]) == null:
			return false
		if item.size() == 5:
			if item["revision"].begins_with("refinedrgb_") or not item.get("baseline_revision") is String or not item.get("baseline_source_sha256") is String:
				return false
			if _revision_pattern.search(item["baseline_revision"]) == null or _sha_pattern.search(item["baseline_source_sha256"]) == null or item["baseline_revision"] == item["revision"]:
				return false
		var key := "%s/%s" % [id, item["revision"]]
		if seen.has(key):
			return false
		seen[key] = true
	return true


func _vector(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _color(c: Color) -> Array:
	return [c.r, c.g, c.b]


func _neutral_light() -> void:
	_stage.set_light(0)
	_stage._sun.light_color = Color.WHITE
	_stage._sun.light_energy = 1.4
	_stage._fill.light_energy = 0.0
	_stage._environment.ambient_light_color = Color.WHITE
	_stage._environment.ambient_light_energy = 0.65
	# Neutralize the sky as well: metallic surfaces reflect its radiance.
	_stage._sky.sky_top_color = Color(0.42, 0.42, 0.42)
	_stage._sky.sky_horizon_color = Color(0.77, 0.77, 0.77)
	_stage._sky.ground_bottom_color = Color(0.12, 0.12, 0.12)
	_stage._sky.ground_horizon_color = Color(0.44, 0.44, 0.44)


func _set_view(id: StringName, profile: Array, entry: Dictionary, wide: bool) -> Dictionary:
	var floor_surface: bool = entry.get("family") == "terrain" or id == &"asphalt_road"
	var landscape: bool = floor_surface or entry.get("family") == "architecture"
	var large := wide and landscape
	var extent := 20.0 if large else 2.0
	var shape := (6 if large else 5) if floor_surface else (4 if large else 1)
	_stage.set_shape(shape)
	var target := Vector3.ZERO if floor_surface else Vector3(0, 10.0 if large else 1.05, 0)
	var direction := Vector3(0, 0.65, 0.76) if floor_surface else Vector3(0.25, 0.08, 1.0)
	var distance := 12.0 if large else (2.8 if wide else (0.9 if landscape else clampf(float(profile[0]) * 0.9, 0.18, 1.4)))
	_stage._camera.global_position = target + direction.normalized() * distance
	_stage._camera.look_at(target)
	return {"view": "wide" if wide else "near", "shape": MaterialLabStage.SHAPES[shape],
		"extent_m": extent, "distance_m": distance, "position_m": _vector(_stage._camera.global_position),
		"target_m": _vector(target), "rotation_degrees": _vector(_stage._camera.global_rotation_degrees),
		"fov_degrees": _stage._camera.fov, "near_clip_m": _stage._camera.near,
		"far_clip_m": _stage._camera.far, "projection": "perspective"}


func _variant(master: BaseMaterial3D, extent: float) -> BaseMaterial3D:
	var result := MaterialVisuals.variant(master, extent, master.normal_scale)
	if result != null:
		# Matched metric flat UVs; preserve authored PBR, including steel anisotropy.
		result.uv1_triplanar = false
		result.uv1_world_triplanar = false
		result.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return result


func _capture(material: BaseMaterial3D, record: Dictionary, camera: Dictionary, side: String) -> bool:
	if material == null:
		return false
	_stage.set_material(material)
	for frame in CAPTURE_FRAMES:
		await RenderingServer.frame_post_draw
	var filename := "%s_%s_%s_%s.png" % [record["id"], record["revision"], camera["view"], side]
	var path := _output.path_join(filename)
	var im := _viewport.get_texture().get_image()
	if im == null or im.is_empty() or im.get_size() != SIZE or FileAccess.file_exists(path) or im.save_png(path) != OK:
		return false
	var digest := FileAccess.get_sha256(path)
	if _sha_pattern.search(digest) == null:
		return false
	_report["cases"].append({"id": record["id"], "revision": record["revision"],
		"source_sha256": record["source_sha256"], "candidate_manifest_sha256": record["candidate_manifest_sha256"],
		"side": side, "label": record.get("baseline_label", "A / maître actuel") if side == "a" else "B / candidat RGB non qualifié",
		"comparison": record["comparison"], "camera": camera.duplicate(true),
		"file": filename, "sha256": digest, "uv1_scale": _vector(material.uv1_scale),
		"anisotropy_enabled": material.anisotropy_enabled, "anisotropy": material.anisotropy})
	print("CAPTURE ", filename)
	return _write_report()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or DisplayServer.get_name() == "headless" \
			or RenderingServer.get_current_rendering_method() != "forward_plus" \
			or RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU \
			or RenderingServer.get_rendering_device() == null:
		_fail("Expected input and fresh output paths, and a real Forward+ GPU")
		return
	var input_path := args[0]
	_output = args[1]
	if not _safe_path(input_path) or not input_path.ends_with(".json") or not _safe_path(_output) \
			or FileAccess.file_exists(_output) or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(_output)):
		_fail("Input/output must be safe paths inside .godot; output must be new")
		return
	var file := FileAccess.open(input_path, FileAccess.READ)
	if file == null or file.get_length() <= 0 or file.get_length() > MAX_INPUT_BYTES:
		_fail("Missing or oversized input manifest")
		return
	var input_bytes := file.get_buffer(file.get_length())
	file.close()
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(input_bytes)
	var input_sha := hash.finish().hex_encode()
	var data: Variant = JSON.parse_string(input_bytes.get_string_from_utf8())
	var catalog := MaterialCatalog.new()
	if catalog.load_catalog() != OK or not _validate_entries(data, catalog):
		_fail("Invalid family RGB input list or catalog")
		return
	if DirAccess.make_dir_absolute(ProjectSettings.globalize_path(_output)) != OK:
		_fail("Cannot create new output directory")
		return
	_report = {"schema_version": 1, "completed": false, "input_sha256": input_sha,
		"input": input_path, "requested": data, "adapter": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_method(), "resolution": [SIZE.x, SIZE.y],
		"review_only": true, "provenance_verified": false, "projection_policy": "matched metric flat UV",
		"warmup_frames": WARMUP_FRAMES, "capture_settle_frames": CAPTURE_FRAMES,
		"materials": [], "cases": []}
	if not _write_report():
		_fail("Cannot create gallery manifest")
		return

	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(640, 360)
	root.disable_3d = true
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	var preview := TextureRect.new()
	preview.texture = _viewport.get_texture()
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage = MaterialLabStage.new()
	_stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_viewport.add_child(_stage)
	_stage._camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_stage.set_ground_visible(false)
	_stage.set_quality(2)
	_viewport.scaling_3d_scale = 1.0
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.use_taa = false
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_stage._camera.fov = 48.0
	_neutral_light()
	_report["light"] = {"name": "neutral daylight", "sun_color": _color(_stage._sun.light_color),
		"sun_energy": _stage._sun.light_energy, "sun_rotation_degrees": _vector(_stage._sun.rotation_degrees),
		"ambient_color": _color(_stage._environment.ambient_light_color),
		"ambient_energy": _stage._environment.ambient_light_energy, "fill_energy": _stage._fill.light_energy,
		"sky_top_color": _color(_stage._sky.sky_top_color), "sky_horizon_color": _color(_stage._sky.sky_horizon_color),
		"sky_ground_bottom_color": _color(_stage._sky.ground_bottom_color),
		"sky_ground_horizon_color": _color(_stage._sky.ground_horizon_color), "tonemap": "AGX"}
	for frame in WARMUP_FRAMES:
		await RenderingServer.frame_post_draw

	var expected_captures := 0
	# Load only one candidate at a time; no arbitrary root or fixture path.
	for item: Dictionary in data:
		var id := StringName(item["id"])
		var revision: String = item["revision"]
		var path := GeneratedPlasterPreview.SOURCE_ROOT.path_join(str(id))
		var manifest_path := path.path_join(revision).path_join("manifest.json")
		var manifest_sha := FileAccess.get_sha256(manifest_path)
		var review := GeneratedPlasterPreview.new()
		if _sha_pattern.search(manifest_sha) == null or review.load_candidate(revision, path, id) != OK \
				or review.source_sha != item["source_sha256"] or review.runtime_size != 1024 \
				or FileAccess.get_sha256(manifest_path) != manifest_sha:
			_fail("Candidate identity or load failed: %s/%s: %s" % [id, revision, review.last_error])
			return
		var candidate_manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
		if not candidate_manifest is Dictionary or FileAccess.get_sha256(manifest_path) != manifest_sha:
			_fail("Candidate manifest changed during review: " + revision)
			return
		var provenance := ("%s %s" % [candidate_manifest.get("origin_declared", ""), candidate_manifest.get("rights_declared", "")]).to_lower()
		if provenance.contains("fixture") or provenance.contains("test only"):
			_fail("Synthetic fixture is not a real gallery candidate: " + revision)
			return
		var entry := catalog.entry(id)
		var base := MaterialVisuals.load_master(catalog, id)
		var parent_revision := ""
		var parent_sha := ""
		if revision.begins_with("refinedrgb_"):
			parent_revision = candidate_manifest["parent_revision"]
			parent_sha = candidate_manifest["parent_manifest_sha256"]
			var parent := GeneratedPlasterPreview.new()
			if parent.load_candidate(parent_revision, path, id) != OK or parent.source_sha != review.source_sha:
				_fail("Refinement parent missing: " + revision)
				return
			base = parent.material
		elif item.has("baseline_revision"):
			parent_revision = item["baseline_revision"]
			var baseline := GeneratedPlasterPreview.new()
			if baseline.load_candidate(parent_revision, path, id) != OK or baseline.source_sha != item["baseline_source_sha256"]:
				_fail("Explicit baseline mismatch: " + parent_revision)
				return
			parent_sha = FileAccess.get_sha256(path.path_join(parent_revision).path_join("manifest.json"))
			base = baseline.material
		var record := {"id": str(id), "revision": revision, "source_sha256": review.source_sha,
			"candidate_manifest_sha256": manifest_sha, "baseline_available": base != null,
			"baseline_resource": base.resource_path if base != null else "", "baseline_source_sha256":item.get("baseline_source_sha256", review.source_sha if not parent_revision.is_empty() else ""), "parent_revision":parent_revision,"parent_manifest_sha256":parent_sha,
			"baseline_label":"A / candidat de référence" if item.has("baseline_revision") else ("A / candidat parent" if not parent_revision.is_empty() else "A / maître actuel"),
			"catalog_visual_kind": entry.get("visual_kind"), "comparison": "alternative-source A/B" if item.has("baseline_revision") else ("parent/refinement A/B" if not parent_revision.is_empty() else ("A/B" if base != null else "B-only (no A master)"))}
		_report["materials"].append(record)
		expected_captures += 4 if base != null else 2
		for wide: bool in [false, true]:
			var camera := _set_view(id, GeneratedPlasterPreview.rgb_profile(id), entry, wide)
			var extent: float = camera["extent_m"]
			if base != null and not await _capture(_variant(base, extent), record, camera, "a"):
				_fail("A capture failed: " + revision)
				return
			if not await _capture(_variant(review.material, extent), record, camera, "b"):
				_fail("B capture failed: " + revision)
				return
		_stage.set_material(null)
		await process_frame
	if _report["cases"].size() != expected_captures or _report["materials"].size() != data.size():
		_fail("Gallery is incomplete")
		return
	# Recheck written files before setting the completion flag.
	for record: Dictionary in _report["cases"]:
		if FileAccess.get_sha256(_output.path_join(record["file"])) != record["sha256"]:
			_fail("Captured file changed: " + record["file"])
			return
	_report["completed"] = true
	_report["expected_captures"] = expected_captures
	if not _write_report():
		_fail("Cannot finalize gallery manifest")
		return
	print("Gallery complete: ", expected_captures, " captures")
	quit(0)
