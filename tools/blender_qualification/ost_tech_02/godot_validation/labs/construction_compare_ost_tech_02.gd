extends Node3D

## OST-TECH-02 comparison lab: variant A (Blender Python) vs variant B
## (MCP + Skills), plus a three-bay slope composition that alternates A/B/A
## and docks B.2 landing floors on the 2.00 m axis grid.
## Launch normally for human review, or add `-- --capture --outdir=<abs>`
## for non-headless PNG captures that quit automatically.

const SPEC_PATH := "res://assets/environment/construction/ost_tech_02/bridge_bay_spec.json"
const MODEL_A := "res://assets/environment/construction/ost_tech_02/variant_a/glb/ostravon-ostech02-bridge-bay-a-v1.glb"
const MODEL_B := "res://assets/environment/construction/ost_tech_02/variant_b/glb/ostravon-ostech02-bridge-bay-b-v1.glb"
const B2_FLOOR := "res://assets/environment/construction/b2/glb/ostravon-b2-pine-floor-a-v1.glb"
const SHOWCASE_Z := 10.0
const SHOWCASE_POSITIONS: Dictionary = {"a": -2.0, "b": 2.0}
const SLOPE_BASE_Y := 1.25
const SLOPE_CENTERS_X: Array[float] = [-2.0, 0.0, 2.0]
const SLOPE_VARIANTS: Array[String] = ["a", "b", "a"]
const DECK_TOP_LOCAL := 1.40
const EYE_HEIGHT := 1.65
const FOOT_OFFSETS: Array[Vector2] = [
	Vector2(-0.89, -0.89), Vector2(0.89, -0.89), Vector2(-0.89, 0.89), Vector2(0.89, 0.89),
]
const TERRAIN_X_MIN := -11.0
const TERRAIN_X_MAX := 11.0
const TERRAIN_Z_MIN := -6.2
const TERRAIN_Z_MAX := 3.8
const PAD_Z_MIN := 4.0
const PAD_Z_MAX := 15.0
const CAMERA_SHOTS: Array[Dictionary] = [
	{"name": "overview_ab", "title": "Vue générale — B (gauche) vs A (droite)", "position": Vector3(0.0, 3.25, 4.7), "target": Vector3(0.0, 1.25, 10.0), "fov": 56.0, "file": "01_overview_ab.png"},
	{"name": "detail_a", "title": "Détail A — assemblages, platelage, quincaillerie", "position": Vector3(-0.55, 2.05, 7.55), "target": Vector3(-1.62, 1.42, 9.2), "fov": 50.0, "file": "02_detail_a.png"},
	{"name": "detail_b", "title": "Détail B — assemblages, platelage, quincaillerie", "position": Vector3(0.55, 2.05, 7.55), "target": Vector3(1.62, 1.42, 9.2), "fov": 50.0, "file": "03_detail_b.png"},
	{"name": "slope_three_quarter", "title": "Passerelle en pente — 3 travées A/B/A + paliers B.2", "position": Vector3(-4.7, 4.45, 5.3), "target": Vector3(0.0, 2.15, 0.0), "fov": 55.0, "file": "04_slope_three_quarter.png"},
	{"name": "slope_first_person", "title": "Passerelle en pente — vue première personne", "position": Vector3(-1.35, SLOPE_BASE_Y + DECK_TOP_LOCAL + EYE_HEIGHT, 0.18), "target": Vector3(2.4, SLOPE_BASE_Y + DECK_TOP_LOCAL + 1.25, 0.0), "fov": 72.0, "file": "05_slope_first_person.png"},
	{"name": "slope_top_down", "title": "Passerelle en pente — trame et alignement (dessus)", "position": Vector3(0.0, 8.3, 0.02), "target": Vector3(0.0, 1.25, 0.0), "fov": 50.0, "file": "06_slope_top_down.png", "up": Vector3(0.0, 0.0, -1.0)},
]

var _spec: Dictionary = {}
var _cameras: Array[Camera3D] = []
var _module_nodes: Dictionary = {}
var _camera_index: int = -1
var _hud: CanvasLayer
var _camera_label: Label
var _capture_mode: bool = false
var _capture_dir: String = ""
var _stone_material: StandardMaterial3D
var _terrain_material: StandardMaterial3D
var _footing_counter: int = 0


func _ready() -> void:
	_read_capture_args()
	_spec = _load_spec()
	_make_materials()
	_build_environment()
	_build_terrain()
	_build_showcase_pad()
	_build_showcase()
	_build_slope_composition()
	_build_cameras()
	_build_hud()
	_set_camera(0)
	if _capture_mode:
		_run_capture.call_deferred()


func _read_capture_args() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--capture":
			_capture_mode = true
		elif arg.begins_with("--outdir="):
			_capture_dir = arg.trim_prefix("--outdir=")


