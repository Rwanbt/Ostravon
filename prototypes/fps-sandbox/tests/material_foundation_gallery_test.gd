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
	var gallery = load("res://labs/material_lab/material_foundation_gallery.tscn").instantiate()
	root.add_child(gallery)
	await process_frame
	_expect(gallery.samples.size() == 2, "Two actual facade references")
	if gallery.samples.size() != 2:
		quit(1)
		return
	_expect(gallery.samples[0].get_node_or_null("ArchitecturalDetails") == null, "A is clean facade")
	_expect(gallery.samples[1].get_node_or_null("ArchitecturalDetails") != null, "B has trim and decal geometry")
	_expect(gallery.samples[1].get_node("Module0").material_override.get_shader_parameter("wear_strength") == 1.0, "B wear enabled")
	_expect(gallery.stages[0]._camera.position.is_equal_approx(gallery.stages[1]._camera.position), "Matched camera")
	gallery.angle.value = 25.0
	_expect(gallery.stages[0]._camera.position.is_equal_approx(gallery.stages[1]._camera.position), "Matched orbital camera")
	gallery.environment_select.select(1)
	gallery._select_environment(1)
	_expect(gallery.samples.size() == 2, "Two terrain references")
	if gallery.samples.size() != 2:
		quit(1)
		return
	_expect(gallery.samples[0].get_child_count() == 4 and gallery.samples[1].get_child_count() == 4, "Four adjacent chunks each")
	_expect(not gallery.stages[0]._ground.visible and not gallery.stages[1]._ground.visible, "No intersecting lab floor")
	var a: ShaderMaterial = gallery.samples[0].get_child(0).material_override
	var b: ShaderMaterial = gallery.samples[1].get_child(0).material_override
	_expect(a != b and is_zero_approx(float(a.get_shader_parameter("wetness"))) and is_equal_approx(float(b.get_shader_parameter("wetness")), 0.65), "Independent wet terrain")
	gallery.environment_select.select(2)
	gallery._select_environment(2)
	_expect(gallery.samples.size() == 2, "Two PBR terrain references")
	if gallery.samples.size() != 2:
		quit(1)
		return
	var textured: ShaderMaterial = gallery.samples[1].get_child(0).material_override
	_expect(textured.shader == MaterialTerrainReference.TEXTURED_SHADER and is_equal_approx(float(textured.get_shader_parameter("wetness")), 0.65), "Original PBR terrain bound")
	gallery.environment_select.select(0)
	gallery._select_environment(0)
	_expect(gallery.samples.size() == 2 and gallery.stages[0]._ground.visible, "Return to facade")
	gallery.queue_free()
	await process_frame
	print("Foundation gallery: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed == 0 else 1)
