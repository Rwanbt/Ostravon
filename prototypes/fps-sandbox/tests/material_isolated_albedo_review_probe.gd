extends SceneTree
## GPU comparison of isolated albedo-only artistic review, never a production loader.
## Usage: -- res://.godot/review_folder res://.godot/fresh_output
const SIZE := Vector2i(1280,720)
const IDS := ["brick_red","cobble_stone","plaster_aged","carbon_composite","fabric_technical"]
var viewport: SubViewport
var stage: MaterialLabStage
var report: Dictionary = {}
var out := ""

func _initialize() -> void:
	_run.call_deferred()

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)

func _safe_folder(path: String) -> bool:
	if RegEx.create_from_string("^res://[.]godot/([a-zA-Z0-9_-]+/)*[a-zA-Z0-9_-]+$").search(path) == null:
		return false
	var parent := "res://"
	for component: String in path.trim_prefix("res://").split("/",false):
		var dir := DirAccess.open(parent)
		if dir == null or dir.is_link(component) or not dir.dir_exists(component):
			return false
		parent = parent.path_join(component)
	return true

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus" or RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU:
		_fail("Real Forward+ GPU and isolated input/output required")
		return
	var source := args[0]
	out = args[1]
	if not _safe_folder(source):
		_fail("Invalid review input")
		return
	var output_parent := DirAccess.open("res://.godot")
	if RegEx.create_from_string("^res://[.]godot/[a-zA-Z0-9_-]+$").search(out) == null or output_parent == null or output_parent.is_link(out.get_file()) or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(out)) or FileAccess.file_exists(out):
		_fail("Fresh output required")
		return
	var directional := not FileAccess.file_exists(source.path_join("review_manifest.json"))
	var manifest_name := "review.json" if directional else "review_manifest.json"
	var manifest_path := source.path_join(manifest_name)
	if DirAccess.open(source).is_link(manifest_name):
		_fail("Linked review manifest")
		return
	var file := FileAccess.open(manifest_path,FileAccess.READ)
	if file == null or file.get_length() > 262144:
		_fail("Missing review manifest")
		return
	var rows: Variant = JSON.parse_string(file.get_as_text())
	if directional:
		if not rows is Dictionary or rows.get("completed") != true:
			_fail("Incomplete directional review")
			return
		rows = rows.get("materials")
	if not rows is Array or rows.is_empty() or rows.size() > 5:
		_fail("Invalid review list")
		return
	if DirAccess.make_dir_absolute(ProjectSettings.globalize_path(out)) != OK:
		_fail("Cannot create output")
		return
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(640,360)
	root.disable_3d = true
	viewport = SubViewport.new()
	viewport.size = SIZE
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var preview := TextureRect.new()
	preview.texture = viewport.get_texture()
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	root.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage = MaterialLabStage.new()
	viewport.add_child(stage)
	stage.set_ground_visible(false)
	stage.set_quality(2)
	viewport.use_taa = false
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	stage._camera.fov = 48.0
	stage.set_light(0)
	stage._sun.light_color = Color.WHITE
	stage._sun.light_energy = 1.4
	stage._fill.light_energy = 0.0
	stage._environment.ambient_light_color = Color.WHITE
	stage._environment.ambient_light_energy = 0.65
	report = {"complete":false,"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"resolution":[SIZE.x,SIZE.y],"input_manifest_sha256":FileAccess.get_sha256(manifest_path),"materials":[],"captures":[],"controls":[]}
	var seen := {}
	for row: Dictionary in rows:
		var mid: String = row.get("id","")
		var rev: String = row.get("parent_revision","")
		var valid_contract: bool = (mid in ["carbon_composite","fabric_technical"] and row.get("review_only") == true and row.get("other_maps_byte_identical") == true) if directional else (mid in ["brick_red","cobble_stone","plaster_aged"] and row.get("contract") == "masonry-artistic-review-v1" and row.get("derived_maps") == ["albedo.png"] and row.get("provisional_seam_gate") == true)
		if mid not in IDS or seen.has(mid) or not valid_contract:
			_fail("Invalid isolated albedo contract")
			return
		seen[mid] = true
		var folder := source.path_join(mid)
		if not _safe_folder(folder):
			_fail("Invalid review folder")
			return
		var parent_root := GeneratedPlasterPreview.SOURCE_ROOT.path_join(mid)
		var parent_manifest := parent_root.path_join(rev).path_join("manifest.json")
		var review := GeneratedPlasterPreview.new()
		if review.load_candidate(rev,parent_root,StringName(mid)) != OK or review.source_sha != row.get("source_sha256") or FileAccess.get_sha256(parent_manifest) != row.get("parent_manifest_sha256"):
			_fail("Parent candidate mismatch: " + mid)
			return
		var parent_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(parent_manifest))
		var row_file := "review.json" if directional else "manifest.json"
		if DirAccess.open(folder).is_link(row_file):
			_fail("Linked material manifest")
			return
		var actual: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(row_file)))
		if not parent_data is Dictionary or actual != row or parent_data.get("files") != row.get("parent_files") or not row.get("files") is Dictionary or row["files"].size() != parent_data["files"].size():
			_fail("Manifest lineage mismatch: " + mid)
			return
		var dir := DirAccess.open(folder)
		for key: String in parent_data["files"]:
			if dir.is_link(key) or not row["files"].has(key) or FileAccess.get_sha256(folder.path_join(key)) != row["files"][key] or (key != "albedo.png" and row["files"][key] != parent_data["files"][key]):
				_fail("Unexpected derived map: " + key)
				return
		var albedo := Image.load_from_file(folder.path_join("albedo.png"))
		if albedo == null or albedo.get_size() != Vector2i(review.material.albedo_texture.get_size()) or albedo.generate_mipmaps() != OK:
			_fail("Invalid derived image")
			return
		var variant := review.material.duplicate() as ORMMaterial3D
		variant.albedo_texture = ImageTexture.create_from_image(albedo)
		report["materials"].append({"id":mid,"parent_revision":rev,"source_sha256":review.source_sha,"parent_manifest_sha256":row["parent_manifest_sha256"],"review_manifest_sha256":FileAccess.get_sha256(folder.path_join(row_file)),"derived_albedo_sha256":row["files"]["albedo.png"]})
		for wide: bool in [false,true]:
			var floor_surface := mid == "cobble_stone"
			var masonry := mid in ["brick_red","cobble_stone","plaster_aged"]
			var large := wide and masonry
			var extent := 20.0 if large else 2.0
			stage.set_shape((6 if large else 5) if floor_surface else (4 if large else 1))
			var target := Vector3.ZERO if floor_surface else Vector3(0,10.0 if large else 1.05,0)
			var direction := Vector3(0,0.65,0.76) if floor_surface else Vector3(0.25,0.08,1.0)
			var distance := 12.0 if large else (2.8 if wide else (0.9 if masonry else clampf(float(parent_data["tile_meters"][0])*0.9,0.18,1.4)))
			stage._camera.global_position = target+direction.normalized()*distance
			stage._camera.look_at(target)
			var a := MaterialVisuals.variant(review.material,extent,review.material.normal_scale)
			var b := MaterialVisuals.variant(variant,extent,variant.normal_scale)
			for mat: BaseMaterial3D in [a,b]:
				mat.uv1_triplanar = false
				mat.uv1_world_triplanar = false
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			stage.set_material(a)
			for i in 32:
				await RenderingServer.frame_post_draw
			var captures: Array[String] = []
			for i in 3:
				stage.set_material(b if i==1 else a)
				for j in 10:
					await RenderingServer.frame_post_draw
				var name := "%s_%s_%s.png" % [mid,"wide" if wide else "near",["a","b","control"][i]]
				var path := out.path_join(name)
				var im := viewport.get_texture().get_image()
				if im == null or im.get_size()!=SIZE or im.save_png(path)!=OK:
					_fail("Cannot capture " + name)
					return
				var digest := FileAccess.get_sha256(path)
				captures.append(digest)
				report["captures"].append({"id":mid,"view":"wide" if wide else "near","side":["a","b","control"][i],"file":name,"sha256":digest,"camera":str(stage._camera.global_transform)})
				print("CAPTURE ",name)
			report["controls"].append({"id":mid,"view":"wide" if wide else "near","identical":captures[0]==captures[2]})
	report["complete"] = true
	var result := FileAccess.open(out.path_join("manifest.json"),FileAccess.WRITE)
	if result == null:
		_fail("Cannot save report")
		return
	result.store_string(JSON.stringify(report,"\t")+"\n")
	result.close()
	quit(0)
