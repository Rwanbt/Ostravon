extends SceneTree
## Actual staged source, short GPU review. No fallback, no master promotion.
## Usage: -- material_id revision source_sha256 res://.godot/fresh_output
const SIZE := Vector2i(1280,720)
var viewport: SubViewport
var stage: MaterialLabStage
var output := ""
var report: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 4 or DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus" or RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU:
		quit(1)
		return
	var mid := StringName(args[0])
	var revision := args[1]
	var expected_sha := args[2]
	output = args[3]
	if not output.begins_with("res://.godot/") or output.contains("..") or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(output)):
		quit(1)
		return
	var folder := GeneratedPlasterPreview.SOURCE_ROOT.path_join(str(mid))
	var review := GeneratedPlasterPreview.new()
	var catalog := MaterialCatalog.new()
	if catalog.load_catalog() != OK or not catalog.has(mid) or review.load_candidate(revision,folder,mid) != OK or review.source_sha != expected_sha or expected_sha.length() != 64:
		push_error("Candidate missing or source identity mismatch: " + review.last_error)
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output)) != OK:
		quit(1)
		return
	var base := MaterialVisuals.load_master(catalog,mid)
	var floor_surface: bool = catalog.entry(mid).get("family") == "terrain" or mid == &"asphalt_road"
	root.disable_3d = true
	viewport = SubViewport.new()
	viewport.size = SIZE
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	stage = MaterialLabStage.new()
	viewport.add_child(stage)
	stage.set_ground_visible(false)
	stage.set_quality(2)
	viewport.scaling_3d_scale = 1.0
	viewport.use_taa = false
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	report = {"complete":false, "source_sha256":expected_sha, "material":mid,"revision":revision,
		"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),
		"resolution":[SIZE.x,SIZE.y],"baseline_available":base != null,"cases":[]}
	for wide: bool in [false,true]:
		var extent := 20.0 if wide else 2.0
		stage.set_shape((6 if wide else 5) if floor_surface else (4 if wide else 1))
		var target := Vector3.ZERO if floor_surface else Vector3(0,10.0 if wide else 1.05,0)
		var offset := Vector3(0,0.65,0.76) if floor_surface else Vector3(0.35,0,1.0)
		stage._camera.global_position = target + offset.normalized()*(12.0 if wide else 0.9)
		stage._camera.look_at(target)
		var b := MaterialVisuals.variant(review.material,extent,1.0) as ORMMaterial3D
		b.uv1_triplanar = false
		b.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		var a: BaseMaterial3D
		if base != null:
			a = MaterialVisuals.variant(base,extent,1.0)
			a.uv1_triplanar = false
			a.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		var first := a if a != null else b
		for light: int in [0,2]:
			stage.set_light(light)
			stage.set_material(first)
			for i in 48:
				await RenderingServer.frame_post_draw
			var sequence: Array[Material] = []
			if a != null:
				sequence.assign([first,b,first])
			else:
				sequence.assign([b,b])
			var names := ["a","b","control"] if a != null else ["b","control"]
			for i in sequence.size():
				stage.set_material(sequence[i])
				for j in 12:
					await RenderingServer.frame_post_draw
				var filename := "%s_%d_%s.png" % ["wide" if wide else "near",light,names[i]]
				var path := output.path_join(filename)
				var im := viewport.get_texture().get_image()
				if im == null or im.get_size() != SIZE or im.save_png(path) != OK:
					quit(1)
					return
				report["cases"].append({"view":"wide" if wide else "near","light":light,"side":names[i],
					"file":filename,"camera":str(stage._camera.global_transform),"sha256":FileAccess.get_sha256(path)})
				print("CAPTURE ",filename)
	report["complete"] = true
	var file := FileAccess.open(output.path_join("results.json"),FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string(JSON.stringify(report,"\t")+"\n")
	file.close()
	quit(0)
