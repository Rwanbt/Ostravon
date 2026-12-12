extends SceneTree

# Offline builder for the World Lab V0.1. It writes the reproducible placement
# manifest, the terrain resources and an editable scene. Nothing here runs at
# game time: the runtime only reads the manifest.

const Layout = preload("res://labs/world_lab/world_lab_layout.gd")
const Terrain = preload("res://labs/world_lab/world_lab_terrain.gd")
const WorldLabScript = preload("res://labs/world_lab/world_lab.gd")
const LocalInputScript = preload("res://player/local_fps_input.gd")

const OUT_DIR := "res://labs/world_lab"
const SCENE_PATH := OUT_DIR + "/world_lab.tscn"
const MANIFEST_PATH := OUT_DIR + "/placement_manifest.json"
const MESH_PATH := OUT_DIR + "/world_lab_terrain.res"
const COLLISION_PATH := OUT_DIR + "/world_lab_terrain_collision.res"
const GROUND_MAT_PATH := OUT_DIR + "/world_lab_ground.tres"
const WOOD_MAT_PATH := OUT_DIR + "/world_lab_wood.tres"
const ROOF_MAT_PATH := OUT_DIR + "/world_lab_roof.tres"

var _terrain := Terrain.new()
var _rng := RandomNumberGenerator.new()
var _placements: Array[Dictionary] = []
var _occupied: Array[Dictionary] = []


func _initialize() -> void:
	_rng.seed = Layout.SEED
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_scatter_pines()
	_scatter_clearing_stones()
	_scatter_rocky_stones()
	_scatter_rocky_resources()
	_scatter_iron()
	if not _counts_are_complete():
		push_error("World Lab generation stopped: placement counts incomplete.")
		quit(1)
		return
	var mesh := _terrain.build_mesh()
	var collision := _terrain.build_collision(mesh)
	var ground := _terrain.ground_material()
	var wood := _material(Color(0.62, 0.46, 0.31), 0.92)
	var roof := _material(Color(0.34, 0.35, 0.36), 0.98)
	if ResourceSaver.save(ground, GROUND_MAT_PATH) != OK \
			or ResourceSaver.save(wood, WOOD_MAT_PATH) != OK \
			or ResourceSaver.save(roof, ROOF_MAT_PATH) != OK \
			or ResourceSaver.save(mesh, MESH_PATH) != OK \
			or ResourceSaver.save(collision, COLLISION_PATH) != OK:
		push_error("World Lab generation stopped: resource save failed.")
		quit(1)
		return
	# Pack the saved resources by path so the scene stores ext_resource links
	# instead of duplicating the multi-megabyte terrain inside the .tscn.
	var scene_mesh := load(MESH_PATH) as ArrayMesh
	var scene_collision := load(COLLISION_PATH) as ConcavePolygonShape3D
	var scene_wood := load(WOOD_MAT_PATH) as StandardMaterial3D
	var scene_roof := load(ROOF_MAT_PATH) as StandardMaterial3D
	if scene_mesh == null or scene_collision == null or scene_wood == null \
			or scene_roof == null:
		push_error("World Lab generation stopped: saved resources cannot be reloaded.")
		quit(1)
		return
	var root := _build_scene(scene_mesh, scene_collision, scene_wood, scene_roof)
	if not _save_packed_scene(root):
		quit(1)
		return
	root.free()
	if not _save_manifest():
		quit(1)
		return
	print("WORLD_LAB_OK scene=", SCENE_PATH, " manifest=", MANIFEST_PATH)
	print("WORLD_LAB_COUNTS pines=", _kind_count("pine"), " stones=",
		_kind_count("stone"), " iron=", _kind_count("iron"), " harvestable=",
		_harvestable_count())
	quit(0)


func _scatter_pines() -> void:
	var rules := {
		"center": Layout.FOREST,
		"radius": 62.0,
		"count": Layout.TREE_COUNT,
		"spacing": 4.0,
		"slope": 0.50,
		"path_margin": Layout.PATH_MARGIN["pine"],
		"clearing_min": 23.0,
		"refuge_min": 10.0,
		"spawn_min": 12.0,
		"rocky_min": 24.0,
	}
	_place_kind("pine", rules, false, "", "", 0, 0)


