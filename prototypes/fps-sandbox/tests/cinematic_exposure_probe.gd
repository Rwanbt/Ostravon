extends SceneTree
## Measure native metering through a constant scene-linear gray patch while
## the surrounding scene luminance changes. No screenshot readback at runtime.
const Exposure = preload("res://systems/lighting/cinematic_exposure.gd")
var meter := Exposure.new()
var background: ShaderMaterial
var camera: Camera3D
var output: String
var samples: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or RegEx.create_from_string("^res://[.]godot/cinematic-exposure-[a-zA-Z0-9_-]+$").search(args[0]) == null or DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		quit(1)
		return
	output = args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output) != OK:
		quit(1)
		return
	root.size = Vector2i(320, 160)
	Engine.max_fps = 60
	_build_scene()
	await _settle("fixed_dark", 0.05, 0.5)
	await _settle("fixed_bright", 2.0, 0.5)
	if not meter.apply(camera, true, Exposure.Mode.WIDE):
		quit(1)
		return
	await _settle("auto_bright", 2.0, 4.0)
	await _settle("auto_dark", 0.05, 4.0)
	await _settle("auto_return", 2.0, 4.0)
	meter.restore()
	await _settle("restored", 2.0, 0.5)
	var checks := {"fixed_stable": absf(samples.fixed_dark[-1].gray - samples.fixed_bright[-1].gray) <= 2.0 / 255.0,
		"dark_adaptation": samples.auto_dark[-1].gray > samples.auto_bright[-1].gray + 4.0 / 255.0,
		"bright_recovery": samples.auto_return[-1].gray < samples.auto_dark[-1].gray - 4.0 / 255.0,
		"bounded_gray": samples.auto_bright[-1].gray >= 0.25 and samples.auto_dark[-1].gray <= 0.65,
		"restored": absf(samples.restored[-1].gray - samples.fixed_bright[-1].gray) <= 2.0 / 255.0}
	var report := FileAccess.open(output.path_join("report.json"), FileAccess.WRITE)
	if report == null:
		quit(1)
		return
	report.store_string(JSON.stringify({"device": RenderingServer.get_video_adapter_name(), "samples": samples, "checks": checks}, "\t"))
	report.close()
	print("CINEMATIC EXPOSURE GPU ", checks)
	quit(0 if not checks.values().has(false) else 1)

func _build_scene() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.environment.background_mode = Environment.BG_COLOR
	root.add_child(world)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.0
	camera.position.z = 3.0
	root.add_child(camera)
	camera.make_current()
	background = _patch(Vector2(5, 3), 0.0, 0.05)
	_patch(Vector2(0.35, 0.35), 0.1, 0.18)

func _patch(size: Vector2, depth: float, radiance: float) -> ShaderMaterial:
	var node := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = size
	node.mesh = quad
	node.position.z = depth
	var shader := Shader.new()
	shader.code = "shader_type spatial; render_mode unshaded, fog_disabled; uniform float radiance; void fragment() { ALBEDO = vec3(radiance); }"
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("radiance", radiance)
	node.material_override = material
	root.add_child(node)
	return material

func _settle(label: String, radiance: float, seconds: float) -> void:
	background.set_shader_parameter("radiance", radiance)
	var start := Time.get_ticks_msec()
	var elapsed := 0.0
	var next_sample := 0.0
	var values: Array[Dictionary] = []
	var image: Image
	while elapsed < seconds or values.is_empty():
		await RenderingServer.frame_post_draw
		elapsed = float(Time.get_ticks_msec() - start) / 1000.0
		if elapsed >= next_sample or elapsed >= seconds:
			image = root.get_texture().get_image()
			var pixel := image.get_pixel(image.get_width() / 2, image.get_height() / 2)
			values.append({"seconds": elapsed, "gray": pixel.r})
			next_sample = elapsed + 0.25
	samples[label] = values
	if image.save_png(output.path_join(label + ".png")) != OK:
		push_error("Unable to save exposure capture")
		quit(1)
