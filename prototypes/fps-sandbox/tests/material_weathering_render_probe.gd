extends SceneTree
## Actual rendering proof only; no hardware performance claims.
const OUTPUT := "res://.godot/weathering-proof"
var viewport: SubViewport
var stage: MaterialLabStage

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	viewport = SubViewport.new()
	viewport.size = Vector2i(320, 240)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	stage = MaterialLabStage.new()
	viewport.add_child(stage)
	stage.set_quality(1)
	stage.set_shape(1)
	stage.set_distance(0.65)
	var catalog := MaterialCatalog.new()
	if catalog.load_catalog() != OK:
		quit(1)
		return
	var amounts := Vector4(0.8, 0.65, 0.7, 0.8)
	for id: StringName in [&"brick_red", &"cobble_stone", &"plaster_aged"]:
		var master := MaterialVisuals.load_master(catalog, id) as ORMMaterial3D
		var candidate := MaterialVisuals.variant(master, 2.0, 1.0) as ORMMaterial3D
		candidate.uv1_triplanar = false
		var material: ShaderMaterial
		if id == &"brick_red":
			material = MaterialVisuals.parallax(catalog, id, candidate, 1.0, 1.0, 24, 0.0)
		else:
			material = MaterialVisuals.variation(catalog, id, candidate, 2 if id == &"plaster_aged" else 1, 0.0)
		if material == null:
			quit(1)
			return
		stage.set_shape(5 if id == &"cobble_stone" else 1)
		stage.set_floor_angle(40.0)
		var baseline := await _capture(material, "%s_dry" % id)
		if not MaterialWeathering.apply(material, id, amounts if id != &"cobble_stone" else Vector4(0.8, 0.65, 0.7, 0.0),
				0.05 if id != &"cobble_stone" else 0.0, Vector3(0.35, 1.85, 0.0)):
			quit(1)
			return
		var weathered := await _capture(material, "%s_weathered" % id)
		if baseline == null or weathered == null or baseline.get_data() == weathered.get_data():
			push_error("Weathering did not affect pixels: " + str(id))
			quit(1)
			return
		MaterialWeathering.apply(material, id, Vector4.ZERO, 0.0, Vector3.ZERO)
		var reset := await _capture(material, "%s_reset" % id)
		if reset == null or baseline.get_data() != reset.get_data():
			push_error("Zero reset not pixel identical: " + str(id))
			quit(1)
			return
		print("PIXEL RESET IDENTICAL ", id)
	print("RENDER ", RenderingServer.get_video_adapter_name(), " / ", RenderingServer.get_current_rendering_method())
	quit()

func _capture(material: ShaderMaterial, name: String) -> Image:
	stage.set_material(material)
	for frame in 5:
		await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(OUTPUT.path_join(name + ".png")) != OK:
		return null
	print("CAPTURE ", name)
	return image
