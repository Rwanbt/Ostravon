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
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(1)
		return
	var lab = load("res://labs/material_lab/material_lab.tscn").instantiate()
	lab._structured_review_root = args[0]
	root.add_child(lab)
	await process_frame
	for id: StringName in [&"brick_red", &"cobble_stone"]:
		var folder := args[0].path_join(str(id))
		var names := GeneratedPlasterPreview.available(folder)
		_expect(names.size() == 1, "One offline-validated relief revision")
		if names.size() != 1:
			continue
		var review := GeneratedPlasterPreview.new()
		_expect(review.load_candidate(names[0], folder, id) == OK, "Relief revision loads")
		if review.material == null:
			continue
		_expect(review.is_relief_study and review.source_sha.is_empty() and review.candidate_manifest_sha.length() == 64, "No invented photograph provenance")
		_expect(review.runtime_size == 1024 and review.depth.get_size() == Vector2(1024,1024), "Real depth size")
		_expect(review.material.uv1_scale.is_equal_approx(Vector3.ONE / 1.6), "Metric UV")
		var candidate := MaterialVisuals.variant(review.material,2.0,1.0) as ORMMaterial3D
		var pom := review.parallax(candidate,1.0,1.0,24,0.0,0.14,0.1)
		_expect(pom != null and pom.get_shader_parameter("depth_map") == review.depth, "Candidate POM depth")
		_expect(review.variation(candidate,2,0.0,0.14) == null, "Structured stochastic rejected")
		_expect(review.load_candidate(names[0],folder,&"plaster_aged") != OK and review.material == null and not review.is_relief_study, "Failed review clears state")
		var index: int = lab._ids.find(id)
		lab._material_select.select(index)
		lab._select_material(index)
		var master: BaseMaterial3D = lab._production_master
		lab._select_review(1)
		_expect(lab._review != null and lab._review.is_relief_study and lab._reference_master == master, "A/B selection")
		_expect(lab._candidate_title.text == "B / RELIEF 1K", "Unambiguous candidate title")
		lab._select_review(0)
		_expect(lab._master == master and lab._review == null, "Return to canonical master")
	lab.queue_free()
	await process_frame
	print("Relief review: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed == 0 else 1)