func _load_spec() -> Dictionary:
	if not FileAccess.file_exists(SPEC_PATH):
		push_error("Missing OST-TECH-02 spec: %s" % SPEC_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SPEC_PATH))
	if parsed is Dictionary:
		return parsed as Dictionary
	push_error("Invalid OST-TECH-02 spec JSON")
	return {}


func _make_materials() -> void:
	_terrain_material = StandardMaterial3D.new()
	_terrain_material.resource_name = "OstTech02Terrain"
	_terrain_material.albedo_color = Color(0.25, 0.29, 0.20)
	_terrain_material.roughness = 0.96
	_stone_material = StandardMaterial3D.new()
	_stone_material.resource_name = "OstTech02Stone"
	_stone_material.albedo_color = Color(0.40, 0.40, 0.37)
	_stone_material.roughness = 0.92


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
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	sun.light_energy = 1.35
	sun.light_color = Color(1.0, 0.93, 0.84)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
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
		var z0 := lerpf(TERRAIN_Z_MIN, TERRAIN_Z_MAX, float(row) / float(rows))
		var z1 := lerpf(TERRAIN_Z_MIN, TERRAIN_Z_MAX, float(row + 1) / float(rows))
		for column in columns:
			var x0 := lerpf(TERRAIN_X_MIN, TERRAIN_X_MAX, float(column) / float(columns))
			var x1 := lerpf(TERRAIN_X_MIN, TERRAIN_X_MAX, float(column + 1) / float(columns))
			var v00 := Vector3(x0, _ground_height(x0, z0), z0)
			var v01 := Vector3(x0, _ground_height(x0, z1), z1)
			var v10 := Vector3(x1, _ground_height(x1, z0), z0)
			var v11 := Vector3(x1, _ground_height(x1, z1), z1)
			for vertex: Vector3 in [v00, v01, v10, v10, v01, v11]:
				surface.set_uv(Vector2(vertex.x * 0.5, vertex.z * 0.5))
				surface.add_vertex(vertex)
	surface.generate_normals()
	var terrain_mesh := surface.commit()
	var body := StaticBody3D.new()
	body.name = "SlopeTerrain"
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "TerrainMesh"
	mesh_instance.mesh = terrain_mesh
	mesh_instance.material_override = _terrain_material
	body.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	collision.shape = terrain_mesh.create_trimesh_shape()
	body.add_child(collision)
	add_child(body)


func _build_showcase_pad() -> void:
	var center_z := (PAD_Z_MIN + PAD_Z_MAX) * 0.5
	var depth := PAD_Z_MAX - PAD_Z_MIN
	var pad := _add_stone_box("ShowcasePad", Vector3(0.0, -0.125, center_z),
		Vector3(20.0, 0.25, depth), Color(0.34, 0.35, 0.31))
	if pad != null:
		pad.name = "ShowcasePad"
	var body := StaticBody3D.new()
	body.name = "ShowcasePadCollision"
	body.position = Vector3(0.0, -0.125, center_z)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, 0.25, depth)
	shape.shape = box
	body.add_child(shape)
	add_child(body)


func _build_showcase() -> void:
	for variant: String in ["a", "b"]:
		var x := float(SHOWCASE_POSITIONS[variant])
		var node_name := "Showcase%s" % variant.to_upper()
		_spawn_module(variant, Vector3(x, 0.0, SHOWCASE_Z), node_name)
		var label_text := "A — Blender Python (headless)" if variant == "a" else "B — Blender MCP + Skills"
		_add_label("ShowcaseLabel%s" % variant.to_upper(), label_text, Vector3(x, 3.05, SHOWCASE_Z + 0.2), Color(1.0, 0.93, 0.76))


