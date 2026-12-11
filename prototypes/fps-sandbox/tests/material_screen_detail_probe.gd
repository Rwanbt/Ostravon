extends SceneTree
## Controlled render ablations. Native materials, isolated viewport, no global
## setting mutation, no GPU performance claim. The no-mip case is a diagnostic.
const DEFAULT_OUTPUT := "res://.godot/material-screen-detail-proof"
var _output := DEFAULT_OUTPUT
var _only_material := ""
const RESOLUTION := Vector2i(640, 360)
const FOV := 50.0
const SIZE_M := 20.0
const VIEWS := [
	{"id": "near", "distance": 0.8, "angle": 0.0},
	{"id": "mid", "distance": 3.0, "angle": 0.0},
	{"id": "far", "distance": 12.0, "angle": 0.0},
	{"id": "grazing", "distance": 3.0, "angle": 65.0},
]
var _viewport: SubViewport
var _stage: MaterialLabStage
var _cases: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Actual rendering required.")
		quit(1)
		return
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--material="):
			_only_material = arg.trim_prefix("--material=")
		elif arg.begins_with("--output="):
			_output = arg.trim_prefix("--output=")
		else:
			push_error("Unknown argument: " + arg)
			quit(1)
			return
	if _only_material not in ["", "brick_red", "cobble_stone", "plaster_aged"] \
			or not _output.begins_with("res://.godot/") or ".." in _output:
		push_error("Invalid material or output path.")
		quit(1)
		return
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(_output)):
		push_error("Output already exists; preserve the previous evidence.")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_output)) != OK:
		quit(1)
		return
	_viewport = SubViewport.new()
	_viewport.size = RESOLUTION
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_stage = MaterialLabStage.new()
	_viewport.add_child(_stage)
	_stage.set_shape(4)
	_stage.set_quality(1)
	# Exact fixed output size; no temporal reconstruction or MSAA variation.
	_viewport.scaling_3d_scale = 1.0
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_viewport.use_taa = false
	_stage.set_ground_visible(false)
	_stage._camera.fov = FOV
	_stage._camera.keep_aspect = Camera3D.KEEP_HEIGHT
	var catalog := MaterialCatalog.new()
	if catalog.load_catalog() != OK:
		quit(1)
		return
	for id: StringName in [&"brick_red", &"cobble_stone", &"plaster_aged"]:
		if not _only_material.is_empty() and str(id) != _only_material:
			continue
		if not await _material_cases(catalog, id):
			quit(1)
			return
	if not _write_manifest(true):
		quit(1)
		return
	print("COMPLETE ", _cases.size(), " captures")
	quit()


func _write_manifest(complete: bool) -> bool:
	var path := _output.path_join("cases.json")
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"schema_version": 1,
		"renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"resolution": [RESOLUTION.x, RESOLUTION.y], "fov_vertical_deg": FOV,
		"viewport_scale": _viewport.scaling_3d_scale,
		"msaa": _viewport.msaa_3d, "taa": _viewport.use_taa,
		"cases": _cases, "complete": complete,
		"selected_material": _only_material, "qualification": "diagnostic_only"}, "\t") + "\n")
	file.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),
		ProjectSettings.globalize_path(path)) == OK


func _material_cases(catalog: MaterialCatalog, id: StringName) -> bool:
	var master := MaterialVisuals.load_master(catalog, id) as ORMMaterial3D
	if master == null:
		return false
	var tile_m: float = catalog.entry(id)["tile_meters"]
	var native := MaterialVisuals.variant(master, SIZE_M, 1.0) as ORMMaterial3D
	native.uv1_triplanar = false
	native.uv1_world_triplanar = false
	var source_image := Image.new()
	var bytes := FileAccess.get_file_as_bytes("res://assets/materials/library/%s/albedo.png" % id)
	if bytes.is_empty() or source_image.load_png_from_buffer(bytes) != OK or source_image.generate_mipmaps() != OK:
		return false
	var raw := ImageTexture.create_from_image(source_image)
	var filters := {
		"import_aniso": BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,
		"import_trilinear": BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS,
		"import_no_mip": BaseMaterial3D.TEXTURE_FILTER_LINEAR,
		"raw_aniso": BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,
	}
	for view: Dictionary in VIEWS:
		_position(view, 0.0)
		_stage.set_light(0)
		for mode: String in filters:
			var mat := native.duplicate() as ORMMaterial3D
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.normal_enabled = false
			mat.ao_enabled = false
			mat.texture_filter = filters[mode]
			if mode == "raw_aniso":
				mat.albedo_texture = raw
			if not await _capture(mat, id, tile_m, view, mode, -1, 0.0):
				return false
	# Separate lighting ablation: same texture, view and filter; light only.
	var lit := native.duplicate() as ORMMaterial3D
	lit.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	for light in [0, 1, 2]:
		_position(VIEWS[0], 0.0)
		_stage.set_light(light)
		if not await _capture(lit, id, tile_m, VIEWS[0], "pbr_lit_%d" % light, light, 0.0):
			return false
	# A small lateral displacement at grazing angle: spatial instability
	# diagnostic, not a temporal aliasing score (there is genuine scene motion).
	for mode: String in ["import_aniso", "import_no_mip"]:
		var mat := native.duplicate() as ORMMaterial3D
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.normal_enabled = false
		mat.ao_enabled = false
		mat.texture_filter = filters[mode]
		_position(VIEWS[3], 0.005)
		if not await _capture(mat, id, tile_m, VIEWS[3], mode + "_shift", -1, 0.005):
			return false
	return true


func _position(view: Dictionary, offset_x: float) -> void:
	var a := deg_to_rad(float(view["angle"]))
	var d: float = view["distance"]
	var target := Vector3(offset_x, 10.0, 0.0)
	_stage._camera.position = target + Vector3(sin(a)*d, 0.0, cos(a)*d)
	_stage._camera.look_at(target)


func _capture(mat: ORMMaterial3D, id: StringName, tile_m: float, view: Dictionary,
		mode: String, light: int, shift: float) -> bool:
	_stage.set_material(mat)
	for frame in 4:
		await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	var label := "%s_%s_%s" % [id, view["id"], mode]
	if image == null or image.get_size() != RESOLUTION or image.save_png(_output.path_join(label + ".png")) != OK:
		return false
	var distance: float = view["distance"]
	var angle: float = view["angle"]
	var m_per_pixel := 2.0 * distance * tan(deg_to_rad(FOV * 0.5)) / RESOLUTION.y
	_cases.append({"id": label, "material": id, "view": view["id"], "mode": mode,
		"distance_m": distance, "angle_deg": angle, "camera_shift_m": shift,
		"light_index": light, "filter": mat.texture_filter, "unshaded": light == -1,
		"sha256": FileAccess.get_sha256(_output.path_join(label + ".png")),
		"source": "uncompressed_with_generated_mips" if mode == "raw_aniso" else "godot_import",
		"estimated_center_texels_per_pixel_y": m_per_pixel * 1024.0 / tile_m,
		"estimated_center_texels_per_pixel_x": m_per_pixel * 1024.0 / (tile_m * cos(deg_to_rad(angle)))})
	print("CAPTURE ", label)
	return _write_manifest(false)
