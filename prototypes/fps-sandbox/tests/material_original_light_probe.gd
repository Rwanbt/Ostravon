extends SceneTree
## Explicit original-source selection. Fixtures must be opted in and are
## never labelled real-source evidence. Matched lighting, UVs and cameras.
const SOURCE_SHA := {
	"brick_red": "fca9b733a7c18de20187e753cd9c494b5e5a5e85efcfb2e30214c263066bee1b",
	"cobble_stone": "231d7017a72aec32e6f9c9c6d41ca7a93b311243faf4136c58001c83dfac3446",
	"plaster_aged": "539e0518ac8dc3a98b704adb8a27cbda25c1a326ed396a3f068eb08ef4d83c61",
}
const DATA_MAPS := ["normal.png","orm.png","depth.png","height16.png","mask.png"]
const VIEWS := ["near","grazing","wide"]
var source_root := GeneratedPlasterPreview.SOURCE_ROOT
var baseline_root := GeneratedPlasterPreview.SOURCE_ROOT
var output := ""
var id := &""
var size := 1024
var fixture := false
var smoke := false
var micro := false
var roughness_mips := false
var controlled := false
var appearance := ""
var filtered_orm: ImageTexture
var viewport: SubViewport
var stage: MaterialLabStage
var report: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _parse() -> bool:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--material="):
			id = StringName(arg.trim_prefix("--material="))
		elif arg.begins_with("--size="):
			var value := arg.trim_prefix("--size=")
			if value not in ["1024","2048"]:
				return false
			size = int(value)
		elif arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
		elif arg.begins_with("--root="):
			source_root = arg.trim_prefix("--root=")
		elif arg.begins_with("--baseline-root="):
			baseline_root = arg.trim_prefix("--baseline-root=")
		elif arg == "--fixture":
			fixture = true
		elif arg == "--smoke":
			smoke = true
		elif arg == "--micro":
			micro = true
		elif arg == "--roughness-mips":
			roughness_mips = true
		elif arg == "--controlled":
			controlled = true
		elif arg.begins_with("--appearance="):
			appearance = arg.trim_prefix("--appearance=")
			if appearance not in ["macro", "wet"]:
				return false
			controlled = true
		else:
			return false
	return SOURCE_SHA.has(str(id)) and (id != &"plaster_aged" or size == 1024) \
		and output.begins_with("res://.godot/") and not output.contains("..") \
		and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(output)) \
		and (fixture or not smoke) and (not micro or id != &"plaster_aged") \
		and (not roughness_mips or not micro) \
		and (appearance.is_empty() or (id != &"plaster_aged" and size == 2048 and not micro and not roughness_mips))


func _select(folder: String, prefix: String, required_source: String) -> GeneratedPlasterPreview:
	var selected: GeneratedPlasterPreview
	for name: String in GeneratedPlasterPreview.available(folder):
		if not name.begins_with(prefix):
			continue
		var candidate := GeneratedPlasterPreview.new()
		if candidate.load_candidate(name,folder,id) != OK:
			continue
		if candidate.runtime_size != size:
			continue
		if not required_source.is_empty() and candidate.source_sha != required_source:
			continue
		if selected != null:
			push_error("Ambiguous review revisions for this material and resolution.")
			return null
		selected = candidate
	return selected


func _write() -> bool:
	var path := output.path_join("results.json")
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(report,"\t")+"\n")
	var error := file.get_error()
	file.close()
	return error == OK and DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path)) == OK


func _set_view(view: String) -> float:
	var floor_sample := id == &"cobble_stone"
	var wide := view == "wide"
	var extent := 20.0 if wide else 2.0
	stage.set_shape((6 if wide else 5) if floor_sample else (4 if wide else 1))
	var target := Vector3.ZERO if floor_sample else Vector3(0,10.0 if wide else 1.05,0)
	var d := 12.0 if wide else (2.5 if view == "grazing" else 0.8)
	var angle := deg_to_rad(20.0 if view == "grazing" else 55.0)
	var offset := Vector3(0,sin(angle),cos(angle)) if floor_sample else Vector3(cos(angle),0,sin(angle))
	stage._camera.global_position = target+offset*d
	stage._camera.look_at(target)
	return extent


func _materials(a: ORMMaterial3D,b: GeneratedPlasterPreview,base_review: GeneratedPlasterPreview,extent: float) -> Array[Material]:
	var left := MaterialVisuals.variant(a,extent,1.0) as ORMMaterial3D
	var right := MaterialVisuals.variant(b.material,extent,1.0) as ORMMaterial3D
	if left == null or right == null:
		return []
	for material: ORMMaterial3D in [left,right]:
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if id == &"plaster_aged":
		# World triplanar is already metric; no normalized UV compensation.
		left.uv1_scale = a.uv1_scale
		right.uv1_scale = b.material.uv1_scale
		if roughness_mips:
			right.orm_texture = filtered_orm
		return [left,right]
	if not appearance.is_empty():
		var base_macro := 0.14 if appearance == "wet" else 0.0
		var base_stone := 0.10 if appearance == "wet" else 0.0
		var a_finish := b.parallax(left,1.0,1.0,24,0.0,base_macro,base_stone)
		var b_finish := b.parallax(right,1.0,1.0,24,0.75 if appearance == "wet" else 0.0,0.14,0.10)
		if a_finish == null or b_finish == null:
			return []
		return [a_finish,b_finish]
	var pom_a := base_review.parallax(left,1.0,1.0,24,0.0,0.0,0.0)
	var pom_b := b.parallax(right,1.0,1.0,24,0.0,0.0,0.0)
	if pom_a == null or pom_b == null:
		return []
	if roughness_mips:
		pom_b.set_shader_parameter("orm_map",filtered_orm)
	return [pom_a,pom_b]


