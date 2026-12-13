extends SceneTree
## Integration probe with actual offline validated candidate fixtures; no production writes.
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(value: bool, message: String) -> void:
	checks += 1
	failed += int(not value)
	print("%s: %s" % ["PASS" if value else "FAIL", message])

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(1)
		return
	var lab = load("res://labs/material_lab/material_lab.tscn").instantiate()
	lab._structured_review_root = args[0]
	root.add_child(lab)
	await process_frame
	for id: StringName in [&"brick_red", &"cobble_stone"]:
		var path := args[0].path_join(str(id))
		var names := GeneratedPlasterPreview.available(path)
		_expect(names.size() == 1, "%s discovered" % id)
		if names.size() != 1:
			continue
		var review := GeneratedPlasterPreview.new()
		var loaded := review.load_candidate(names[0], path, id)
		_expect(loaded == OK, "%s verified: %s" % [id, review.last_error])
		if loaded != OK:
			continue
		_expect(review.load_candidate(names[0], path, &"plaster_aged") != OK and review.material == null,
			"Cross-family load refused")
		var index: int = lab._ids.find(id)
		lab._material_select.select(index)
		lab._select_material(index)
		var master: BaseMaterial3D = lab._master
		lab._review_select.select(1)
		lab._select_review(1)
		_expect(lab._review != null and lab._reference_master == master, "A/B master retained")
		if lab._review == null:
			continue
		_expect(not lab._master.uv1_triplanar, "Authored UV grid preserved")
		lab._shape_select.select(5 if id == &"cobble_stone" else 1)
		lab._select_shape(lab._shape_select.selected)
		_expect(lab._variation_select.is_item_disabled(2), "Structured stochastic forbidden")
		lab._variation_select.select(3)
		lab._refresh_variant()
		var pom := lab._candidate._material as ShaderMaterial
		_expect(pom != null and pom.shader == MaterialVisuals.PARALLAX_SHADER, "Candidate POM selected")
		if pom != null:
			_expect(pom.get_shader_parameter("depth_map") == lab._review.depth, "Candidate depth bound")
			_expect(is_equal_approx(float(pom.get_shader_parameter("relief_uv")), (0.018 if id == &"cobble_stone" else 0.012)/1.6), "Metric relief")
			_expect(is_equal_approx(float(pom.get_shader_parameter("stone_variation_strength")), 0.1 if id == &"cobble_stone" else 0.0), "Grid-aware variation")
		lab._select_review(0)
		_expect(lab._master == master and lab._review == null, "No master mutation")
	lab.queue_free()
	await process_frame
	print("Structured review: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed == 0 else 1)
