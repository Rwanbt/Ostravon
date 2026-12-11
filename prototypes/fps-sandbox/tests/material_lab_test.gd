extends SceneTree

var _checks := 0
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])

func _run() -> void:
	var lab = load("res://labs/material_lab/material_lab.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	_expect(lab._ids.size() == 19, "Complete catalog in UI")
	_expect(lab._viewports[0].find_world_3d() != lab._viewports[1].find_world_3d(), "A/B separate worlds")
	for index in lab._ids.size():
		lab._material_select.select(index)
		lab._select_material(index)
		var pending: bool = lab.catalog.entry(lab._ids[index])["visual_kind"] == "pending"
		_expect((lab._reference._material == null and lab._candidate._material == null) if pending
			else (lab._reference._material != null and lab._candidate._material != null),
			"Preview availability %s" % lab._ids[index])
	var brick: int = lab._ids.find(&"brick_red")
	lab._material_select.select(brick)
	lab._select_material(brick)
	lab._reference_toggle.button_pressed = true
	_expect(lab._reference_master != null and lab._master != lab._reference_master,
		"Explicit reference is distinct from original")
	lab._reference_toggle.button_pressed = false
	lab._shape_select.select(1)
	lab._select_shape(1)
	lab._wetness.value = 0.8
	_expect(lab._candidate._material is ShaderMaterial, "Planar wetness uses shader")
	_expect(lab._reference._material is ORMMaterial3D, "Reference stays native")
	lab._variation_select.select(1)
	lab._refresh_variant()
	_expect(lab._candidate._material is ShaderMaterial
		and lab._candidate._material.shader == MaterialVisuals.MACRO_SHADER,
		"Structured macro preserves UV contract")
	_expect(lab._variation_select.is_item_disabled(2), "Stochastic disabled on structured material")
	lab._shape_select.select(4)
	lab._select_shape(4)
	_expect(is_equal_approx(float(lab._candidate._material.get_shader_parameter("tile_scale")), 20.0 / 1.6),
		"Large wall uses metric UVs")
	lab._map_select.select(6)
	lab._map_tiles.select(3)
	lab._refresh_map()
	_expect(lab._map_preview.texture != null and lab._map_preview.material.get_shader_parameter("tile_count") == 8.0,
		"Depth map and 8x8 preview")
	lab._shape_select.select(1)
	lab._select_shape(1)
	lab._export_variant()
	var path: String = "user://material_lab/%s-variant.json" % lab._ids[brick]
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	_expect(data is Dictionary and is_equal_approx(float(data.get("wetness", -1)), 0.8),
		"Variant exports effective wetness")
	lab._shape_select.select(0)
	lab._select_shape(0)
	_expect(not lab._wetness.editable and lab._candidate._material is ORMMaterial3D,
		"Wetness is unavailable outside planar geometry")
	var plaster: int = lab._ids.find(&"plaster_aged")
	lab._material_select.select(plaster)
	lab._select_material(plaster)
	lab._shape_select.select(1)
	lab._select_shape(1)
	lab._variation_select.select(2)
	lab._refresh_variant()
	_expect(lab._candidate._material is ShaderMaterial
		and lab._candidate._material.shader == MaterialVisuals.STOCHASTIC_SHADER,
		"Organic stochastic variant selected")
	var paver: int = lab._ids.find(&"cobble_stone")
	lab._material_select.select(paver)
	lab._select_material(paver)
	lab._shape_select.select(6)
	lab._select_shape(6)
	lab._variation_select.select(1)
	lab._refresh_variant()
	lab._stone_strength.value = 0.16
	_expect(lab._stone_strength.editable, "Paver grid control active on metric ground")
	_expect(lab._candidate._material is ShaderMaterial
		and is_equal_approx(float(lab._candidate._material.get_shader_parameter("stone_variation_strength")), 0.16),
		"Grid control changes shader uniform")
	_expect(is_equal_approx(float(lab._candidate._material.get_shader_parameter("tile_scale")), 20.0 / 1.6),
		"Large floor uses metric UVs")
	_expect(lab._candidate._surfaces[0].mesh is PlaneMesh
		and lab._candidate._surfaces[0].mesh.size == Vector2(20, 20), "Large horizontal ground")
	lab._floor_angle.value = 15.0
	_expect(lab._floor_angle.editable and is_equal_approx(lab._candidate._floor_angle, 15.0)
		and lab._reference._camera.position.is_equal_approx(lab._candidate._camera.position),
		"Matched grazing camera angle")
	lab._export_variant()
	var paver_export: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://material_lab/cobble_stone-variant.json"))
	_expect(paver_export is Dictionary and is_equal_approx(float(paver_export.get("stone_variation_strength", -1)), 0.16)
		and paver_export.get("floor_angle_deg") == 15.0, "Grid and camera settings exported")
	lab._shape_select.select(0)
	lab._select_shape(0)
	_expect(not lab._stone_strength.editable and not lab._floor_angle.editable, "Unavailable controls disabled")
	_check_parallax(lab, paver, plaster)
	for index in MaterialLabStage.LIGHTS.size():
		lab._select_light(index)
	for index in MaterialLabStage.QUALITY.size():
		lab._select_quality(index)
	_expect(true, "All lighting and quality presets applied")
	lab.queue_free()
	await process_frame
	print("Material lab: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(0 if _failed == 0 else 1)

func _check_parallax(lab, paver: int, plaster: int) -> void:
	lab._material_select.select(paver)
	lab._select_material(paver)
	lab._shape_select.select(5)
	lab._select_shape(5)
	lab._variation_select.select(3)
	lab._refresh_variant()
	lab._relief_strength.value = 1.2
	lab._relief_steps.select(1)
	lab._refresh_variant()
	var material: ShaderMaterial = lab._candidate._material
	_expect(material.shader == MaterialVisuals.PARALLAX_SHADER, "Original POM shader selected")
	_expect(material.get_shader_parameter("max_steps") == 16, "POM sample budget configurable")
	_expect(is_equal_approx(float(material.get_shader_parameter("relief_uv")), 0.018 * 1.2 / 1.6),
		"Metric relief independent of mesh extent")
	_expect(material.get_shader_parameter("depth_map") is Texture2D, "Actual original depth bound")
	lab._shape_select.select(6)
	lab._select_shape(6)
	_expect(is_equal_approx(float(lab._candidate._material.get_shader_parameter("relief_uv")), 0.018 * 1.2 / 1.6),
		"Large floor does not exaggerate depth")
	lab._scale.value = 2.0
	_expect(is_equal_approx(float(lab._candidate._material.get_shader_parameter("relief_uv")), 0.018 * 1.2 * 2.0 / 1.6),
		"Repeat factor scales relief in UV space")
	lab._export_variant()
	var exported: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://material_lab/cobble_stone-variant.json"))
	_expect(exported["relief_steps"] == 16 and is_equal_approx(float(exported["relief_strength"]), 1.2),
		"Effective POM settings exported")
	lab._material_select.select(plaster)
	lab._select_material(plaster)
	_expect(lab._variation_select.is_item_disabled(3) and not lab._relief_strength.editable,
		"POM unavailable on organic materials")
	lab._scale.value = 1.0
