extends SceneTree
## GPU-only qualification; no production scene, material or project settings modified.
## Run: godot --path . --rendering-method forward_plus --script res://tests/cinematic_native_shadow_probe.gd -- --output=/tmp/ostravon-native-shadow

const Field := preload("res://systems/lighting/cinematic_cloud_field.gd")
const SIZE := Vector2i(512, 512)
const VIEW_WIDTH := 90.0
const SUN_VECTOR := Vector3(0.6, 1.0, 0.3)
const PROXY_HEIGHT := 24.0
const CLOUD_ALTITUDE := 36.0
const PLANE_SIZE := 40.0
const PERIOD := 80.0
const COVERAGE := 0.52
const THRESHOLD := 1.0 - COVERAGE + 0.06
const PHASE := Vector2(0.1, 0.2)
const GRID := 2.0
const MIN_DARKENING := 0.06

var viewport: SubViewport
var camera: Camera3D
var sun: DirectionalLight3D
var caster: MeshInstance3D
var field: Image
var texture: ImageTexture
var solid: StandardMaterial3D
var output: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_fail("GPU viewport required; do not use --headless")
		return
	output = _output_path()
	if output.is_empty() or DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output) != OK:
		_fail("Pass a fresh absolute --output= directory")
		return
	_build_scene()
	field = Field.generate()
	texture = ImageTexture.create_from_image(field)
	var cases: Array[Dictionary] = []
	for name: String in ["no_caster", "cube_visible", "cube_shadow_only", "plane_solid", "plane_alpha_full", "plane_alpha_cloud", "mesh_opaque_cloud", "plane_solid_short_range"]:
		var result := await _run_case(name)
		if result.is_empty():
			_fail("Capture failed: " + name)
			return
		cases.append(result)
		print(JSON.stringify(result))
	# Controls establish that native shadow-only geometry works before interpreting alpha.
	var baseline_ok: bool = cases[0]["pass"] and cases[1]["pass"] and cases[2]["pass"] and cases[3]["pass"]
	var cloud_ok: bool = cases[5]["pass"] or cases[6]["pass"]
	var report := {
		"renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"resolution": [SIZE.x, SIZE.y],
		"shadow_max_distance_m": 160.0,
		"short_range_control_m": 16.0,
		"camera": "orthographic, 65m above plane, width 90m",
		"cloud_proxy_height_m": PROXY_HEIGHT,
		"cloud_altitude_m": CLOUD_ALTITUDE,
		"cloud_period_m": PERIOD,
		"cloud_coverage": COVERAGE,
		"threshold": THRESHOLD,
		"baseline_pass": baseline_ok,
		"at_least_one_cloud_method_pass": cloud_ok,
		"diagnosis": _diagnose(cases),
		"cases": cases,
	}
	var file := FileAccess.open(output.path_join("report.json"), FileAccess.WRITE)
	if file == null:
		_fail("Cannot write report")
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("Native shadow report: ", output.path_join("report.json"))
	quit(0 if baseline_ok and cloud_ok else 1)


func _output_path() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var path := arg.trim_prefix("--output=")
			return path if path.is_absolute_path() else ""
	return ""


func _build_scene() -> void:
	root.size = SIZE
	root.disable_3d = true
	viewport = SubViewport.new()
	viewport.size = SIZE
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var display := TextureRect.new()
	display.texture = viewport.get_texture()
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	root.add_child(display)
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.1, 0.1, 0.1)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.15
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	world.environment = environment
	viewport.add_child(world)

	solid = StandardMaterial3D.new()
	solid.albedo_color = Color(0.55, 0.55, 0.55)
	solid.roughness = 1.0
	solid.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120.0, 120.0)
	ground.mesh = plane
	ground.material_override = solid
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	viewport.add_child(ground)

	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = VIEW_WIDTH
	camera.near = 0.1
	camera.far = 160.0
	viewport.add_child(camera)
	camera.position = Vector3(0.0, 65.0, 0.0)
	camera.look_at(Vector3.ZERO, Vector3.FORWARD)
	camera.current = true

	sun = DirectionalLight3D.new()
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 160.0
	sun.shadow_bias = 0.025
	sun.shadow_normal_bias = 0.05
	viewport.add_child(sun)
	sun.look_at_from_position(SUN_VECTOR.normalized() * 10.0, Vector3.ZERO)


