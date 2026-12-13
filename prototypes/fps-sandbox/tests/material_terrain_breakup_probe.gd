extends SceneTree
## Actual staged terrain RGB candidates, 64m static opt-in macro breakup A/B/A.
const Terrain = preload("res://systems/materials/terrain/material_terrain_reference.gd")
const SIZE := Vector2i(1280,720)
const IDS := [&"soil_dry",&"rock_natural",&"sand_dry",&"grass_ground"]
const REVISIONS := ["refinedrgb_d53df69a0a77","refinedrgb_2daed114ecc1","refinedrgb_a97b580c85a5","refinedrgb_cd0941866906"]
const SOURCE_HASHES := ["5f2c4174e4bcb47937407371e75a342cdb8ebce7ec5587729fdbfaa0c5befed7","8aafae1183b49b5087af4add7f282d3226839e53ba1ea7741f9005dc2e658825","d59e277d26f401ecec7cdcb4f01e1fc0be475f83611d0b6ddfc3f9bd3fb49fe6","04b8f97873cf871d38a51b3250bcb54a009e2710f3ac5568c385d3b8739184cb"]
func _initialize() -> void:
	_run.call_deferred()

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus" or RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU:
		_fail("Expected real GPU and fresh output")
		return
	var out := args[0]
	if RegEx.create_from_string("^res://[.]godot/[a-zA-Z0-9_-]+$").search(out) == null or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(out)) or DirAccess.make_dir_absolute(ProjectSettings.globalize_path(out)) != OK:
		_fail("Expected fresh direct child of .godot")
		return
	var layers: Array[ORMMaterial3D] = []
	var tiles := Vector4.ZERO
	var records: Array[Dictionary] = []
	for i in IDS.size():
		var id: StringName = IDS[i]
		var review := GeneratedPlasterPreview.new()
		if review.load_candidate(REVISIONS[i],GeneratedPlasterPreview.SOURCE_ROOT.path_join(str(id)),id) != OK or review.source_sha != SOURCE_HASHES[i]:
			_fail("Invalid real candidate " + str(id))
			return
		layers.append(review.material)
		tiles[i] = GeneratedPlasterPreview.rgb_profile(id)[0]
		records.append({"id":str(id),"revision":review.revision,"source_sha256":review.source_sha,"manifest_sha256":review.candidate_manifest_sha})
	var material := Terrain.create_layered_material(layers,tiles,0.0,0.14,0.0)
	var terrain := Node3D.new()
	for z: int in range(-4,4):
		for x: int in range(-4,4):
			terrain.add_child(Terrain._build_chunk(Vector2i(x,z)*Terrain.CHUNK_SIZE,material))
	if terrain == null:
		_fail("Cannot bind terrain layers")
		return
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(640,360)
	root.disable_3d = true
	var viewport := SubViewport.new()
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
	var stage := MaterialLabStage.new()
	viewport.add_child(stage)
	stage.set_ground_visible(false)
	stage._sample.hide()
	stage.set_quality(2)
	viewport.use_taa = false
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	stage._sun.light_color = Color.WHITE
	stage._sun.light_energy = 1.4
	viewport.add_child(terrain)
	stage._camera.global_position = Vector3(40,42,52)
	stage._camera.look_at(Vector3.ZERO)
	stage._camera.fov = 48.0
	for i in 48:
		await RenderingServer.frame_post_draw
	var captures: Array[Dictionary] = []
	for i in 3:
		var strength := 0.8 if i == 1 else 0.0
		if not Terrain.set_breakup(material,strength,8.0):
			_fail("Breakup parameter failed")
			return
		for j in 12:
			await RenderingServer.frame_post_draw
		var filename: String = ["baseline.png","breakup.png","control.png"][i]
		var path := out.path_join(filename)
		var im := viewport.get_texture().get_image()
		if im == null or im.get_size()!=SIZE or im.save_png(path)!=OK:
			_fail("Capture failed")
			return
		captures.append({"file":filename,"breakup_strength":strength,"sha256":FileAccess.get_sha256(path)})
	var report := {"completed":true,"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"resolution":[SIZE.x,SIZE.y],"layers":records,"extent_m":[64,64],"chunks":64,"breakup_scale_m":8.0,"captures":captures,"control_identical":captures[0]["sha256"]==captures[2]["sha256"],"qualification":"Static candidate terrain review, no master promotion or performance claim"}
	var f := FileAccess.open(out.path_join("manifest.json"),FileAccess.WRITE)
	if f == null:
		_fail("Cannot write manifest")
		return
	f.store_string(JSON.stringify(report,"\t")+"\n")
	f.close()
	print("Terrain macro breakup review complete: ", report["control_identical"])
	quit(0)