func _scatter_clearing_stones() -> void:
	var rules := {
		"center": Layout.CLEARING,
		"radius": 27.0,
		"count": Layout.CLEARING_STONE_COUNT,
		"spacing": 3.5,
		"slope": 0.45,
		"path_margin": Layout.PATH_MARGIN["stone"],
		"clearing_min": 13.0,
		"refuge_min": 7.0,
		"spawn_min": 9.0,
		"rocky_min": 0.0,
	}
	_place_kind("stone", rules, false, "", "", 0, 0)


func _scatter_rocky_stones() -> void:
	var rules := {
		"center": Layout.ROCKY,
		"radius": 29.0,
		"count": Layout.STONE_COUNT - Layout.CLEARING_STONE_COUNT \
			- Layout.HARVESTABLE_STONE_COUNT,
		"spacing": 4.0,
		"slope": 0.62,
		"path_margin": Layout.PATH_MARGIN["stone"],
		"clearing_min": 6.0,
		"refuge_min": 7.0,
		"spawn_min": 9.0,
		"rocky_min": 0.0,
	}
	_place_kind("stone", rules, false, "", "", 0, 0)


func _scatter_rocky_resources() -> void:
	var rules := {
		"center": Layout.ROCKY,
		"radius": 27.0,
		"count": Layout.HARVESTABLE_STONE_COUNT,
		"spacing": 5.5,
		"slope": 0.55,
		"path_margin": Layout.PATH_MARGIN["stone_resource"],
		"clearing_min": 6.0,
		"refuge_min": 8.0,
		"spawn_min": 10.0,
		"rocky_min": 0.0,
	}
	_place_kind("stone", rules, true, "lab_stone", Layout.STONE_RESOURCE_ASSET, 24, 1)


func _scatter_iron() -> void:
	var rules := {
		"center": Layout.IRON,
		"radius": 17.0,
		"count": Layout.IRON_COUNT,
		"spacing": 5.0,
		"slope": 0.52,
		"path_margin": Layout.PATH_MARGIN["iron"],
		"clearing_min": 6.0,
		"refuge_min": 8.0,
		"spawn_min": 10.0,
		"rocky_min": 0.0,
	}
	_place_kind("iron", rules, true, "lab_iron_ore", Layout.IRON_RESOURCE_ASSET, 23, 3)


# A kind is either decorative scenery or a genuine deposit. Both live in the
# same manifest so exclusions and spacing are resolved once; only the
# `harvestable` flag and resource fields separate a real resource from scenery.
func _place_kind(kind: String, rules: Dictionary, harvestable: bool, resource: String,
		asset: String, capacity: int, strikes: int) -> void:
	var placed := 0
	var attempts := 0
	while placed < int(rules["count"]) and attempts < 8000:
		attempts += 1
		var point := _candidate(rules["center"], float(rules["radius"]))
		if not _is_valid(point, rules):
			continue
		var rotation := _rng.randf_range(0.0, 360.0)
		var scale := _scale_for(kind)
		var y := _terrain.height_at(point.x, point.y)
		var placement := {
			"id": "%s_%03d" % [kind, _kind_count(kind) + 1],
			"kind": kind,
			"harvestable": harvestable,
			"resource": resource,
			"asset": asset,
			"capacity": capacity,
			"strikes": strikes,
			"position": [point.x, y, point.y],
			"rotation_y_deg": rotation,
			"scale": scale,
		}
		_placements.append(placement)
		_occupied.append({"position": point, "radius": float(rules["spacing"]) * 0.5})
		placed += 1


func _candidate(center: Vector2, radius: float) -> Vector2:
	var angle := _rng.randf() * TAU
	var distance := sqrt(_rng.randf()) * radius
	return center + Vector2(cos(angle), sin(angle)) * distance


