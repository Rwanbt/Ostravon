extends SceneTree
## Native 2K candidates are local offline-validated fixtures, not production imports.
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
		var path := args[0].path_join(str(id))
		var names := GeneratedPlasterPreview.available(path)
		_expect(names.size() == 1, "One offline-validated native candidate")
		if names.size() != 1:
			continue
		var review := GeneratedPlasterPreview.new()
		_expect(review.load_candidate(names[0], path, id) == OK, "Native candidate loads")
		if review.material == null:
			continue
		_expect(review.runtime_size == 2048 and not review.has_microdetail, "Native resolution separate from 1K microdetail")
		for texture: Texture2D in [review.material.albedo_texture, review.material.normal_texture, review.material.orm_texture, review.depth]:
			_expect(texture.get_size() == Vector2(2048,2048), "Actual native texture size")
		_expect(review.material.uv1_scale.is_equal_approx(Vector3.ONE / 1.6), "Metric UV scale unchanged")
		_expect(review.load_candidate(names[0],path,&"plaster_aged") != OK and review.material == null and review.runtime_size == 1024, "Failed load resets previous revision")
		var index: int = lab._ids.find(id)
		lab._material_select.select(index)
		lab._select_material(index)
		var master: BaseMaterial3D = lab._production_master
		lab._select_review(1)
		_expect(lab._review != null and lab._review.runtime_size == 2048, "Lab selects native resolution")
		if lab._review == null:
			continue
		_expect(lab._reference_master == master and lab._candidate_title.text.ends_with("2K"), "A/B resolution shown without master replacement")
		lab._map_select.select(0)
		lab._refresh_map()
		lab._open_map_inspector()
		_expect(lab._map_inspector._texture_view.custom_minimum_size == Vector2(2048,2048), "Native inspector does not downscale 2K")
		lab._select_review(0)
		_expect(lab._master == master and lab._review == null and not lab._map_inspector.visible, "Return to 1K releases candidate inspection")
	lab.queue_free()
	await process_frame
	print("Native detail: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed == 0 else 1)
