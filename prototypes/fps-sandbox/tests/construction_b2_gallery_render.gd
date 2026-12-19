extends SceneTree

## Gallery renders for the B.2 pilot kit (run WITHOUT --headless, Godot 4.7.2):
## wall variant lineup, component lineup and technical V2 join/rim kit.
## Usage: godot --path <project> --script res://tests/construction_b2_gallery_render.gd -- --outdir=<abs dir>

const MaterialLibrary = preload("res://labs/construction_lab/construction_material_library_b2.gd")
const B2_DIR := "res://assets/environment/construction/b2/glb/"
const MODELS := {
	"foundation": "ostravon-b2-pine-foundation-a-v1.glb",
	"floor": "ostravon-b2-pine-floor-a-v1.glb",
	"wall": "ostravon-b2-pine-wall-planks-a-v1.glb",
	"wall_vertical": "ostravon-b2-pine-wall-vertical-b-v1.glb",
	"wall_halflog": "ostravon-b2-pine-wall-halflog-c-v1.glb",
	"post": "ostravon-b2-pine-post-a-v1.glb",
	"beam_1m": "ostravon-b2-pine-beam-1m-a-v1.glb",
	"beam_2m": "ostravon-b2-pine-beam-2m-a-v1.glb",
	"rope": "ostravon-b2-rope-lashing-v1.glb",
	"corner_trim": "ostravon-b2-corner-trim-a-v1.glb",
	"rim_floor": "ostravon-b2-rim-floor-a-v1.glb",
	"rim_foundation": "ostravon-b2-rim-foundation-a-v1.glb",
}
var _checks: int = 0
var _failures: int = 0
var _library: ConstructionMaterialLibraryB2


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	_failures += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])


func _frames(count: int) -> void:
	for index in count:
		await process_frame


func _run() -> void:
	var out_dir := ProjectSettings.globalize_path("user://b2_gallery")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--outdir="):
			out_dir = arg.trim_prefix("--outdir=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	_library = MaterialLibrary.new()
	_expect(await _render_wall_lineup(out_dir + "/b2_kit_walls_lineup.png"),
		"Wall variant lineup renders")
	_expect(await _render_components(out_dir + "/b2_kit_components.png"),
		"Component lineup renders")
	_expect(await _render_technical(out_dir + "/b2_kit_technical.png"),
		"Technical join/rim kit renders")
	print("Construction B.2 gallery: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _build_stage() -> Node3D:
	var stage := Node3D.new()
	stage.name = "B2GalleryStage"
	root.add_child(stage)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.56, 0.66, 0.76, 1.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.92, 0.95, 1.0, 1.0)
	environment.ambient_light_energy = 0.62
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	stage.add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.92, 0.82, 1.0)
	sun.shadow_enabled = true
	stage.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25.0, 145.0, 0.0)
	fill.light_energy = 0.35
	fill.light_color = Color(0.75, 0.86, 1.0, 1.0)
	stage.add_child(fill)
	var ground_body := StaticBody3D.new()
	ground_body.position = Vector3(0.0, -0.1, 0.0)
	var ground_mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(18.0, 0.2, 12.0)
	ground_mesh.mesh = box
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color(0.44, 0.46, 0.43)
	ground_material.roughness = 0.95
	ground_mesh.material_override = ground_material
	ground_body.add_child(ground_mesh)
	stage.add_child(ground_body)
	var camera := Camera3D.new()
	camera.name = "GalleryCamera"
	camera.fov = 58.0
	camera.current = true
	stage.add_child(camera)
	return stage


func _add_model(stage: Node3D, key: String, position: Vector3, rotation_degrees: Vector3 = Vector3.ZERO) -> Node3D:
	var path := B2_DIR + str(MODELS.get(key, ""))
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("Missing B.2 model: %s" % path)
		return null
	var instance := packed.instantiate() as Node3D
	if instance == null:
		return null
	instance.position = position
	instance.rotation_degrees = rotation_degrees
	stage.add_child(instance)
	_library.apply_to(instance)
	return instance


func _add_label(stage: Node3D, text: String, position: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = position
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 34
	label.pixel_size = 0.008
	label.modulate = Color(1.0, 0.95, 0.80, 1.0)
	label.outline_modulate = Color(0.04, 0.04, 0.04, 0.95)
	label.outline_size = 8
	stage.add_child(label)


func _capture(stage: Node3D, camera_position: Vector3, target: Vector3, out_path: String) -> Image:
	var camera := stage.get_node("GalleryCamera") as Camera3D
	camera.position = camera_position
	camera.look_at(target, Vector3.UP)
	await _frames(20)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(out_path)
	stage.queue_free()
	for index in 4:
		await process_frame
	return image


func _render_wall_lineup(out_path: String) -> bool:
	var stage := _build_stage()
	_add_model(stage, "wall", Vector3(-2.35, 0.0, 0.0))
	_add_model(stage, "wall_vertical", Vector3(0.0, 0.0, 0.0))
	_add_model(stage, "wall_halflog", Vector3(2.35, 0.0, 0.0))
	var image := await _capture(stage, Vector3(0.0, 1.5, -5.4), Vector3(0.0, 1.25, 0.0), out_path)
	return _non_blank(image)


func _render_components(out_path: String) -> bool:
	var stage := _build_stage()
	_add_model(stage, "foundation", Vector3(-2.0, 0.0, 0.0))
	_add_model(stage, "floor", Vector3(-2.0, 0.30, 0.0))
	_add_model(stage, "post", Vector3(-0.2, 0.0, 0.2))
	_add_model(stage, "rope", Vector3(-0.2, 0.95, 0.2))
	_add_model(stage, "beam_2m", Vector3(0.8, 0.0, 0.95))
	_add_model(stage, "beam_1m", Vector3(0.8, 0.0, -0.05))
	var image := await _capture(stage, Vector3(0.0, 1.9, -5.6), Vector3(0.0, 0.9, 0.2), out_path)
	return _non_blank(image)


func _render_technical(out_path: String) -> bool:
	var stage := _build_stage()
	_add_model(stage, "corner_trim", Vector3(-1.4, 0.0, 0.0))
	_add_model(stage, "rim_floor", Vector3(0.3, 0.0, -0.35), Vector3(0.0, 90.0, 0.0))
	_add_model(stage, "rim_foundation", Vector3(0.3, 0.0, 0.45), Vector3(0.0, 90.0, 0.0))
	var image := await _capture(stage, Vector3(0.0, 1.55, -4.0), Vector3(0.0, 0.75, 0.0), out_path)
	return _non_blank(image)


func _non_blank(image: Image) -> bool:
	if image == null or image.get_width() < 800 or image.get_height() < 600:
		return false
	var colors: Dictionary = {}
	var luminance_sum := 0.0
	var width := image.get_width()
	var height := image.get_height()
	for y in range(0, height, 24):
		for x in range(0, width, 24):
			var color := image.get_pixel(x, y)
			var key := Color(snappedf(color.r, 0.05), snappedf(color.g, 0.05), snappedf(color.b, 0.05))
			colors[key] = true
			luminance_sum += color.r * 0.2126 + color.g * 0.7152 + color.b * 0.0722
	var samples := float(int(ceil(width / 24.0)) * int(ceil(height / 24.0)))
	return colors.size() >= 8 and luminance_sum / maxf(1.0, samples) > 0.08
