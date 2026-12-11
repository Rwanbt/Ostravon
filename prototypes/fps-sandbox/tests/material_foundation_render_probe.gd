extends SceneTree

const OUTPUT := "res://.godot/foundation-proof"
const DETAILS := preload("res://systems/materials/architecture/architectural_details.gd")
var viewport: SubViewport
var stage: MaterialLabStage
var sample: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	viewport = SubViewport.new()
	viewport.size = Vector2i(640, 360)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	stage = MaterialLabStage.new()
	viewport.add_child(stage)
	stage.set_sample_visible(false)
	stage.set_quality(1)
	stage._camera.fov = 48.0
	if "--terrain-pbr-only" not in OS.get_cmdline_user_args():
		if not await _render_architecture_and_procedural():
			quit(1)
			return
	stage.set_ground_visible(false)
	for i in 2:
		_set_sample(MaterialTerrainReference.build_textured(float(i) * 0.65, 0.14), Vector3(10, 15, 20), Vector3.ZERO)
		if not await _capture("terrain_pbr_%d" % i):
			quit(1)
			return
	print("RENDER ", RenderingServer.get_video_adapter_name(), " / ", RenderingServer.get_current_rendering_method())
	quit()


func _render_architecture_and_procedural() -> bool:
	for i in 2:
		var facade := MaterialArchitectureReference.build(float(i))
		if i == 1:
			DETAILS.decorate(facade)
			var material := facade.get_node("Module0").material_override as ShaderMaterial
			material.set_shader_parameter("context_amounts", Vector4(0.65, 0.45, 0.30, 0.0))
		_set_sample(facade, Vector3(0, 1.7, 7.6), Vector3(0,1.5,0))
		if not await _capture("facade_%d" % i):
			return false
	stage.set_ground_visible(false)
	for i in 2:
		_set_sample(MaterialTerrainReference.build(float(i) * 0.65, 0.14), Vector3(10, 15, 20), Vector3.ZERO)
		if not await _capture("terrain_%d" % i):
			return false
	return true


func _set_sample(node: Node3D, eye: Vector3, target: Vector3) -> void:
	if sample != null:
		stage.remove_child(sample)
		sample.queue_free()
	sample = node
	stage.add_child(sample)
	stage._camera.position = eye
	stage._camera.look_at(target)


func _capture(label: String) -> bool:
	for frame in 5:
		await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(OUTPUT.path_join(label + ".png")) != OK:
		return false
	print("CAPTURE ", label)
	return true