func _is_valid(point: Vector2, rules: Dictionary) -> bool:
	var half := Layout.MAP_SIZE * 0.5 - 12.0
	if absf(point.x) > half or absf(point.y) > half:
		return false
	if _terrain.slope_at(point.x, point.y) > float(rules["slope"]):
		return false
	if float(_terrain.nearest_path(point.x, point.y)["distance"]) \
			< Layout.PATH_HALF_WIDTH + float(rules["path_margin"]):
		return false
	if point.distance_to(Layout.SPAWN) < float(rules["spawn_min"]):
		return false
	if point.distance_to(Layout.CLEARING) < float(rules["clearing_min"]):
		return false
	if point.distance_to(Layout.REFUGE) < float(rules["refuge_min"]):
		return false
	if float(rules["rocky_min"]) > 0.0 \
			and point.distance_to(Layout.ROCKY) < float(rules["rocky_min"]):
		return false
	for other: Dictionary in _occupied:
		if point.distance_to(other["position"]) < float(other["radius"]) \
				+ float(rules["spacing"]) * 0.5:
			return false
	return true


func _scale_for(kind: String) -> float:
	if kind == "pine":
		return _rng.randf_range(0.82, 1.20)
	if kind == "iron":
		return _rng.randf_range(0.95, 1.18)
	return _rng.randf_range(0.95, 1.45)


func _kind_count(kind: String) -> int:
	var count := 0
	for placement: Dictionary in _placements:
		if str(placement["kind"]) == kind:
			count += 1
	return count


func _harvestable_count() -> int:
	var count := 0
	for placement: Dictionary in _placements:
		if bool(placement["harvestable"]):
			count += 1
	return count


func _counts_are_complete() -> bool:
	return _kind_count("pine") == Layout.TREE_COUNT \
		and _kind_count("stone") == Layout.STONE_COUNT \
		and _kind_count("iron") == Layout.IRON_COUNT \
		and _harvestable_count() == Layout.HARVESTABLE_STONE_COUNT + Layout.IRON_COUNT


func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	# Albedo is consumed in linear space; authored values are sRGB.
	material.albedo_color = color.srgb_to_linear()
	material.roughness = roughness
	material.metallic = 0.0
	return material


func _build_scene(mesh: ArrayMesh, collision: ConcavePolygonShape3D,
		wood: StandardMaterial3D, roof: StandardMaterial3D) -> Node3D:
	var root := Node3D.new()
	root.name = "WorldLab"
	root.set_script(WorldLabScript)
	_add_environment(root)
	_add_terrain(root, mesh, collision)
	_add_refuge(root, wood, roof)
	_add_pines(root)
	_add_decorative_stones(root)
	_add_stump(root)
	_add_player(root)
	_add_spawn_sign(root)
	_add_hud(root)
	return root


# `owner` is assigned only once the child is inside the tree: pack() ignores
# a node whose owner relation was never established.
func _adopt(parent: Node, child: Node, root: Node) -> void:
	parent.add_child(child)
	child.owner = root


func _add_environment(root: Node3D) -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.10, 0.24, 0.52)
	sky_material.sky_horizon_color = Color(0.62, 0.72, 0.82)
	sky_material.ground_bottom_color = Color(0.42, 0.46, 0.40)
	sky_material.ground_horizon_color = Color(0.68, 0.73, 0.72)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.80
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.66, 0.73, 0.79)
	environment.fog_density = 0.0032
	environment.fog_sky_affect = 0.25
	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	_adopt(root, world_environment, root)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-60.0, 170.0, 0.0)
	sun.light_energy = 1.40
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 320.0
	_adopt(root, sun, root)
	# The world lab is meant to be inspected, not to be a lighting study: a
	# shadowless fill keeps shaded faces readable instead of pure black.
	var fill := DirectionalLight3D.new()
	fill.name = "Fill"
	fill.rotation_degrees = Vector3(-28.0, -20.0, 0.0)
	fill.light_energy = 0.32
	fill.light_color = Color(0.72, 0.80, 0.95)
	fill.shadow_enabled = false
	_adopt(root, fill, root)


