extends SceneTree
const INSPECTOR := preload("res://labs/material_lab/material_map_inspector.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])


func _run() -> void:
	var lab = load("res://labs/material_lab/material_lab.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	var inspector: INSPECTOR = lab._map_inspector
	_expect(inspector != null and not inspector.visible, "Inspector starts closed")
	_expect(not lab._inspect_map_button.disabled, "Textured master can be inspected")
	lab._open_map_inspector()
	_expect(inspector.visible, "Inspector opens")
	_expect(inspector._texture_view.texture == lab._map_preview.texture, "Same loaded map, no copy")
	_expect(inspector._texture_view.custom_minimum_size == Vector2(1024, 1024), "Native 1:1")
	_expect(inspector._texture_view.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "No interpolation")
	inspector._zoom.select(2)
	inspector._set_zoom(2)
	_expect(inspector._texture_view.custom_minimum_size == Vector2(4096, 4096), "Integer 4x inspection")
	_expect((inspector._texture_view.material as ShaderMaterial).get_shader_parameter("tile_count") == 1.0, "One tile only")
	lab._map_select.select(1)
	lab._refresh_map()
	_expect(not inspector.visible, "Changing map closes stale inspection")
	_expect(inspector._texture_view.texture == null, "Closed inspector releases texture")
	lab._open_map_inspector()
	_expect((inspector._texture_view.material as ShaderMaterial).get_shader_parameter("channel") == 4, "Normal reconstruction display")
	_expect(inspector._texture_view.custom_minimum_size == Vector2(1024, 1024), "New map restores 1x")
	var master: BaseMaterial3D = lab._master
	var before := master.texture_filter
	_expect(lab._reference._material.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC, "Lab native anisotropy default")
	lab._native_filter_select.select(1)
	lab._refresh_variant()
	_expect(lab._reference._material.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		and lab._candidate._material.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "Matched trilinear preview")
	lab._native_filter_select.select(2)
	lab._refresh_variant()
	_expect(lab._candidate._material.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR and master.texture_filter == before,
		"Diagnostic no-mip leaves master unchanged")
	var glass: int = lab._ids.find(&"technical_glass")
	lab._material_select.select(glass)
	lab._select_material(glass)
	_expect(not inspector.visible and lab._inspect_map_button.disabled, "No inspection on missing maps")
	lab.queue_free()
	await process_frame
	print("Material map inspector: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed == 0 else 1)
