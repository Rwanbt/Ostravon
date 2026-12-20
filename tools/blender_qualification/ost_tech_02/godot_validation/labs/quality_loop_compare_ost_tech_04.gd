extends Node3D

## OST-TECH-04 Quality Loop V0.1 comparison lab.
## Left (x=-2): frozen OST-TECH-02 bridge bay (variant A).
## Right (x=+2): Quality Loop version passed with `--best=res://...glb`.
## Run without arguments for a human review (keys 1-6, Esc quits).
## Capture: `-- --capture --outdir=<abs> --best=res://... --prefix=c3`
## Perf probe: `-- --perf --best=res://...`

const SPEC_PATH := "res://assets/environment/construction/ost_tech_02/bridge_bay_spec.json"
const ORIGINAL_MODEL := "res://assets/environment/construction/ost_tech_02/variant_a/glb/ostravon-ostech02-bridge-bay-a-v1.glb"
const DEFAULT_BEST := "res://assets/environment/construction/ost_tech_04/ql_c3.glb"
const SHOWCASE_Z := 10.0
const ORIGINAL_X := -2.0
const BEST_X := 2.0
const EYE_HEIGHT := 1.65
const DECK_TOP := 1.40
const WALK_START_X := 1.22
const WALK_END_X := 2.78
const WALK_Z := 10.52
const SHOTS := [
	{"name": "overview_ab", "position": Vector3(0.0, 3.25, 4.7), "target": Vector3(0.0, 1.25, 10.0), "fov": 56.0},
	{"name": "detail_original", "position": Vector3(-0.55, 2.05, 7.55), "target": Vector3(-1.62, 1.42, 9.2), "fov": 50.0},
	{"name": "detail_best", "position": Vector3(0.55, 2.05, 7.55), "target": Vector3(1.62, 1.42, 9.2), "fov": 50.0},
	{"name": "first_person_original", "position": Vector3(-2.0, DECK_TOP + EYE_HEIGHT + 0.02, 10.78), "target": Vector3(-2.0, DECK_TOP + 1.15, 9.15), "fov": 72.0},
	{"name": "first_person_best", "position": Vector3(2.0, DECK_TOP + EYE_HEIGHT + 0.02, 10.78), "target": Vector3(2.0, DECK_TOP + 1.05, 9.15), "fov": 72.0},
]

var _best_path := DEFAULT_BEST
var _prefix := "ql"
var _capture_mode := false
var _capture_dir := ""
var _perf_mode := false
var _cameras: Array[Camera3D] = []
var _camera_index := -1
var _walk_t := 0.0
var _walk_dir := 1.0
var _walk_camera: Camera3D
var _hud: CanvasLayer
var _camera_label: Label
var _original_node: Node3D
var _best_node: Node3D
var _terrain_material: StandardMaterial3D
var _labels: Array[Label3D] = []


func _ready() -> void:
	_read_args()
	_make_materials()
	_build_environment()
	_build_terrain()
	_build_pad()
	_original_node = _spawn(ORIGINAL_MODEL, Vector3(ORIGINAL_X, 0.0, SHOWCASE_Z), "OriginalOSTTech02")
	_best_node = _spawn(_best_path, Vector3(BEST_X, 0.0, SHOWCASE_Z), "QualityLoopBest")
	_add_label("LabelOriginal", "ORIGINAL - OST-TECH-02 (A)", Vector3(ORIGINAL_X, 3.02, SHOWCASE_Z + 0.1), Color(1.0, 0.93, 0.76))
	_add_label("LabelBest", "QUALITY LOOP V0.1 - %s" % _prefix.to_upper(), Vector3(BEST_X, 3.02, SHOWCASE_Z + 0.1), Color(0.80, 0.95, 1.0))
	_build_cameras()
	_build_hud()
	_set_camera(0)
	if _capture_mode:
		_run_capture.call_deferred()
	elif _perf_mode:
		_run_perf.call_deferred()


func _read_args() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--capture":
			_capture_mode = true
		elif arg == "--perf":
			_perf_mode = true
		elif arg.begins_with("--outdir="):
			_capture_dir = arg.trim_prefix("--outdir=")
		elif arg.begins_with("--best="):
			_best_path = arg.trim_prefix("--best=")
		elif arg.begins_with("--prefix="):
			_prefix = arg.trim_prefix("--prefix=")