func _build_slope_composition() -> void:
	var foot_groups: Array[Dictionary] = []
	for index in SLOPE_CENTERS_X.size():
		var center_x := SLOPE_CENTERS_X[index]
		var variant := SLOPE_VARIANTS[index]
		var node_name := "SlopeBay%d%s" % [index, variant.to_upper()]
		_spawn_module(variant, Vector3(center_x, SLOPE_BASE_Y, 0.0), node_name)
		for offset: Vector2 in FOOT_OFFSETS:
			_merge_footing(foot_groups, center_x + offset.x, offset.y)
		var descriptor := "A — Python" if variant == "a" else "B — MCP + Skills"
		_add_label("SlopeBayLabel%d" % index, "Travée %d · %s" % [index + 1, descriptor],
			Vector3(center_x, SLOPE_BASE_Y - 0.12, 2.25), Color(1.0, 0.92, 0.72), 22, 0.0048)
	for group: Dictionary in foot_groups:
		_add_footing(group)
	var floor_origin_y := SLOPE_BASE_Y + DECK_TOP_LOCAL - 0.14
	for side_sign: float in [-1.0, 1.0]:
		var landing_x := side_sign * 4.0
		var floor_node := _instantiate_scene(B2_FLOOR, "LandingB2Floor_%s" % ("W" if side_sign < 0.0 else "E"))
		if floor_node != null:
			floor_node.position = Vector3(landing_x, floor_origin_y, 0.0)
			add_child(floor_node)
		var ground_y := _ground_height(landing_x, 0.0)
		var abutment_height := maxf(0.4, floor_origin_y - ground_y + 0.25)
		_add_stone_box("LandingAbutment_%s" % ("W" if side_sign < 0.0 else "E"),
			Vector3(landing_x, floor_origin_y - abutment_height * 0.5, 0.0),
			Vector3(1.90, abutment_height, 1.90), Color(0.40, 0.40, 0.37))
		_add_landing_collision(landing_x, floor_origin_y)
		_add_label("LandingLabel_%s" % ("W" if side_sign < 0.0 else "E"),
			"Palier B.2\nraccord 2,00 m", Vector3(landing_x, floor_origin_y + 1.35, 2.0), Color(0.82, 0.92, 1.0), 20, 0.0042)
	_add_label("SlopeSummaryLabel", "Terrain en pente · 3 travées A/B/A · paliers B.2 à fleur",
		Vector3(0.0, 5.30, -1.7), Color(0.88, 0.94, 0.95), 22, 0.0048)


func _spawn_module(variant: String, world_position: Vector3, node_name: String) -> Node3D:
	var path := MODEL_A if variant == "a" else MODEL_B
	var instance := _instantiate_scene(path, node_name)
	if instance == null:
		return null
	instance.position = world_position
	add_child(instance)
	_add_module_collision(instance)
	_module_nodes[node_name] = instance
	return instance


func _instantiate_scene(path: String, node_name: String) -> Node3D:
	if not ResourceLoader.exists(path):
		push_error("Missing scene: %s" % path)
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("Cannot load scene: %s" % path)
		return null
	var instance := packed.instantiate() as Node3D
	if instance == null:
		push_error("Scene root is not Node3D: %s" % path)
		return null
	instance.name = node_name
	return instance


func _module_collision_boxes() -> Array:
	return _spec.get("collision_boxes_godot", []) as Array


func _add_module_collision(module: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "ModuleCollision"
	body.collision_layer = 16
	body.collision_mask = 0
	for raw_box: Variant in _module_collision_boxes():
		if not raw_box is Dictionary:
			continue
		var box_data := raw_box as Dictionary
		var center: Array = box_data.get("center", [0.0, 0.0, 0.0]) as Array
		var size: Array = box_data.get("size", [0.1, 0.1, 0.1]) as Array
		var shape_node := CollisionShape3D.new()
		shape_node.name = "Box_%s" % str(box_data.get("id", "part"))
		var shape := BoxShape3D.new()
		shape.size = Vector3(float(size[0]), float(size[1]), float(size[2]))
		shape_node.shape = shape
		shape_node.position = Vector3(float(center[0]), float(center[1]), float(center[2]))
		body.add_child(shape_node)
	var bay_root := module.find_child("BridgeBay", true, false) as Node3D
	if bay_root != null:
		bay_root.add_child(body)
	else:
		module.add_child(body)


func _add_landing_collision(landing_x: float, floor_origin_y: float) -> void:
	var body := StaticBody3D.new()
	body.name = "LandingCollision_%s" % ("W" if landing_x < 0.0 else "E")
	body.position = Vector3(landing_x, floor_origin_y + 0.07, 0.0)
	body.collision_layer = 16
	body.collision_mask = 0
	var shape_node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 0.14, 2.0)
	shape_node.shape = shape
	body.add_child(shape_node)
	add_child(body)


func _merge_footing(groups: Array[Dictionary], x: float, z: float) -> void:
	for group: Dictionary in groups:
		if absf(float(group["x"]) - x) < 0.30 and absf(float(group["z"]) - z) < 0.30:
			group["min_x"] = minf(float(group["min_x"]), x)
			group["max_x"] = maxf(float(group["max_x"]), x)
			group["x"] = (float(group["min_x"]) + float(group["max_x"])) * 0.5
			group["count"] = int(group["count"]) + 1
			return
	groups.append({"x": x, "z": z, "min_x": x, "max_x": x, "count": 1})


