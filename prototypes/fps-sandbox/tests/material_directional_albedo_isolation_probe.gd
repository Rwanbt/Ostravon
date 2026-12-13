extends "res://tests/material_directional_isolation_probe.gd"
## Real directional albedo/AO isolation. Reuses the pinned targets and gallery
## settings of the roughness/normal isolation probe; no source map writes.
## Usage: -- res://.godot/fresh_output
const ALBEDO_SEQUENCE := ["native", "constant_albedo", "native_after_albedo",
	"ao_disabled", "native_after_ao", "both", "native_after_both"]


func _srgb_decode(v: float) -> float:
	return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)


func _srgb_encode(v: float) -> float:
	return 12.92 * v if v <= 0.0031308 else 1.055 * pow(v, 1.0 / 2.4) - 0.055


func _constant_albedo(path: String, expected_sha: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if _sha(bytes) != expected_sha:
		return {}
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK or image.get_size() != Vector2i(1024, 1024) \
			or image.get_format() != Image.FORMAT_RGB8:
		return {}
	var raw := image.get_data()
	var lut := PackedFloat64Array()
	lut.resize(256)
	for i in 256:
		lut[i] = _srgb_decode(i / 255.0)
	var sums := [0.0, 0.0, 0.0]
	for i in range(0, raw.size(), 3):
		for c in 3:
			sums[c] += lut[raw[i+c]]
	var mean := [0.0, 0.0, 0.0]
	var encoded := [0, 0, 0]
	var decoded := [0.0, 0.0, 0.0]
	for c in 3:
		mean[c] = sums[c] / (1024.0 * 1024.0)
		encoded[c] = clampi(roundi(_srgb_encode(mean[c]) * 255.0), 0, 255)
		decoded[c] = lut[encoded[c]]
	# Albedo is sampled as sRGB by the native material; store encoded RGB8,
	# not linear byte values. Keep the same dimensions and mip chain.
	var flat := Image.create_empty(1024, 1024, false, Image.FORMAT_RGB8)
	flat.fill(Color(encoded[0] / 255.0, encoded[1] / 255.0, encoded[2] / 255.0))
	var flat_sha := _sha(flat.get_data())
	if flat.generate_mipmaps() != OK:
		return {}
	return {"texture": ImageTexture.create_from_image(flat), "mean_original_linear_rgb": mean,
		"constant_srgb_u8": encoded, "constant_decoded_linear_rgb": decoded,
		"original_rgb8_sha256": _sha(raw), "constant_rgb8_sha256": flat_sha,
		"constant_mip_data_sha256": _sha(flat.get_data())}


func _capture_albedo(id: StringName, spec: Array, camera: Dictionary, label: String,
		material: ORMMaterial3D, constant: Dictionary, native: ORMMaterial3D) -> String:
	# Assert the isolation does not alter normal or roughness response.
	if material.orm_texture != native.orm_texture or material.normal_texture != native.normal_texture \
			or material.normal_enabled != native.normal_enabled or material.normal_scale != native.normal_scale \
			or material.roughness != native.roughness or material.metallic != native.metallic:
		return ""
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
	var flat: bool = material.albedo_texture != native.albedo_texture
	_report["cases"].append({"id": str(id), "revision": spec[0], "source_sha256": spec[1],
		"candidate_manifest_sha256": spec[2], "case": label, "camera": camera.duplicate(true),
		"file": filename, "sha256": digest, "constant_albedo_enabled": flat,
		"constant_srgb_u8": constant["constant_srgb_u8"] if flat else null,
		"constant_decoded_linear_rgb": constant["constant_decoded_linear_rgb"] if flat else null,
		"normal_enabled": material.normal_enabled, "normal_scale": material.normal_scale,
		"ao_enabled": material.ao_enabled, "metallic_multiplier": material.metallic,
		"roughness_multiplier": material.roughness, "uv1_scale": _vec(material.uv1_scale),
		"orm_unchanged": true, "normal_unchanged": true, "texture_filter": material.texture_filter})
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
		"sequence": ALBEDO_SEQUENCE, "materials": [], "cases": [], "controls": [],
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
		var constant := _constant_albedo(folder.path_join("albedo.png"), manifest["files"]["albedo.png"])
		if constant.is_empty():
			_fail("Cannot create in-memory constant albedo: " + key)
			return
		var native := MaterialVisuals.variant(review.material, 2.0, review.material.normal_scale) as ORMMaterial3D
		if native == null or not native.normal_enabled or not native.ao_enabled or native.uv1_triplanar:
			_fail("Unexpected native directional material: " + key)
			return
		native.uv1_world_triplanar = false
		native.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		var flat := native.duplicate() as ORMMaterial3D
		flat.albedo_texture = constant["texture"]
		var no_ao := native.duplicate() as ORMMaterial3D
		no_ao.ao_enabled = false
		var both := flat.duplicate() as ORMMaterial3D
		both.ao_enabled = false
		var variants: Array[ORMMaterial3D] = [native, flat, native, no_ao, native, both, native]
		var metadata := constant.duplicate()
		metadata.erase("texture")
		_report["materials"].append({"id": key, "revision": spec[0], "source_sha256": spec[1],
			"candidate_manifest_sha256": spec[2], "original_map_sha256": manifest["files"],
			"constant_albedo": metadata})
		for wide: bool in [false, true]:
			var camera := _camera(id, wide)
			var control_hash := ""
			for i in ALBEDO_SEQUENCE.size():
				var label: String = ALBEDO_SEQUENCE[i]
				var digest := await _capture_albedo(id, spec, camera, label, variants[i], constant, native)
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
	print("Directional albedo/AO isolation complete: 28 captures")
	quit(0)
