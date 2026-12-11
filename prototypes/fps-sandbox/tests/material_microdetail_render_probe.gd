extends SceneTree
## Software or hardware render smoke, not a timing benchmark.
const OUTPUT := "res://.godot/microdetail-proof"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or DisplayServer.get_name() == "headless":
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(320, 240)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var stage := MaterialLabStage.new()
	viewport.add_child(stage)
	stage.set_quality(1)
	for id: StringName in [&"brick_red", &"cobble_stone"]:
		stage.set_shape(5 if id == &"cobble_stone" else 1)
		stage.set_distance(0.65)
		stage.set_floor_angle(25.0)
		if id == &"brick_red":
			stage._camera.position = Vector3(1.7, 1.4, 2.1)
			stage._camera.look_at(Vector3(0, 1.05, 0))
		for index in 2:
			var folder := args[index].path_join(str(id))
			var names := GeneratedPlasterPreview.available(folder)
			if names.size() != 1:
				quit(1)
				return
			var review := GeneratedPlasterPreview.new()
			if review.load_candidate(names[0], folder, id) != OK or review.has_microdetail != (index == 1):
				push_error(review.last_error)
				quit(1)
				return
			var candidate := MaterialVisuals.variant(review.material, 2.0, 1.0) as ORMMaterial3D
			var pom := review.parallax(candidate, 1.0, 1.0, 24, 0.0, 0.14, 0.1)
			if pom == null:
				quit(1)
				return
			stage.set_material(pom)
			for frame in 5:
				await RenderingServer.frame_post_draw
			var label := "%s_%s" % [id, "micro" if index == 1 else "colour"]
			var image := viewport.get_texture().get_image()
			if image == null or image.is_empty() or image.save_png(OUTPUT.path_join(label + ".png")) != OK:
				quit(1)
				return
			print("CAPTURE ", label)
	print("RENDER ", RenderingServer.get_video_adapter_name(), " / ", RenderingServer.get_current_rendering_method())
	quit()