func _run_case(name: String) -> Dictionary:
	if is_instance_valid(caster):
		caster.free()
		caster = null
	sun.directional_shadow_max_distance = 16.0 if name.ends_with("short_range") else 160.0
	if name != "no_caster":
		_make_caster(name)
	sun.shadow_enabled = false
	var off := await _capture()
	sun.shadow_enabled = true
	var on := await _capture()
	if off == null or on == null:
		return {}
	if off.save_png(output.path_join(name + "_off.png")) != OK or on.save_png(output.path_join(name + "_on.png")) != OK:
		return {}
	return _measure(name, off, on)


func _capture() -> Image:
	# Leave several render frames for shadow atlas and shader pipeline changes to settle.
	for frame in range(8):
		await process_frame
		await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	if image == null or image.is_empty() or image.get_size() != SIZE:
		return null
	image.convert(Image.FORMAT_RGBA8)
	return image


func _make_caster(name: String) -> void:
	caster = MeshInstance3D.new()
	caster.material_override = solid
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	if name.begins_with("cube"):
		var cube := BoxMesh.new()
		cube.size = Vector3(6.0, 4.0, 6.0)
		caster.mesh = cube
		caster.position.y = 12.0
		if name == "cube_visible":
			caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	else:
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * PLANE_SIZE
		caster.mesh = plane
		caster.position.y = PROXY_HEIGHT
		if name.begins_with("plane_alpha"):
			caster.material_override = _alpha_material(name == "plane_alpha_full")
		elif name == "mesh_opaque_cloud":
			caster.mesh = _opaque_mesh()
	viewport.add_child(caster)


func _alpha_material(full: bool) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform sampler2D density_field : filter_linear, repeat_enable;
uniform vec2 phase;
uniform float period;
uniform float threshold;
uniform bool full;
varying vec2 world_xz;
void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	float density = texture(density_field, world_xz / period + phase).r;
	ALPHA = full || density >= threshold ? 1.0 : 0.0;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = vec3(1.0);
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("density_field", texture)
	material.set_shader_parameter("phase", PHASE + _sun_offset(CLOUD_ALTITUDE - PROXY_HEIGHT) / PERIOD)
	material.set_shader_parameter("period", PERIOD)
	material.set_shader_parameter("threshold", THRESHOLD)
	material.set_shader_parameter("full", full)
	return material


func _sun_offset(height: float) -> Vector2:
	return Vector2(SUN_VECTOR.x, SUN_VECTOR.z) * height / SUN_VECTOR.y


func _density_at_proxy(point: Vector2) -> float:
	var uv := Field.world_uv(point + _sun_offset(CLOUD_ALTITUDE - PROXY_HEIGHT), PERIOD, PHASE)
	return Field.sample_uv(field, uv)


## Probe-only opaque cell silhouette, independent of the removed production mesh.
## Cell centres choose occupancy; conservative ROI avoids testing the coarse edge.
func _opaque_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var half := PLANE_SIZE * 0.5
	var cells := roundi(PLANE_SIZE / GRID)
	for z in range(cells):
		for x in range(cells):
			var a := Vector2(x, z) * GRID - Vector2.ONE * half
			if _density_at_proxy(a + Vector2.ONE * GRID * 0.5) < THRESHOLD:
				continue
			var b := a + Vector2(GRID, 0.0)
			var c := a + Vector2.ONE * GRID
			var d := a + Vector2(0.0, GRID)
			for p: Vector2 in [a, b, c, a, c, d]:
				vertices.append(Vector3(p.x, 0.0, p.y))
	var mesh := ArrayMesh.new()
	if vertices.is_empty():
		return mesh
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Classification in receiver world coordinates. 1 = predicted shade, 0 = lit,
## -1 = contour or visible caster pixels excluded from the measurement.
func _region(name: String, point: Vector2) -> int:
	if name == "no_caster":
		return 0
	if name.begins_with("cube"):
		var p := point + _sun_offset(12.0)
		if name == "cube_visible" and maxf(absf(point.x), absf(point.y)) < 3.5:
			return -1
		var extent := maxf(absf(p.x), absf(p.y))
		return 1 if extent < 1.6 else (0 if extent > 5.0 else -1)
	var proxy := point + _sun_offset(PROXY_HEIGHT)
	var edge := maxf(absf(proxy.x), absf(proxy.y))
	if edge > PLANE_SIZE * 0.5 + 2.0:
		return 0
	if edge > PLANE_SIZE * 0.5 - 2.0:
		return -1
	if name in ["plane_alpha_cloud", "mesh_opaque_cloud"]:
		var density := _density_at_proxy(proxy)
		if absf(density - THRESHOLD) < 0.12:
			return -1
		return int(density >= THRESHOLD)
	return 1


