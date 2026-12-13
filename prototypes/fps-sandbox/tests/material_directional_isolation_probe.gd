extends SceneTree
## Real Forward+ directional material isolation; no fixture or staging.
## Usage: -- res://.godot/fresh_output
const SIZE := Vector2i(960, 540)
const WARMUP := 24
const SETTLE := 8
const TARGETS := {
	"carbon_composite": ["refinedrgb_9c4421a887be", "9ded665ea189759cc194bf23ed3cc935e943abd2807c66a2b086893dd42e02a9", "9c4421a887be16a7d23fd91014300adb2434874092b3e872a4143fecf9d88adb"],
	"fabric_technical": ["refinedrgb_e91dd70d8359", "5fb04a368e549b4ef0fd311c651b88eefe543790830135db9e35b01129f9779b", "e91dd70d83599e1fb1837638e9c7b160e512c3bb1d7be39d8aca6e395e5537e6"],
}
const SEQUENCE := ["native", "constant_roughness", "native_after_roughness",
	"normal_disabled", "native_after_normal", "both", "native_after_both"]
var _viewport: SubViewport
var _stage: MaterialLabStage
var _output := ""
var _report: Dictionary = {}
var _sha_pattern := RegEx.create_from_string("^[0-9a-f]{64}$")


func _initialize() -> void:
	_run.call_deferred()


