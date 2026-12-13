extends SceneTree
## Matched renders of uniform and adaptive geometry.
const OUTPUT := "res://.godot/adaptive-relief-render-proof"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless" or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(OUTPUT)):
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT)) != OK:
		quit(1)
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(640,360)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var stage := MaterialLabStage.new()
	viewport.add_child(stage)
	stage.set_sample_visible(false)
	stage.set_ground_visible(false)
	stage.set_quality(2)
	stage._camera.fov = 48.0
	for id: StringName in [&"brick_red",&"cobble_stone"]:
		var folder := GeneratedPlasterPreview.SOURCE_ROOT.path_join(str(id))
		var revision := ""
		for name: String in GeneratedPlasterPreview.available(folder):
			if name.begins_with("relief_"):
				revision = name
				break
		var review := GeneratedPlasterPreview.new()
		if revision.is_empty() or review.load_candidate(revision,folder,id) != OK:
			quit(1)
			return
		var patch := HybridReliefPatch.build(review,256)
		if patch == null:
			quit(1)
			return
		stage.add_child(patch)
		var target := Vector3.ZERO
		var angle := deg_to_rad(20.0)
		var offset := Vector3(0,sin(angle),cos(angle))
		if id == &"brick_red":
			patch.rotation_degrees.x = 90.0
			patch.position.y = 0.8
			target.y = 0.8
			offset = Vector3(cos(angle),0,sin(angle))
		stage._camera.position = target+offset*1.1
		stage._camera.look_at(target)
		patch.set_detail(HybridReliefPatch.Detail.GEOMETRY)
		for count: int in [256,0]:
			if count == 0:
				var previous_transform := patch.transform
				stage.remove_child(patch)
				patch.free()
				patch = HybridReliefPatch.build(review,0)
				if patch == null:
					quit(1)
					return
				stage.add_child(patch)
				patch.transform = previous_transform
				patch.set_detail(HybridReliefPatch.Detail.GEOMETRY)
			for frame in 4:
				await RenderingServer.frame_post_draw
			var image := viewport.get_texture().get_image()
			var label := "%s_%s" % [id,"uniform256" if count == 256 else "adaptive"]
			if image == null or image.get_size()!=Vector2i(640,360) or image.save_png(OUTPUT.path_join(label+".png"))!=OK:
				quit(1)
				return
			print("CAPTURE ",label," triangles=",patch.triangle_count())
		stage.remove_child(patch)
		patch.free()
	print("RENDER ",RenderingServer.get_video_adapter_name()," / ",RenderingServer.get_current_rendering_method())
	quit()