func _make_materials() -> void:
	_terrain_material = StandardMaterial3D.new()
	_terrain_material.albedo_color = Color(0.25, 0.29, 0.20)
	_terrain_material.roughness = 0.96


func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.32, 0.48, 0.68)
	sky_material.sky_horizon_color = Color(0.78, 0.82, 0.84)
	sky_material.ground_bottom_color = Color(0.16, 0.18, 0.15)
	sky_material.ground_horizon_color = Color(0.62, 0.65, 0.62)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.85
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.72, 0.78, 0.82)
	environment.fog_density = 0.004
	environment.fog_sky_affect = 0.25
	environment.ssao_enabled = true
	environment.ssao_radius = 1.2
	environment.ssao_intensity = 1.4
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	sun.light_energy = 1.35
	sun.light_color = Color(1.0, 0.93, 0.84)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25.0, 145.0, 0.0)
	fill.light_energy = 0.38
	fill.light_color = Color(0.76, 0.86, 1.0)
	add_child(fill)


func _ground_height(x: float, z: float) -> float:
	return -0.15 * x + 0.05 * z + 0.06 * sin(0.8 * x + 0.3) + 0.035 * cos(1.1 * z)


func _build_terrain() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(0)
	var columns := 48
	var rows := 24
	for row in rows:
		var z0 := lerpf(-6.2, 3.8, float(row) / float(rows))
		var z1 := lerpf(-6.2, 3.8, float(row + 1) / float(rows))
		for column in columns:
			var x0 := lerpf(-11.0, 11.0, float(column) / float(columns))
			var x1 := lerpf(-11.0, 11.0, float(column + 1) / float(columns))
			var v00 := Vector3(x0, _ground_height(x0, z0), z0)
			var v01 := Vector3(x0, _ground_height(x0, z1), z1)
			var v10 := Vector3(x1, _ground_height(x1, z0), z0)
			var v11 := Vector3(x1, _ground_height(x1, z1), z1)
			for vertex: Vector3 in [v00, v01, v10, v10, v01, v11]:
				surface.set_uv(Vector2(vertex.x * 0.5, vertex.z * 0.5))
				surface.add_vertex(vertex)
	surface.generate_normals()
	var terrain_mesh := surface.commit()
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = terrain_mesh
	mesh_instance.material_override = _terrain_material
	add_child(mesh_instance)


func _build_pad() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(20.0, 0.25, 11.0)
	var pad := MeshInstance3D.new()
	pad.name = "ShowcasePad"
	pad.mesh = box
	pad.position = Vector3(0.0, -0.125, 9.5)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.34, 0.35, 0.31)
	material.roughness = 0.92
	pad.material_override = material
	add_child(pad)


func _spawn(path: String, world_position: Vector3, node_name: String) -> Node3D:
	if not ResourceLoader.exists(path):
		push_error("Missing scene: %s" % path)
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("Cannot load scene: %s" % path)
		return null
	var instance := packed.instantiate() as Node3D
	instance.name = node_name
	instance.position = world_position
	add_child(instance)
	return instance


func _add_label(node_name: String, text: String, world_position: Vector3, color: Color) -> void:
	var label := Label3D.new()
	label.name = node_name
	label.text = text
	label.position = world_position
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 26
	label.pixel_size = 0.0058
	label.modulate = color
	label.outline_modulate = Color(0.04, 0.04, 0.04, 0.92)
	label.outline_size = 8
	add_child(label)
	_labels.append(label)


func _build_cameras() -> void:
	for shot: Dictionary in SHOTS:
		var camera := Camera3D.new()
		camera.name = "Camera_%s" % str(shot["name"])
		camera.fov = float(shot["fov"])
		camera.near = 0.05
		camera.far = 200.0
		add_child(camera)
		camera.look_at_from_position(shot["position"] as Vector3, shot["target"] as Vector3, Vector3.UP)
		_cameras.append(camera)
	_walk_camera = Camera3D.new()
	_walk_camera.name = "Camera_walk_best"
	_walk_camera.fov = 70.0
	_walk_camera.near = 0.05
	_walk_camera.far = 200.0
	add_child(_walk_camera)
	_place_walk_camera(0.0)