func _sha(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()


func _vec(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _write() -> bool:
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
		_write()
	quit(1)


func _fresh_output(path: String) -> bool:
	var pattern := RegEx.create_from_string("^res://[.]godot/[a-zA-Z0-9_-]+$")
	var dir := DirAccess.open("res://")
	if pattern.search(path) == null or dir == null or dir.is_link(".godot"):
		return false
	dir = DirAccess.open("res://.godot")
	return dir != null and not dir.is_link(path.get_file()) and not dir.file_exists(path.get_file()) \
		and not dir.dir_exists(path.get_file())


func _setup() -> void:
	# Match material_family_rgb_gallery_probe exactly, except longer settling.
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
	_stage.set_light(0)
	_stage._sun.light_color = Color.WHITE
	_stage._sun.light_energy = 1.4
	_stage._fill.light_energy = 0.0
	_stage._environment.ambient_light_color = Color.WHITE
	_stage._environment.ambient_light_energy = 0.65
	_stage._sky.sky_top_color = Color(0.42, 0.42, 0.42)
	_stage._sky.sky_horizon_color = Color(0.77, 0.77, 0.77)
	_stage._sky.ground_bottom_color = Color(0.12, 0.12, 0.12)
	_stage._sky.ground_horizon_color = Color(0.44, 0.44, 0.44)


func _camera(id: StringName, wide: bool) -> Dictionary:
	_stage.set_shape(1)
	var target := Vector3(0, 1.05, 0)
	var direction := Vector3(0.25, 0.08, 1.0)
	var profile := GeneratedPlasterPreview.rgb_profile(id)
	var distance := 2.8 if wide else clampf(float(profile[0]) * 0.9, 0.18, 1.4)
	_stage._camera.global_position = target + direction.normalized() * distance
	_stage._camera.look_at(target)
	return {"view": "wide" if wide else "near", "shape": MaterialLabStage.SHAPES[1],
		"extent_m": 2.0, "distance_m": distance, "position_m": _vec(_stage._camera.global_position),
		"target_m": _vec(target), "rotation_degrees": _vec(_stage._camera.global_rotation_degrees),
		"fov_degrees": _stage._camera.fov, "near_clip_m": _stage._camera.near,
		"far_clip_m": _stage._camera.far, "projection": "perspective"}


func _constant_orm(path: String, expected_sha: String) -> Dictionary:
	# Modify only G, retaining exact original AO (R) and metallic (B).
	var bytes := FileAccess.get_file_as_bytes(path)
	if _sha(bytes) != expected_sha:
		return {}
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK or image.get_size() != Vector2i(1024, 1024) \
			or image.get_format() != Image.FORMAT_RGB8:
		return {}
	var raw := image.get_data()
	var total: int = 0
	for i in range(1, raw.size(), 3):
		total += raw[i]
	var mean := float(total) / (1024.0 * 1024.0)
	var value := roundi(mean)
	var flat := raw.duplicate()
	for i in range(1, flat.size(), 3):
		flat[i] = value
	var result := Image.create_from_data(1024, 1024, false, Image.FORMAT_RGB8, flat)
	if result == null or result.generate_mipmaps() != OK:
		return {}
	return {"texture": ImageTexture.create_from_image(result), "mean_original_u8": mean,
		"constant_u8": value, "constant_roughness": value / 255.0,
		"original_rgb8_sha256": _sha(raw), "constant_rgb8_sha256": _sha(flat),
		"constant_mip_data_sha256": _sha(result.get_data()), "ao_metal_preserved": true}


func _capture(id: StringName, spec: Array, camera: Dictionary, label: String,
		material: ORMMaterial3D, constant: Dictionary, native: ORMMaterial3D) -> String:
	_stage.set_material(material)
	for frame in SETTLE:
		await RenderingServer.frame_post_draw
	var filename := "%s_%s_%s.png" % [id, camera["view"], label]
	var path := _output.path_join(filename)
	var im := _viewport.get_texture().get_image()
	if im == null or im.is_empty() or im.get_size() != SIZE or FileAccess.file_exists(path) or im.save_png(path) != OK:
		return ""
	var digest := FileAccess.get_sha256(path)
	if _sha_pattern.search(digest) == null:
		return ""
	var flat: bool = material.orm_texture != native.orm_texture
	_report["cases"].append({"id": str(id), "revision": spec[0], "source_sha256": spec[1],
		"candidate_manifest_sha256": spec[2], "case": label, "camera": camera.duplicate(true),
		"file": filename, "sha256": digest, "constant_roughness_enabled": flat,
		"constant_roughness": constant["constant_roughness"] if flat else null,
		"normal_enabled": material.normal_enabled, "normal_scale": material.normal_scale,
		"ao_enabled": material.ao_enabled, "metallic_multiplier": material.metallic,
		"roughness_multiplier": material.roughness, "uv1_scale": _vec(material.uv1_scale),
		"texture_filter": material.texture_filter})
	print("CAPTURE ", filename)
	return digest if _write() else ""


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() == "headless" \
			or RenderingServer.get_current_rendering_method() != "forward_plus" \
			or RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU \
			or RenderingServer.get_rendering_device() == null:
		_fail("Expected fresh output and real Forward+ GPU")
		return
	_output = args[0]
	if not _fresh_output(_output) or DirAccess.make_dir_absolute(ProjectSettings.globalize_path(_output)) != OK:
		_fail("Expected fresh direct child of res://.godot")
		return
	_report = {"schema_version": 1, "completed": false, "review_only": true,
		"renderer": RenderingServer.get_current_rendering_method(), "adapter": RenderingServer.get_video_adapter_name(),
		"resolution": [SIZE.x, SIZE.y], "warmup_frames": WARMUP, "settle_frames": SETTLE,
		"sequence": SEQUENCE, "materials": [], "cases": [], "controls": [],
		"light": {"name": "gallery neutral daylight", "sun_rgb": [1,1,1], "sun_energy": 1.4,
			"sun_rotation_degrees": [-45,-35,0], "ambient_rgb": [1,1,1], "ambient_energy": 0.65,
			"fill_energy": 0.0, "sky_grays": [0.42,0.77,0.12,0.44], "tonemap": "AGX"}}
	if not _write():
		_fail("Cannot create report")
		return
	_setup()
	for frame in WARMUP:
		await RenderingServer.frame_post_draw
	for key: String in TARGETS:
		var id := StringName(key)
		var spec: Array = TARGETS[key]
		var parent := GeneratedPlasterPreview.SOURCE_ROOT.path_join(key)
		var folder := parent.path_join(spec[0])
		var manifest_path := folder.path_join("manifest.json")
		var review := GeneratedPlasterPreview.new()
		if FileAccess.get_sha256(manifest_path) != spec[2] \
				or review.load_candidate(spec[0], parent, id) != OK or review.source_sha != spec[1] \
				or review.runtime_size != 1024 or FileAccess.get_sha256(manifest_path) != spec[2]:
			_fail("Candidate identity mismatch: " + key + " " + review.last_error)
			return
		var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
		if not manifest is Dictionary or manifest.get("pattern") != "directional" \
				or manifest.get("contract") != "family-refined-rgb-v1":
			_fail("Unexpected manifest: " + key)
			return
		var constant := _constant_orm(folder.path_join("orm.png"), manifest["files"]["orm.png"])
		if constant.is_empty():
			_fail("Cannot create in-memory constant roughness: " + key)
			return
		var native := MaterialVisuals.variant(review.material, 2.0, review.material.normal_scale) as ORMMaterial3D
		if native == null or not native.normal_enabled or native.uv1_triplanar:
			_fail("Unexpected native directional material: " + key)
			return
		native.uv1_world_triplanar = false
		native.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		var rough := native.duplicate() as ORMMaterial3D
		rough.orm_texture = constant["texture"]
		var no_normal := native.duplicate() as ORMMaterial3D
		no_normal.normal_enabled = false
		var both := rough.duplicate() as ORMMaterial3D
		both.normal_enabled = false
		var variants: Array[ORMMaterial3D] = [native, rough, native, no_normal, native, both, native]
		var metadata := constant.duplicate()
		metadata.erase("texture")
		_report["materials"].append({"id": key, "revision": spec[0], "source_sha256": spec[1],
			"candidate_manifest_sha256": spec[2], "original_map_sha256": manifest["files"],
			"constant_orm": metadata})
		for wide: bool in [false, true]:
			var camera := _camera(id, wide)
			var control_hash := ""
			for i in SEQUENCE.size():
				var label: String = SEQUENCE[i]
				var digest := await _capture(id, spec, camera, label, variants[i], constant, native)
				if digest.is_empty():
					_fail("Capture failed: %s %s" % [key, label])
					return
				if i == 0:
					control_hash = digest
				elif label.begins_with("native_after_"):
					_report["controls"].append({"id": key, "view": camera["view"], "case": label,
						"baseline_sha256": control_hash, "control_sha256": digest,
						"identical_png": digest == control_hash})
		_stage.set_material(null)
		await process_frame
	if _report["cases"].size() != 28 or _report["controls"].size() != 12:
		_fail("Incomplete capture set")
		return
	for case: Dictionary in _report["cases"]:
		if FileAccess.get_sha256(_output.path_join(case["file"])) != case["sha256"]:
			_fail("Capture file changed")
			return
	_report["completed"] = true
	if not _write():
		_fail("Cannot finalize report")
		return
	print("Directional isolation complete: 28 captures")
	quit(0)