func _add_terrain(root: Node3D, mesh: ArrayMesh, collision: ConcavePolygonShape3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Terrain"
	_adopt(root, body, root)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	mesh_instance.mesh = mesh
	_adopt(body, mesh_instance, root)
	var collision_shape := CollisionShape3D.new()
	collision_shape.name = "Collision"
	collision_shape.shape = collision
	_adopt(body, collision_shape, root)


func _add_refuge(root: Node3D, wood: StandardMaterial3D, roof: StandardMaterial3D) -> void:
	var height := _terrain.height_at(Layout.REFUGE.x, Layout.REFUGE.y)
	var body := StaticBody3D.new()
	body.name = "Refuge"
	body.position = Vector3(Layout.REFUGE.x, height, Layout.REFUGE.y)
	_adopt(root, body, root)
	_add_box(body, root, "Floor", Vector3(0.0, 0.10, 0.0), Vector3(6.4, 0.2, 4.6), wood)
	_add_box(body, root, "BackWall", Vector3(3.0, 1.40, 0.0), Vector3(0.2, 2.6, 4.2), wood)
	_add_box(body, root, "NorthWall", Vector3(0.0, 1.40, -2.1), Vector3(6.0, 2.6, 0.2), wood)
	_add_box(body, root, "SouthWall", Vector3(0.0, 1.40, 2.1), Vector3(6.0, 2.6, 0.2), wood)
	_add_box(body, root, "FrontLeft", Vector3(-3.0, 1.40, -1.35), Vector3(0.2, 2.6, 1.5), wood)
	_add_box(body, root, "FrontRight", Vector3(-3.0, 1.40, 1.35), Vector3(0.2, 2.6, 1.5), wood)
	_add_box(body, root, "DoorLintel", Vector3(-3.0, 2.45, 0.0), Vector3(0.2, 0.5, 1.2), wood)
	_add_box(body, root, "Roof", Vector3(0.0, 2.85, 0.0), Vector3(6.8, 0.2, 4.8), roof)
	_add_box(body, root, "Chimney", Vector3(2.0, 3.40, -1.2), Vector3(0.5, 1.2, 0.5), roof)
	_add_box(body, root, "Porch", Vector3(-3.6, 0.05, 0.0), Vector3(1.2, 0.1, 1.8), wood)
	_add_box(body, root, "Table", Vector3(1.4, 0.55, 0.0), Vector3(1.4, 0.7, 0.8), wood)
	_add_box(body, root, "Bunk", Vector3(1.8, 0.25, -1.3), Vector3(2.0, 0.4, 0.9), wood)
	var lamp := OmniLight3D.new()
	lamp.name = "Lamp"
	lamp.position = Vector3(0.0, 2.2, 0.0)
	lamp.light_color = Color(1.0, 0.66, 0.34)
	lamp.light_energy = 1.4
	lamp.omni_range = 7.0
	_adopt(body, lamp, root)


func _add_box(body: StaticBody3D, root: Node3D, name: String, position: Vector3,
		size: Vector3, material: StandardMaterial3D) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = name + "Mesh"
	mesh_instance.position = position
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	mesh_instance.material_override = material
	_adopt(body, mesh_instance, root)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.name = name + "Shape"
	collision.position = position
	collision.shape = shape
	_adopt(body, collision, root)


func _add_pines(root: Node3D) -> void:
	var pines := Node3D.new()
	pines.name = "Pines"
	_adopt(root, pines, root)
	var collisions := StaticBody3D.new()
	collisions.name = "PineCollisions"
	_adopt(root, collisions, root)
	var scene := load(Layout.PINE_SCENE) as PackedScene
	for placement: Dictionary in _placements:
		if str(placement["kind"]) != "pine":
			continue
		var pine := scene.instantiate() as Node3D
		pine.name = str(placement["id"])
		var position: Array = placement["position"]
		pine.position = Vector3(float(position[0]), float(position[1]), float(position[2]))
		pine.rotation_degrees.y = float(placement["rotation_y_deg"])
		pine.scale = Vector3.ONE * float(placement["scale"])
		_adopt(pines, pine, root)
		var height := 7.7 * float(placement["scale"])
		var shape := CylinderShape3D.new()
		shape.radius = 0.38 * float(placement["scale"])
		shape.height = height
		var collision := CollisionShape3D.new()
		collision.name = str(placement["id"]) + "Shape"
		collision.position = pine.position + Vector3.UP * height * 0.5
		collision.shape = shape
		_adopt(collisions, collision, root)


func _add_decorative_stones(root: Node3D) -> void:
	var stones := Node3D.new()
	stones.name = "DecorativeStones"
	_adopt(root, stones, root)
	var collisions := StaticBody3D.new()
	collisions.name = "StoneCollisions"
	_adopt(root, collisions, root)
	var scene := load(Layout.STONE_DECOR_SCENE) as PackedScene
	for placement: Dictionary in _placements:
		if str(placement["kind"]) != "stone" or bool(placement["harvestable"]):
			continue
		var stone := scene.instantiate() as Node3D
		stone.name = str(placement["id"])
		var position: Array = placement["position"]
		stone.position = Vector3(float(position[0]), float(position[1]) + 0.12,
			float(position[2]))
		stone.rotation_degrees.y = float(placement["rotation_y_deg"])
		stone.scale = Vector3.ONE * float(placement["scale"])
		_adopt(stones, stone, root)
		var size := Vector3(2.0, 0.62, 2.4) * float(placement["scale"])
		var shape := BoxShape3D.new()
		shape.size = size
		var collision := CollisionShape3D.new()
		collision.name = str(placement["id"]) + "Shape"
		collision.position = stone.position + Vector3.UP * size.y * 0.5
		collision.shape = shape
		_adopt(collisions, collision, root)


func _add_stump(root: Node3D) -> void:
	var scene := load(Layout.STUMP_SCENE) as PackedScene
	var stump := scene.instantiate() as Node3D
	stump.name = "ClearingStump"
	var height := _terrain.height_at(Layout.CLEARING.x + 2.0, Layout.CLEARING.y - 2.0)
	stump.position = Vector3(Layout.CLEARING.x + 2.0, height, Layout.CLEARING.y - 2.0)
	stump.rotation_degrees.y = 35.0
	stump.scale = Vector3.ONE * 1.1
	_adopt(root, stump, root)


func _add_player(root: Node3D) -> void:
	var spawn_position := _spawn_position()
	var spawn := Marker3D.new()
	spawn.name = "Spawn"
	spawn.position = spawn_position
	spawn.rotation_degrees.y = _spawn_rotation()
	_adopt(root, spawn, root)
	var scene := load("res://player/fps_player.tscn") as PackedScene
	var player := scene.instantiate() as Node3D
	player.name = "Player"
	player.position = spawn_position
	player.rotation_degrees.y = _spawn_rotation()
	_adopt(root, player, root)
	var local_input := LocalInputScript.new()
	local_input.name = "LocalInput"
	local_input.process_physics_priority = -10
	_adopt(player, local_input, root)
	var resources := Node3D.new()
	resources.name = "Resources"
	_adopt(root, resources, root)


func _add_spawn_sign(root: Node3D) -> void:
	var sign := Label3D.new()
	sign.name = "WorldLabSign"
	sign.text = "WORLD LAB — V0.1\nSeed %d" % Layout.SEED
	sign.position = _spawn_position() + Vector3(0.0, 2.6, 0.0)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.font_size = 64
	sign.pixel_size = 0.0035
	sign.outline_size = 10
	sign.modulate = Color(1.0, 1.0, 1.0)
	_adopt(root, sign, root)


func _add_hud(root: Node3D) -> void:
	var hud := CanvasLayer.new()
	hud.name = "Hud"
	_adopt(root, hud, root)
	var instructions := _label("Instructions", Vector2(16.0, 10.0),
		"World Lab — WASD/ZQSD, Espace, Maj sprint, 6 pioche, Clic gauche, E ramasser, Tab inventaire",
		16)
	_adopt(hud, instructions, root)
	var status := _label("Status", Vector2(16.0, 40.0), "", 16)
	_adopt(hud, status, root)
	var prompt := _label("DepositPrompt", Vector2.ZERO, "", 16)
	prompt.anchor_left = 0.5
	prompt.anchor_top = 0.5
	prompt.anchor_right = 0.5
	prompt.anchor_bottom = 0.5
	prompt.offset_left = -300.0
	prompt.offset_top = -140.0
	prompt.offset_right = 300.0
	prompt.offset_bottom = -70.0
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_adopt(hud, prompt, root)
	var crosshair := _label("Crosshair", Vector2.ZERO, "+", 24)
	crosshair.anchor_left = 0.5
	crosshair.anchor_top = 0.5
	crosshair.anchor_right = 0.5
	crosshair.anchor_bottom = 0.5
	crosshair.offset_left = -12.0
	crosshair.offset_top = -16.0
	crosshair.offset_right = 12.0
	crosshair.offset_bottom = 16.0
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_adopt(hud, crosshair, root)
	var metrics := _label("Metrics", Vector2.ZERO, "", 15)
	metrics.anchor_left = 1.0
	metrics.anchor_right = 1.0
	metrics.offset_left = -360.0
	metrics.offset_top = 10.0
	metrics.offset_right = -16.0
	metrics.offset_bottom = 90.0
	metrics.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_adopt(hud, metrics, root)


func _label(name: String, offset: Vector2, text: String, size: int) -> Label:
	var label := Label.new()
	label.name = name
	label.offset_left = offset.x
	label.offset_top = offset.y
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 1.0))
	label.add_theme_constant_override("outline_size", 6)
	return label


