extends SceneTree
## Render smoke on verified procedural relief studies; not a realism or timing benchmark.
const OUTPUT := "res://.godot/structured-relief-render-proof"

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() == "headless":
		quit(1)
		return
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(OUTPUT)):
		push_error("Preserve earlier capture directory.")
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
	var catalog := MaterialCatalog.new()
	if catalog.load_catalog() != OK:
		quit(1)
		return
	for id: StringName in [&"brick_red", &"cobble_stone"]:
		var folder := args[0].path_join(str(id))
		var names := GeneratedPlasterPreview.available(folder)
		var review := GeneratedPlasterPreview.new()
		if names.size() != 1 or review.load_candidate(names[0], folder, id) != OK or not review.is_relief_study:
			push_error(review.last_error)
			quit(1)
			return
		stage.set_shape(5 if id == &"cobble_stone" else 1)
		stage.set_distance(0.65)
		stage.set_floor_angle(25.0)
		if id == &"brick_red":
			stage._camera.position = Vector3(1.7,1.4,2.1)
			stage._camera.look_at(Vector3(0,1.05,0))
		var master := MaterialVisuals.load_master(catalog,id) as ORMMaterial3D
		var candidate := MaterialVisuals.variant(review.material,2.0,1.0) as ORMMaterial3D
		var baseline := MaterialVisuals.variant(master,2.0,1.0) as ORMMaterial3D
		var pom := review.parallax(candidate,1.0,1.0,24,0.0,0.14,0.1)
		var baseline_pom := MaterialVisuals.parallax(catalog,id,baseline,1.0,1.0,24,0.0,0.14,0.1)
		var materials: Array[Material] = [baseline,candidate,baseline_pom,pom]
		var labels := ["master","relief","master_pom","relief_pom"]
		for i in materials.size():
			if materials[i] == null:
				quit(1)
				return
			stage.set_material(materials[i])
			for frame in 4:
				await RenderingServer.frame_post_draw
			var image := viewport.get_texture().get_image()
			var label := "%s_%s" % [id,labels[i]]
			if image == null or image.get_size() != Vector2i(320,240) or image.save_png(OUTPUT.path_join(label+".png")) != OK:
				quit(1)
				return
			print("CAPTURE ",label)
	print("RENDER ",RenderingServer.get_video_adapter_name()," / ",RenderingServer.get_current_rendering_method())
	quit()
