extends SceneTree
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])

func _run() -> void:
	var catalog := MaterialCatalog.new()
	_expect(catalog.load_catalog() == OK, "Catalog available")
	var master := MaterialVisuals.load_master(catalog, &"brick_red") as ORMMaterial3D
	var variant := MaterialVisuals.variation(catalog, &"brick_red", master, 1, 0.0)
	var amounts := Vector4(0.8, 0.6, 0.3, 0.9)
	var source := Vector3(0.35, 1.85, 0.0)
	_expect(MaterialWeathering.apply(variant, &"brick_red", amounts, 0.05, source), "Context accepted")
	_expect(variant.get_shader_parameter("context_amounts") == amounts, "Four independent amounts")
	_expect(variant.get_shader_parameter("context_runoff_source") == source, "World source")
	for bad: Vector4 in [Vector4(-0.1, 0, 0, 0), Vector4(0, 1.1, 0, 0), Vector4(NAN, 0, 0, 0)]:
		_expect(not MaterialWeathering.apply(variant, &"brick_red", bad, 0.0, source), "Invalid strength refused")
	_expect(not MaterialWeathering.apply(variant, &"brick_red", amounts, INF, source), "Invalid ground")
	_expect(not MaterialWeathering.apply(variant, &"brick_red", amounts, 0.0, Vector3(INF, 0, 0)), "Invalid source")
	_expect(not MaterialWeathering.apply(variant, &"brick_red", amounts, 0.0, source, 0.0), "Invalid height")
	_expect(not MaterialWeathering.apply(variant, &"brick_red", amounts, 0.0, source, 0.65, 3.0), "Invalid width")
	_expect(not MaterialWeathering.apply(variant, &"brick_red", amounts, 0.0, source, 0.65, 0.24, 9.0), "Invalid length")
	_expect(not MaterialWeathering.apply(variant, &"steel_plate", amounts, 0.0, source), "Unsupported family")
	_expect(not MaterialWeathering.apply(MaterialVisuals.wet_variant(master, 0.0), &"brick_red", amounts, 0.0, source), "Unsupported shader")
	_expect(variant.get_shader_parameter("context_amounts") == amounts, "Failed calls leave variant untouched")
	_expect(MaterialWeathering.apply(variant, &"brick_red", Vector4.ZERO, 0.0, source), "Explicit zero")
	_expect(variant.get_shader_parameter("context_amounts") == Vector4.ZERO, "Zero uniform")
	var lab = load("res://labs/material_lab/material_lab.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	var brick: int = lab._ids.find(&"brick_red")
	lab._material_select.select(brick)
	lab._select_material(brick)
	lab._shape_select.select(1)
	lab._select_shape(1)
	lab._variation_select.select(3)
	lab._refresh_variant()
	lab._weather_toggle.button_pressed = true
	lab._weather_sliders[0].value = 0.8
	lab._weather_sliders[3].value = 0.9
	_expect(lab._weather_panel.visible and lab._weather_sliders[3].editable, "Wall controls active")
	_expect(lab._candidate._material.shader == MaterialVisuals.PARALLAX_SHADER, "POM maintained")
	_expect(is_equal_approx(lab._candidate._material.get_shader_parameter("context_amounts").w, 0.9), "Runoff enabled")
	lab._shape_select.select(5)
	lab._select_shape(5)
	_expect(not lab._weather_sliders[3].editable and lab._weather_amounts().w == 0.0, "Floor cannot receive wall runoff")
	_expect(lab._candidate._material.get_shader_parameter("context_amounts").w == 0.0, "Floor uniform zero")
	lab._export_variant()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://material_lab/brick_red-variant.json"))
	_expect(data["weathering"]["runoff"] == 0.0 and is_equal_approx(float(data["weathering"]["damp"]), 0.8), "Effective context exported")
	lab._weather_toggle.button_pressed = false
	_expect(lab._weather_amounts() == Vector4.ZERO, "Toggle resets effective values")
	lab._shape_select.select(0)
	lab._select_shape(0)
	_expect(lab._weather_toggle.disabled and not lab._weather_panel.visible, "Unsupported geometry hidden")
	lab.queue_free()
	await process_frame
	print("Material weathering: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed == 0 else 1)