func _run() -> void:
	if not _parse() or DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		push_error("Require Forward+, material, size, fresh output; smoke requires explicit fixture.")
		quit(1)
		return
	var candidate_folder := source_root.path_join(str(id))
	var structured := id != &"plaster_aged"
	var prefix := "reliefmicro_" if micro or not appearance.is_empty() or (roughness_mips and structured) else ("reliefrgb_" if structured else "generated_")
	var candidate := _select(candidate_folder,prefix,"" if fixture else SOURCE_SHA[str(id)])
	if candidate == null or candidate.source_sha.is_empty():
		push_error("Missing or ambiguous verified RGB candidate. No substitute.")
		quit(1)
		return
	var base_review: GeneratedPlasterPreview
	var baseline: ORMMaterial3D
	var baseline_id := "canonical_master"
	if roughness_mips:
		base_review = candidate
		baseline = candidate.material
		baseline_id = candidate.revision
		filtered_orm = candidate.specular_filtered_orm()
		if filtered_orm == null:
			quit(1)
			return
	elif not appearance.is_empty():
		base_review = candidate
		baseline = candidate.material
		baseline_id = candidate.revision
	elif structured:
		var folder := baseline_root.path_join(str(id))
		base_review = _select(folder,"reliefrgb_" if micro else "relief_",candidate.source_sha if micro else "")
		if base_review == null or not base_review.is_relief_study or (not micro and not base_review.source_sha.is_empty()):
			push_error("Missing same-resolution matching baseline.")
			quit(1)
			return
		var unchanged := ["original.png","albedo.png","orm.png","depth.png","height16.png","mask.png"] if micro else DATA_MAPS
		for key: String in unchanged:
			var a := FileAccess.get_sha256(folder.path_join(base_review.revision).path_join(key))
			var b := FileAccess.get_sha256(candidate_folder.path_join(candidate.revision).path_join(key))
			if a.is_empty() or a != b:
				push_error("Data maps differ: "+key)
				quit(1)
				return
		baseline = base_review.material
		baseline_id = base_review.revision
	else:
		var catalog := MaterialCatalog.new()
		if catalog.load_catalog() != OK:
			quit(1)
			return
		baseline = MaterialVisuals.load_master(catalog,id) as ORMMaterial3D
	if baseline == null or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output)) != OK:
		quit(1)
		return
	var resolution := Vector2i(320,180) if fixture else Vector2i(1280,720)
	root.disable_3d = true
	viewport = SubViewport.new()
	viewport.size = resolution
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	stage = MaterialLabStage.new()
	stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	viewport.add_child(stage)
	stage._camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	stage.set_ground_visible(false)
	stage.set_quality(2)
	viewport.scaling_3d_scale = 1.0
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.use_taa = false
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	stage._camera.fov = 48.0
	report = {"complete":false,"fixture":fixture,"smoke":smoke,"material":id,"size":size,
		"source_sha256":candidate.source_sha,"candidate":candidate.revision,"candidate_manifest_sha256":candidate.candidate_manifest_sha,
		"baseline":baseline_id,"matched_data_maps":structured and not micro,"matched_non_normal_maps":micro,"comparison_kind":("appearance-" + appearance) if not appearance.is_empty() else ("roughness-mips" if roughness_mips else ("micro-normal" if micro else "rgb")), "same_candidate":roughness_mips or not appearance.is_empty(), "control_capture":roughness_mips or controlled, "resolution":[resolution.x,resolution.y],
		"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),
		"mode":"matched POM (24 layers, macro disabled)" if structured else ("same native world triplanar" if roughness_mips else "native world triplanar; geometry and import differ"),
		"cases":[]}
	if not appearance.is_empty():
		report["appearance_parameters"] = {"a_wetness":0.0,"b_wetness":0.75 if appearance == "wet" else 0.0,
			"a_macro":0.14 if appearance == "wet" else 0.0,"b_macro":0.14,
			"a_stone":0.10 if appearance == "wet" else 0.0,"b_stone":0.10}
	if not _write():
		quit(1)
		return
	for view: String in (["near"] if smoke else VIEWS):
		var extent := _set_view(view)
		var materials := _materials(baseline,candidate,base_review,extent)
		if materials.size() != 2:
			quit(1)
			return
		for light in (range(1) if smoke else range(MaterialLabStage.LIGHTS.size())):
			stage.set_light(light)
			# The procedural sky radiance may update incrementally after changing lights.
			# Settle it and bracket B with unchanged A for controlled comparisons.
			if roughness_mips or controlled:
				stage.set_material(materials[0])
				for frame in 48:
					await RenderingServer.frame_post_draw
			for side in (3 if roughness_mips or controlled else 2):
				stage.set_material(materials[side % 2])
				for frame in (12 if roughness_mips or controlled else 5):
					await RenderingServer.frame_post_draw
				var image := viewport.get_texture().get_image()
				var side_name: String = ["baseline","rgb","control"][side]
				var label := "%s_%d_%s" % [view,light,side_name]
				var path := output.path_join(label+".png")
				if image == null or image.get_size()!=resolution or image.save_png(path)!=OK:
					quit(1)
					return
				report["cases"].append({"view":view,"light":light,"light_name":MaterialLabStage.LIGHTS[light],
					"side":side_name,"camera":str(stage._camera.global_transform),
					"file":label+".png","sha256":FileAccess.get_sha256(path)})
				if not _write():
					quit(1)
					return
				print("CAPTURE ",label)
	report["complete"] = true
	quit(0 if _write() else 1)
