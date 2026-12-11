extends SceneTree
## Actual rendering smoke (GPU or explicitly selected software Vulkan).
## No timings reported: this probe checks images, not performance.
const OUTPUT := "res://.godot/parallax-render-proof"
var _viewport: SubViewport
var _stage: MaterialLabStage

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("A rendering display is required.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	root.size = Vector2i(640, 480)
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(480, 360)
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_stage = MaterialLabStage.new()
	_viewport.add_child(_stage)
	_stage.set_quality(1)
	var catalog := MaterialCatalog.new()
	if catalog.load_catalog() != OK:
		quit(1)
		return
	for id: StringName in [&"cobble_stone", &"brick_red", &"plaster_aged"]:
		var master := MaterialVisuals.load_master(catalog, id) as ORMMaterial3D
		var candidate := MaterialVisuals.variant(master, 2.0, 1.0) as ORMMaterial3D
		candidate.uv1_triplanar = false
		_stage.set_shape(5 if id == &"cobble_stone" else 1)
		_stage.set_distance(0.65)
		_stage.set_floor_angle(25.0)
		if id != &"cobble_stone":
			_stage._camera.position = Vector3(1.7, 1.4, 2.1)
			_stage._camera.look_at(Vector3(0, 1.05, 0))
		var macro := MaterialVisuals.variation(catalog, id, candidate, 1, 0.0, 0.14, 0.10)
		if not await _capture(macro, "%s_macro" % id):
			quit(1)
			return
		if id == &"plaster_aged":
			if not await _capture(MaterialVisuals.variation(catalog, id, candidate, 2, 0.0),
					"plaster_stochastic"):
				quit(1)
				return
			continue
		for strength in [0.0, 1.0]:
			var pom := MaterialVisuals.parallax(catalog, id, candidate, 1.0, strength, 24, 0.0)
			if not await _capture(pom, "%s_pom_%d" % [id, int(strength)]):
				quit(1)
				return
	print("RENDER PROBE COMPLETE: ", RenderingServer.get_video_adapter_name(),
		" / ", RenderingServer.get_current_rendering_method())
	quit()

func _capture(material: Material, label: String) -> bool:
	if material == null:
		push_error("Missing material: " + label)
		return false
	_stage.set_material(material)
	for frame in 5:
		await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(OUTPUT + "/" + label + ".png") != OK:
		push_error("Invalid render: " + label)
		return false
	print("CAPTURE ", label)
	return true