func _spawn_position() -> Vector3:
	return Vector3(Layout.SPAWN.x, _terrain.height_at(Layout.SPAWN.x, Layout.SPAWN.y),
		Layout.SPAWN.y)


func _spawn_rotation() -> float:
	var direction := Layout.CLEARING - Layout.SPAWN
	return rad_to_deg(atan2(-direction.x, -direction.y))


func _save_packed_scene(root: Node3D) -> bool:
	var packed := PackedScene.new()
	var error := packed.pack(root)
	if error != OK:
		push_error("World Lab scene packing failed: %s" % error_string(error))
		return false
	error = ResourceSaver.save(packed, SCENE_PATH)
	if error != OK:
		push_error("World Lab scene save failed: %s" % error_string(error))
		return false
	return true


func _save_manifest() -> bool:
	var data := {
		"schema_version": 1,
		"generator": "res://labs/world_lab/world_lab_generator.gd",
		"scene": SCENE_PATH,
		"seed": Layout.SEED,
		"map_size_m": Layout.MAP_SIZE,
		"grid": Layout.GRID,
		"path_half_width_m": Layout.PATH_HALF_WIDTH,
		"counts": {
			"pines": _kind_count("pine"),
			"stones": _kind_count("stone"),
			"iron": _kind_count("iron"),
			"harvestable": _harvestable_count(),
			"decorative": _placements.size() - _harvestable_count(),
		},
		"zones": _serializable_zones(),
		"paths": _serializable_paths(),
		"placements": _placements,
	}
	var file := FileAccess.open(MANIFEST_PATH, FileAccess.WRITE)
	if file == null:
		push_error("World Lab manifest cannot be opened for writing.")
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true


func _serializable_zones() -> Dictionary:
	var result := {}
	var zones := Layout.zones()
	for key: String in zones:
		var zone: Dictionary = zones[key]
		var center: Vector2 = zone["center"]
		result[key] = {"center": [center.x, center.y], "radius": zone["radius"]}
	return result


func _serializable_paths() -> Array:
	var result := []
	for polyline: PackedVector2Array in Layout.paths():
		var points := []
		for point: Vector2 in polyline:
			points.append([point.x, point.y])
		result.append(points)
	return result
