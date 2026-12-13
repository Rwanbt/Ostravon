extends SceneTree
## SDR output qualification with known scene-linear emissive radiance (not physical lux).
const LEVELS := [0.0, 0.01, 0.04, 0.18, 0.5, 1.0, 2.0, 4.0, 8.0, 16.0]
const CELL := 64
const HEIGHT := 128
var environment: Environment
var output: String

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or RegEx.create_from_string("^res://[.]godot/cinematic-tonemap-[a-zA-Z0-9_-]+$").search(args[0]) == null or RenderingServer.get_current_rendering_method() != "forward_plus" or DisplayServer.get_name() == "headless":
		push_error("A fresh output directory and a real Forward+ renderer are required")
		quit(1)
		return
	output = args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output) != OK:
		push_error("Cannot create fresh output directory")
		quit(1)
		return
	root.size = Vector2i(CELL * LEVELS.size(), HEIGHT)
	_build_chart()
	var rows: Array[Dictionary] = []
	for config in [["linear", Environment.TONE_MAPPER_LINEAR, 1.0, 1.25], ["agx_reference", Environment.TONE_MAPPER_AGX, 1.0, 1.25], ["agx_lower", Environment.TONE_MAPPER_AGX, 0.8, 1.25], ["agx_soft", Environment.TONE_MAPPER_AGX, 1.0, 1.10]]:
		var row := await _capture(config)
		if row.is_empty():
			quit(1)
			return
		rows.append(row)
	var checks := _validate(rows)
	var file := FileAccess.open(output.path_join("report.json"), FileAccess.WRITE)
	if file == null:
		push_error("Cannot write report")
		quit(1)
		return
	file.store_string(JSON.stringify({"renderer": RenderingServer.get_current_rendering_method(), "device": RenderingServer.get_video_adapter_name(), "levels": LEVELS, "rows": rows, "checks": checks}, "\t"))
	file.close()
	print("CINEMATIC TONEMAP ", checks)
	quit(0 if not checks.values().has(false) else 1)

func _build_chart() -> void:
	var world := WorldEnvironment.new()
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.tonemap_agx_white = 16.29
	world.environment = environment
	root.add_child(world)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.0
	camera.position.z = 3.0
	root.add_child(camera)
	camera.make_current()
	var shader := Shader.new()
	shader.code = "shader_type spatial; render_mode unshaded, fog_disabled; uniform float radiance = 0.0; void fragment() { ALBEDO = vec3(radiance); }"
	for i in LEVELS.size():
		var patch := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.94, 1.8)
		patch.mesh = quad
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("radiance", LEVELS[i])
		patch.material_override = material
		patch.position.x = float(i) - (LEVELS.size() - 1) * 0.5
		root.add_child(patch)

func _capture(config: Array) -> Dictionary:
	environment.tonemap_mode = config[1]
	environment.tonemap_exposure = config[2]
	environment.tonemap_agx_contrast = config[3]
	for frame in 24:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or image.get_width() != CELL * LEVELS.size() or image.get_height() != HEIGHT:
		push_error("Unexpected capture dimensions")
		return {}
	var name: String = config[0]
	var path := output.path_join(name + ".png")
	if image.save_png(path) != OK:
		push_error("Cannot save chart")
		return {}
	var values: Array[float] = []
	var max_chroma := 0.0
	for i in LEVELS.size():
		var sum := 0.0
		for y in range(HEIGHT / 2 - 4, HEIGHT / 2 + 4):
			for x in range(i * CELL + CELL / 2 - 4, i * CELL + CELL / 2 + 4):
				var color := image.get_pixel(x, y)
				sum += (color.r + color.g + color.b) / 3.0
				max_chroma = maxf(max_chroma, maxf(color.r, maxf(color.g, color.b)) - minf(color.r, minf(color.g, color.b)))
		values.append(sum / 64.0)
	return {"name": name, "exposure": config[2], "contrast": config[3], "values": values, "max_chroma": max_chroma, "sha256": FileAccess.get_sha256(path)}

func _validate(rows: Array[Dictionary]) -> Dictionary:
	var reference: Array = rows[1].values
	var monotonic := true
	for i in range(1, reference.size()):
		monotonic = monotonic and reference[i] >= reference[i - 1]
	return {"monotonic": monotonic, "neutral": rows[1].max_chroma <= 2.0 / 255.0,
		"middle_gray_visible": reference[3] > 0.2 and reference[3] < 0.8,
		"highlight_separation": reference[7] - reference[5] > 4.0 / 255.0,
		"exposure_response": rows[2].values[3] < reference[3],
		"linear_clips": rows[0].values[6] >= 0.99}