func _add_footing(group: Dictionary) -> void:
	var x := float(group["x"])
	var z := float(group["z"])
	var width_x := float(group["max_x"]) - float(group["min_x"]) + 0.55
	var ground_y := _ground_height(x, z)
	var top_y := SLOPE_BASE_Y
	var height := maxf(0.30, top_y - (ground_y - 0.20))
	_footing_counter += 1
	var node := _add_stone_box("Footing_%02d" % _footing_counter,
		Vector3(x, top_y - height * 0.5, z), Vector3(width_x, height, 0.55), Color(0.40, 0.40, 0.37))
	if node != null:
		node.set_meta("paired_posts", int(group["count"]))


func _add_stone_box(node_name: String, center: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh_instance.mesh = box_mesh
	mesh_instance.position = center
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	mesh_instance.material_override = material
	add_child(mesh_instance)
	return mesh_instance


func _add_label(node_name: String, text: String, world_position: Vector3, color: Color,
		font_size: int = 26, pixel_size: float = 0.0058) -> Label3D:
	var label := Label3D.new()
	label.name = node_name
	label.text = text
	label.position = world_position
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = font_size
	label.pixel_size = pixel_size
	label.modulate = color
	label.outline_modulate = Color(0.04, 0.04, 0.04, 0.92)
	label.outline_size = 8
	add_child(label)
	return label


func _build_cameras() -> void:
	for shot: Dictionary in CAMERA_SHOTS:
		var camera := Camera3D.new()
		camera.name = "Camera_%s" % str(shot["name"])
		camera.fov = float(shot["fov"])
		camera.near = 0.05
		camera.far = 200.0
		add_child(camera)
		var up := Vector3.UP
		if shot.has("up"):
			up = shot["up"] as Vector3
		camera.look_at_from_position(shot["position"] as Vector3, shot["target"] as Vector3, up)
		camera.current = false
		_cameras.append(camera)


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "Hud"
	_hud.layer = 10
	add_child(_hud)
	var title := _make_hud_label("TitleLabel", "OST-TECH-02 · Passerelle forestière modulaire — pilote non adopté", 22, Vector2(24.0, 18.0), Color(1.0, 0.94, 0.82))
	title.size = Vector2(1180.0, 34.0)
	_hud.add_child(title)
	var hint := _make_hud_label("HintLabel", "1–6 ou ←/→ : caméras   ·   C : capture PNG   ·   Échap : quitter   ·   A = Python headless, B = MCP + Skills", 15, Vector2(24.0, 52.0), Color(0.88, 0.93, 0.98))
	hint.size = Vector2(1180.0, 26.0)
	_hud.add_child(hint)
	_camera_label = _make_hud_label("CameraLabel", "", 17, Vector2(24.0, 664.0), Color(1.0, 0.96, 0.86))
	_camera_label.size = Vector2(1180.0, 30.0)
	_hud.add_child(_camera_label)


func _make_hud_label(node_name: String, text: String, font_size: int, position: Vector2, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.position = position
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.02, 0.95))
	label.add_theme_constant_override("outline_size", 8)
	return label


func _set_camera(index: int) -> void:
	if _cameras.is_empty():
		return
	var wrapped := clampi(index, 0, _cameras.size() - 1)
	if wrapped == _camera_index:
		_cameras[wrapped].make_current()
		return
	_camera_index = wrapped
	_cameras[_camera_index].make_current()
	var shot: Dictionary = CAMERA_SHOTS[_camera_index]
	_camera_label.text = "Caméra %d/%d — %s" % [_camera_index + 1, _cameras.size(), str(shot["title"])]


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode >= KEY_1 and key_event.keycode <= KEY_6:
		_set_camera(int(key_event.keycode - KEY_1))
	elif key_event.keycode == KEY_RIGHT:
		_set_camera((_camera_index + 1) % _cameras.size())
	elif key_event.keycode == KEY_LEFT:
		_set_camera((_camera_index - 1 + _cameras.size()) % _cameras.size())
	elif key_event.keycode == KEY_C and _camera_index >= 0:
		_save_capture(_camera_index, ProjectSettings.globalize_path("user://ost_tech_02_manual"))
	elif key_event.keycode == KEY_ESCAPE:
		get_tree().quit()


func _save_capture(index: int, directory: String) -> String:
	DirAccess.make_dir_recursive_absolute(directory)
	var path := directory.path_join(str(CAMERA_SHOTS[index]["file"]))
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png(path)
	if error != OK:
		push_error("OST-TECH-02 capture failed: %s (%d)" % [path, error])
	return path


func _run_capture() -> void:
	_hud.visible = false
	if _capture_dir.is_empty():
		_capture_dir = ProjectSettings.globalize_path("user://ost_tech_02_captures")
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	for index in _cameras.size():
		_set_camera(index)
		for frame in 12:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := _save_capture(index, _capture_dir)
		print("OST_TECH_02_CAPTURE %s" % path)
	get_tree().quit(0)
