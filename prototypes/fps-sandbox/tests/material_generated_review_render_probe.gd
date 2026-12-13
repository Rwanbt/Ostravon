extends SceneTree
## Render-only review proof; accepts a staged root and revision, never writes to the candidate.
const OUTPUT := "res://.godot/generated-review-proof"
var _viewport: SubViewport
var _stage: MaterialLabStage

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.size() != 2:
		push_error("Expected a rendering display and staged root + revision.")
		quit(1)
		return
	var review := GeneratedPlasterPreview.new()
	if review.load_candidate(args[1], args[0]) != OK:
		push_error(review.last_error)
		quit(1)
		return
	var catalog := MaterialCatalog.new()
	if catalog.load_catalog() != OK:
		quit(1)
		return
	var master := MaterialVisuals.load_master(catalog, &"plaster_aged") as ORMMaterial3D
	var native := MaterialVisuals.variant(master, 2.0, 1.0) as ORMMaterial3D
	var candidate := MaterialVisuals.variant(review.material, 2.0, 1.0) as ORMMaterial3D
	native.uv1_triplanar = false
	candidate.uv1_triplanar = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(320, 240)
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_stage = MaterialLabStage.new()
	_viewport.add_child(_stage)
	_stage.set_quality(1)
	_stage.set_shape(1)
	_stage.set_distance(0.65)
	var materials: Array[Material] = [native, candidate,
		review.variation(candidate, 1, 0.0, 0.14), review.variation(candidate, 2, 0.0, 0.14)]
	var labels := ["master", "candidate_native", "candidate_macro", "candidate_stochastic"]
	for i in materials.size():
		if materials[i] == null:
			quit(1)
			return
		_stage.set_material(materials[i])
		for frame in 4:
			await RenderingServer.frame_post_draw
		var image := _viewport.get_texture().get_image()
		if image == null or image.is_empty() or image.save_png(OUTPUT.path_join(labels[i] + ".png")) != OK:
			quit(1)
			return
		print("CAPTURE ", labels[i], " ", image.get_size())
	print("REVIEW RENDER ", review.revision, " / ", RenderingServer.get_video_adapter_name(),
		" / ", RenderingServer.get_current_rendering_method())
	quit()