func _place_walk_camera(u: float) -> void:
	var x := lerpf(WALK_START_X, WALK_END_X, u)
	var eye := Vector3(x, DECK_TOP + EYE_HEIGHT + 0.02, WALK_Z)
	var target := Vector3(BEST_X, DECK_TOP + 0.95, SHOWCASE_Z - 0.72)
	_walk_camera.look_at_from_position(eye, target, Vector3.UP)


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 10
	add_child(_hud)
	var title := Label.new()
	title.text = "OST-TECH-04 Quality Loop V0.1 - Original (gauche) vs %s (droite)" % _prefix
	title.position = Vector2(24.0, 18.0)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(1.0, 0.94, 0.82))
	title.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.02, 0.95))
	title.add_theme_constant_override("outline_size", 8)
	_hud.add_child(title)
	var hint := Label.new()
	hint.text = "1-6 : cameras (1 vue generale, 2 detail original, 3 detail Quality Loop, 4 hauteur joueur original, 5 hauteur joueur QL, 6 traversee QL)   Echap : quitter"
	hint.position = Vector2(24.0, 52.0)
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color(0.88, 0.93, 0.98))
	hint.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.02, 0.95))
	hint.add_theme_constant_override("outline_size", 8)
	_hud.add_child(hint)
	_camera_label = Label.new()
	_camera_label.position = Vector2(24.0, 664.0)
	_camera_label.add_theme_font_size_override("font_size", 17)
	_camera_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86))
	_camera_label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.02, 0.95))
	_camera_label.add_theme_constant_override("outline_size", 8)
	_hud.add_child(_camera_label)


func _set_camera(index: int) -> void:
	_camera_index = clampi(index, 0, _cameras.size())
	for label: Label3D in _labels:
		label.visible = _camera_index < 3
	if _camera_index == _cameras.size():
		_walk_camera.make_current()
		_camera_label.text = "Camera 6/6 - traversee a hauteur de joueur - Quality Loop %s" % _prefix
		return
	_cameras[_camera_index].make_current()
	var names := ["vue generale original vs Quality Loop", "detail original", "detail Quality Loop",
		"hauteur de joueur original", "hauteur de joueur Quality Loop"]
	_camera_label.text = "Camera %d/6 - %s" % [_camera_index + 1, names[_camera_index]]


func _process(delta: float) -> void:
	if _camera_index == _cameras.size():
		_walk_t += delta * 0.18 * _walk_dir
		if _walk_t > 1.0:
			_walk_t = 1.0
			_walk_dir = -1.0
		elif _walk_t < 0.0:
			_walk_t = 0.0
			_walk_dir = 1.0
		_place_walk_camera(_walk_t)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode >= KEY_1 and key_event.keycode <= KEY_6:
		_set_camera(int(key_event.keycode - KEY_1))
	elif key_event.keycode == KEY_ESCAPE:
		get_tree().quit()


func _save_view(path: String) -> void:
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png(path)
	if error != OK:
		push_error("OST-TECH-04 capture failed: %s (%d)" % [path, error])


func _wait_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw


func _run_capture() -> void:
	_hud.visible = false
	if _capture_dir.is_empty():
		_capture_dir = ProjectSettings.globalize_path("user://ost_tech_04_captures")
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	for index in _cameras.size():
		_set_camera(index)
		await _wait_frames(12)
		var file_name := "%s_%s.png" % [_prefix, str(SHOTS[index]["name"])]
		_save_view(_capture_dir.path_join(file_name))
		print("OST_TECH_04_CAPTURE %s" % _capture_dir.path_join(file_name))
	for sample: float in [0.12, 0.5, 0.88]:
		_set_camera(_cameras.size())
		_place_walk_camera(sample)
		await _wait_frames(12)
		var file_name := "%s_walk_%02d.png" % [_prefix, int(round(sample * 100.0))]
		_save_view(_capture_dir.path_join(file_name))
		print("OST_TECH_04_CAPTURE %s" % _capture_dir.path_join(file_name))
	get_tree().quit(0)


func _measure_ms() -> float:
	var start := Time.get_ticks_usec()
	for i in 90:
		await get_tree().process_frame
	return float(Time.get_ticks_usec() - start) / 90000.0


func _run_perf() -> void:
	_hud.visible = false
	_set_camera(0)
	await _wait_frames(20)
	_best_node.visible = false
	await _measure_ms()
	var original_ms: float = await _measure_ms()
	_best_node.visible = true
	_original_node.visible = false
	await _measure_ms()
	var best_ms: float = await _measure_ms()
	print("OST_TECH_04_PERF prefix=%s original_ms=%.3f best_ms=%.3f" % [_prefix, original_ms, best_ms])
	get_tree().quit(0)
