extends SceneTree
# Actual locally staged RGB candidate; no substitute or fixture fallback.
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(1)
		return
	var lab = load("res://labs/material_lab/material_lab.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	var idx: int = lab._ids.find(&"concrete_smooth")
	lab._material_select.select(idx)
	lab._select_material(idx)
	var match_index := -1
	for i in lab._review_select.item_count:
		if lab._review_select.get_item_text(i) == args[0]:
			match_index = i
	if match_index < 1:
		push_error("Missing concrete candidate")
		quit(1)
		return
	lab._select_review(match_index)
	if lab._review == null or lab._master == lab._production_master or lab._review.source_sha != "46d762bb949c4d0ca2fbf954d047cdb93c8ea77b8f472c8244b9bafa13d4984b":
		push_error("Concrete review load failed")
		quit(1)
		return
	lab._shape_select.select(1)
	lab._select_shape(1)
	lab._variation_select.select(2)
	lab._refresh_variant()
	if not lab._candidate._material is ShaderMaterial or lab._candidate._material.shader != MaterialVisuals.STOCHASTIC_SHADER:
		push_error("Organic stochastic shader failed")
		quit(1)
		return
	lab._select_review(0)
	if lab._master != lab._production_master:
		quit(1)
		return
	print("PASS concrete: actual candidate, source identity, lab selection, stochastic shader, master preserved")
	lab.queue_free()
	await process_frame
	quit(0)