func _luma(color: Color) -> float:
	return color.r * 0.2126 + color.g * 0.7152 + color.b * 0.0722


func _measure(name: String, off: Image, on: Image) -> Dictionary:
	var counts := [0, 0]
	var sums := [0.0, 0.0]
	var dark := [0, 0]
	var changed := 0
	var max_delta := 0.0
	var off_luma := 0.0
	for y in range(SIZE.y):
		for x in range(SIZE.x):
			var before := _luma(off.get_pixel(x, y))
			var after := _luma(on.get_pixel(x, y))
			var delta := before - after
			off_luma += before
			max_delta = maxf(max_delta, absf(delta))
			changed += int(absf(delta) > 0.02)
			# Camera looks down with -Z up, hence screen x maps +X and screen y maps +Z.
			var point := (Vector2(x + 0.5, y + 0.5) / Vector2(SIZE) - Vector2(0.5, 0.5)) * VIEW_WIDTH
			var region := _region(name, point)
			if region >= 0:
				counts[region] += 1
				sums[region] += delta
				dark[region] += int(delta > MIN_DARKENING)
	var lit_mean: float = sums[0] / maxf(1.0, counts[0])
	var shade_mean: float = sums[1] / maxf(1.0, counts[1])
	var shade_fraction: float = dark[1] / maxf(1.0, counts[1])
	var lit_fraction: float = dark[0] / maxf(1.0, counts[0])
	var baseline_luma := off_luma / (SIZE.x * SIZE.y)
	var passed: bool = counts[1] > 100 and counts[0] > 100 and shade_mean > MIN_DARKENING and shade_fraction > 0.65 and absf(lit_mean) < 0.04 and lit_fraction < 0.10
	if name == "no_caster":
		passed = max_delta < 0.03 and baseline_luma > 0.15
	return {"case": name, "pass": passed, "shadow_roi_pixels": counts[1], "lit_roi_pixels": counts[0],
		"shadow_roi_mean_darkening": shade_mean, "lit_roi_mean_darkening": lit_mean,
		"shadow_roi_dark_fraction": shade_fraction, "lit_roi_dark_fraction": lit_fraction,
		"changed_fraction": float(changed) / (SIZE.x * SIZE.y), "max_delta": max_delta,
		"baseline_mean_luma": baseline_luma}


func _diagnose(cases: Array[Dictionary]) -> String:
	if not cases[0]["pass"] or not cases[1]["pass"]:
		return "Native baseline failed; inspect renderer, shadow atlas, receiver or light configuration before interpreting cloud tests."
	if not cases[2]["pass"]:
		return "Visible cube works, shadow-only cube fails: native shadow-only casting/culling is implicated."
	if not cases[3]["pass"]:
		return "Shadow-only cube works, solid plane fails: investigate plane winding/culling, bounds or directional shadow frustum."
	if not cases[4]["pass"]:
		return "Solid plane works, alpha-full plane fails: alpha-scissor shader shadow pipeline is implicated."
	if not cases[5]["pass"] and cases[6]["pass"]:
		return "Alpha cloud fails while opaque cloud works: investigate texture/alpha-scissor shadow sampling."
	if cases[5]["pass"] or cases[6]["pass"]:
		return "Native cloud projection works in this isolated scene. Prior scene failure is not reproduced; compare camera/cascade range, culling, light masks and receiver material."
	return "Solid native shadows work but both cloud silhouettes failed the spatial test; inspect field phase, projection, and captures."


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
