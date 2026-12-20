extends SceneTree

## OST-TECH-02 headless Godot 4.7.2 validation of both pilot variants:
## scale/orientation/pivot, 14 anchors, 5 PBR materials, collision boxes,
## A/B interchangeability at the 2.00 m grid, and the slope composition.

const SPEC_PATH := "res://assets/environment/construction/ost_tech_02/bridge_bay_spec.json"
const SCENE_PATH := "res://labs/construction_compare_ost_tech_02.tscn"
const MODEL_PATHS: Dictionary = {
	"a": "res://assets/environment/construction/ost_tech_02/variant_a/glb/ostravon-ostech02-bridge-bay-a-v1.glb",
	"b": "res://assets/environment/construction/ost_tech_02/variant_b/glb/ostravon-ostech02-bridge-bay-b-v1.glb",
}
const EXPECTED_MATERIALS: Array[String] = ["b2_bark", "b2_end_grain", "b2_pine_smoked", "b2_pine_worn", "iron_forged"]
const EXPECTED_TRIS := 5088
const EXPECTED_COLLISION_BOXES := 7
const SLOPE_BASE_Y := 1.25

var _checks: int = 0
var _failures: int = 0
var _spec: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	_failures += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])


func _frames(count: int) -> void:
	for index in count:
		await process_frame


func _near(a: float, b: float, tolerance: float) -> bool:
	return absf(a - b) <= tolerance


func _vec3(raw: Array) -> Vector3:
	return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))


func _load_spec() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SPEC_PATH))
	_expect(parsed is Dictionary, "Spec JSON loads")
	if parsed is Dictionary:
		_spec = parsed as Dictionary


func _run() -> void:
	create_timer(120.0).timeout.connect(func(): quit(1))
	_load_spec()
	_expect(str(_spec.get("status", "")) == "qualification-pilot-not-adopted", "Spec keeps the non-adopted qualification status")
	_check_spec_contract()
	for variant: String in ["a", "b"]:
		await _check_variant(variant)
	await _check_ab_tiling()
	await _check_comparison_scene()
	print("OST-TECH-02 Godot validation: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_spec_contract() -> void:
	var dims: Dictionary = _spec.get("dimensions", {}) as Dictionary
	var contract: Dictionary = _spec.get("contract_reference", {}) as Dictionary
	_expect(str(contract.get("version", "")) == "2.0.0-review" and str(contract.get("status", "")) == "reviewing",
		"Reference V2 contract remains 2.0.0-review/reviewing (read-only)")
	_expect(_near(float(dims.get("bay_pitch_m", 0.0)), 2.0, 0.0001),
		"Spec bay pitch is 2.00 m")
	_expect(_near(float(dims.get("post_section_m", 0.0)), 0.22, 0.0001) and _near(float(dims.get("post_height_m", 0.0)), 2.5, 0.0001),
		"Spec post section 0.22 m and height 2.50 m")
	_expect(_near(float(dims.get("deck_top_y_m", 0.0)), 1.4, 0.0001) and _near(float(dims.get("guardrail_height_m", 0.0)), 1.1, 0.0001),
		"Spec deck top +1.40 m and guardrail 1.10 m")
	_expect(_near(float(dims.get("beam_section_m", 0.0)), 0.22, 0.0001) and _near(float(dims.get("clear_walk_width_m", 0.0)), 1.56, 0.0001),
		"Spec beam section 0.22 m and clear walk width 1.56 m")
	_expect((_spec.get("anchors_godot", {}) as Dictionary).size() == 14, "Spec declares 14 anchors")
	_expect((_spec.get("collision_boxes_godot", []) as Array).size() == EXPECTED_COLLISION_BOXES,
		"Spec declares 7 collision boxes")
	_expect(int(_spec.get("triangle_budget", 0)) == 12000 and int(_spec.get("materials_budget", 0)) == 5,
		"Spec budgets are 12,000 triangles and 5 materials")


func _check_variant(variant: String) -> void:
	var path := str(MODEL_PATHS[variant])
	_expect(ResourceLoader.exists(path), "Variant %s GLB is imported as a PackedScene" % variant.to_upper())
	var packed := load(path) as PackedScene
	_expect(packed != null, "Variant %s PackedScene loads" % variant.to_upper())
	if packed == null:
		return
	var instance := packed.instantiate() as Node3D
	_expect(instance != null, "Variant %s instantiates as Node3D" % variant.to_upper())
	if instance == null:
		return
	root.add_child(instance)
	await _frames(2)
	instance.position = Vector3.ZERO
	instance.rotation = Vector3.ZERO
	await _frames(1)
	var bay_root := instance.find_child("BridgeBay", true, false) as Node3D
	_expect(bay_root != null, "%s root BridgeBay exists" % variant.to_upper())
	if bay_root == null:
		bay_root = instance
	_expect(bay_root.position.length() < 0.0001 and bay_root.global_position.length() < 0.0001,
		"%s pivot bottom_center is at the local/global origin" % variant.to_upper())
	var bounds := _mesh_bounds(bay_root)
	var size: Vector3 = bounds["size"] as Vector3
	var bbox_min: Vector3 = bounds["min"] as Vector3
	_expect(_near(size.x, 2.0, 0.012) and _near(size.z, 2.0, 0.012) and _near(size.y, 2.5, 0.012),
		"%s visual bounds are 2.00 x 2.50 x 2.00 m (measured %.4f x %.4f x %.4f)" % [variant.to_upper(), size.x, size.y, size.z])
	_expect(_near(bbox_min.y, 0.0, 0.002) and _near(size.y, 2.5, 0.012),
		"%s +Y up: posts start at y=0 and rise to y=2.50" % variant.to_upper())
	var anchor_count := 0
	var anchors_ok := true
	for anchor_name: String in (_spec.get("anchors_godot", {}) as Dictionary).keys():
		var anchor := bay_root.find_child("anchor_%s" % anchor_name, true, false) as Node3D
		anchor_count += 1 if anchor != null else 0
		if anchor == null:
			anchors_ok = false
			continue
		var expected := _vec3(((_spec.get("anchors_godot", {}) as Dictionary)[anchor_name] as Dictionary)["position"] as Array)
		if anchor.global_position.distance_to(expected) > 0.002:
			anchors_ok = false
			print("  anchor mismatch %s: %s vs %s" % [anchor_name, str(anchor.global_position), str(expected)])
	_expect(anchor_count == 14, "%s exposes all 14 anchor_* nodes" % variant.to_upper())
	_expect(anchors_ok, "%s anchors match the Godot spec positions within 2 mm" % variant.to_upper())
	var material_names: Array[String] = []
	var triangles := 0
	var albedo_sizes: Dictionary = {}
	var materials_ok := true
	var mesh_count := 0
	for node: Node in bay_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		mesh_count += 1
		if mesh_instance.mesh == null:
			materials_ok = false
			continue
		triangles += mesh_instance.mesh.get_faces().size() / 3
		for surface in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.mesh.surface_get_material(surface) as BaseMaterial3D
			if material == null:
				materials_ok = false
				continue
			var material_name := str(material.resource_name)
			if not material_names.has(material_name):
				material_names.append(material_name)
			albedo_sizes[material_name] = [material.albedo_texture.get_width(), material.albedo_texture.get_height()] if material.albedo_texture != null else [0, 0]
			if not _material_is_complete(material, material_name):
				materials_ok = false
	_expect(mesh_count == 7, "%s keeps 7 named mesh components" % variant.to_upper())
	_expect(triangles == EXPECTED_TRIS and triangles <= int(_spec.get("triangle_budget", 0)),
		"%s triangle count is %d (budget 12,000)" % [variant.to_upper(), triangles])
	material_names.sort()
	_expect(material_names == EXPECTED_MATERIALS, "%s uses exactly the 5 expected materials" % variant.to_upper())
	_expect(materials_ok, "%s PBR materials have albedo/normal/roughness textures and valid metallic values" % variant.to_upper())
	_expect(albedo_sizes.get("b2_pine_smoked", [0, 0]) == [512, 512] and albedo_sizes.get("iron_forged", [0, 0]) == [256, 256],
		"%s texture sizes: wood 512 px, iron 256 px" % variant.to_upper())
	# Collision bodies are attached at runtime by the comparison scene and are
	# checked on its module nodes in _check_scene_module_collision().
	instance.queue_free()
	await _frames(2)


func _material_is_complete(material: BaseMaterial3D, material_name: String) -> bool:
	if material.albedo_texture == null or material.normal_texture == null or material.roughness_texture == null:
		return false
	if material_name == "iron_forged":
		return material.metallic > 0.5
	return material.metallic < 0.01


func _mesh_bounds(root_node: Node3D) -> Dictionary:
	var minimum := Vector3(1e9, 1e9, 1e9)
	var maximum := Vector3(-1e9, -1e9, -1e9)
	for node: Node in root_node.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var aabb := mesh_instance.mesh.get_aabb()
		for corner_index in 8:
			var corner := Vector3(
				aabb.position.x + (aabb.size.x if (corner_index & 1) != 0 else 0.0),
				aabb.position.y + (aabb.size.y if (corner_index & 2) != 0 else 0.0),
				aabb.position.z + (aabb.size.z if (corner_index & 4) != 0 else 0.0))
			var world_corner := mesh_instance.global_transform * corner
			minimum = minimum.min(world_corner)
			maximum = maximum.max(world_corner)
	return {"min": minimum, "max": maximum, "size": maximum - minimum}


func _instantiate_variant(variant: String, world_position: Vector3, node_name: String) -> Node3D:
	var packed := load(str(MODEL_PATHS[variant])) as PackedScene
	if packed == null:
		return null
	var instance := packed.instantiate() as Node3D
	if instance == null:
		return null
	instance.name = node_name
	instance.position = world_position
	root.add_child(instance)
	return instance


func _check_ab_tiling() -> void:
	var module_a := _instantiate_variant("a", Vector3.ZERO, "TilingA")
	var module_b := _instantiate_variant("b", Vector3(2.0, 0.0, 0.0), "TilingB")
	await _frames(2)
	_expect(module_a != null and module_b != null, "A and B instantiate for the 2.00 m tiling test")
	if module_a == null or module_b == null:
		return
	var root_a := module_a.find_child("BridgeBay", true, false) as Node3D
	var root_b := module_b.find_child("BridgeBay", true, false) as Node3D
	var side_px_a := root_a.find_child("anchor_side_px", true, false) as Node3D
	var side_nx_b := root_b.find_child("anchor_side_nx", true, false) as Node3D
	_expect(side_px_a.global_position.distance_to(side_nx_b.global_position) < 0.0001,
		"A side_px and B side_nx coincide at the 2.00 m boundary (deck anchors at +1.00/+3.00 m in world)")
	_expect(_near(side_px_a.global_position.x, 1.0, 0.0001) and _near(side_nx_b.global_position.x, 1.0, 0.0001)
		and _near(side_px_a.global_position.y, 1.40, 0.0001),
		"Shared deck boundary sits at x=1.00 m, y=1.40 m")
	var bounds_a := _mesh_bounds(root_a)
	var bounds_b := _mesh_bounds(root_b)
	var size_a: Vector3 = bounds_a["size"] as Vector3
	var size_b: Vector3 = bounds_b["size"] as Vector3
	_expect(size_a.distance_to(size_b) < 0.0002, "A and B have identical visual bounds within 0.2 mm")
	var max_a: Vector3 = bounds_a["max"] as Vector3
	var min_b: Vector3 = bounds_b["min"] as Vector3
	_expect(_near(max_a.x, 1.0, 0.0005) and _near(min_b.x, 1.0, 0.0005) and min_b.x >= max_a.x - 0.0005,
		"A and B bays touch at the 2.00 m boundary without interpenetration (A max x=%.5f, B min x=%.5f)" % [max_a.x, min_b.x])
	var top_a := (bounds_a["max"] as Vector3).y
	var top_b := (bounds_b["max"] as Vector3).y
	_expect(_near(top_a, top_b, 0.0001) and _near(top_a, 2.5, 0.012), "A/B top rails align at the same height")
	module_a.queue_free()
	module_b.queue_free()
	await _frames(2)


func _check_comparison_scene() -> void:
	var packed := load(SCENE_PATH) as PackedScene
	_expect(packed != null, "Comparison scene loads")
	if packed == null:
		return
	var scene := packed.instantiate() as Node3D
	_expect(scene != null, "Comparison scene instantiates as Node3D")
	if scene == null:
		return
	root.add_child(scene)
	await _frames(2)
	for node_name: String in ["ShowcaseA", "ShowcaseB", "SlopeBay0A", "SlopeBay1B", "SlopeBay2A"]:
		var module := scene.get_node_or_null(node_name) as Node3D
		_expect(module != null and module.get_node_or_null("BridgeBay") != null and module.get_node_or_null("BridgeBay/ModuleCollision") != null,
			"Scene node %s exists with its GLB and collision" % node_name)
		if module != null:
			_check_scene_module_collision(module, node_name)
	_check_scene_alignment(scene)
	_check_scene_landings(scene)
	_check_scene_footings(scene)
	_check_scene_terrain_slope(scene)
	var camera_nodes := scene.find_children("Camera_*", "Camera3D", true, false)
	_expect(camera_nodes.size() == 6, "Scene exposes 6 review cameras")
	_expect(scene.get_node_or_null("Hud/CameraLabel") is Label, "HUD camera label exists")
	scene.queue_free()
	await _frames(2)


func _check_scene_module_collision(module: Node3D, node_name: String) -> void:
	var collision := module.get_node_or_null("BridgeBay/ModuleCollision") as StaticBody3D
	_expect(collision != null and collision.collision_layer == 16 and collision.collision_mask == 0,
		"%s collision body is a StaticBody3D on construction layer 16" % node_name)
	if collision == null:
		return
	var shapes := collision.get_children().filter(func(child: Node) -> bool: return child is CollisionShape3D)
	_expect(shapes.size() == EXPECTED_COLLISION_BOXES, "%s exposes 7 collision boxes" % node_name)
	var boxes_ok := true
	for shape_node: Node in shapes:
		var name_id := str(shape_node.name).trim_prefix("Box_")
		var expected_size := Vector3.ZERO
		var expected_center := Vector3.ZERO
		for raw: Variant in _spec.get("collision_boxes_godot", []) as Array:
			var box: Dictionary = raw as Dictionary
			if str(box.get("id", "")) == name_id:
				expected_size = _vec3(box.get("size", []) as Array)
				expected_center = _vec3(box.get("center", []) as Array)
		var shape_node_3d := shape_node as CollisionShape3D
		var shape := shape_node_3d.shape as BoxShape3D
		if shape == null or shape.size.distance_to(expected_size) > 0.0001 or shape_node_3d.position.distance_to(expected_center) > 0.0001:
			boxes_ok = false
	_expect(boxes_ok, "%s collision box ids, centers and sizes match the spec" % node_name)


func _check_scene_alignment(scene: Node3D) -> void:
	var centers := {"SlopeBay0A": -2.0, "SlopeBay1B": 0.0, "SlopeBay2A": 2.0}
	var previous_right := -INF
	for node_name: String in centers.keys():
		var module := scene.get_node_or_null(node_name) as Node3D
		if module == null:
			continue
		_expect(_near(module.global_position.x, float(centers[node_name]), 0.0001)
			and _near(module.global_position.y, SLOPE_BASE_Y, 0.0001)
			and _near(module.global_position.z, 0.0, 0.0001),
			"%s is placed on the 2.00 m grid at (%+.1f, %.2f, 0.0)" % [node_name, float(centers[node_name]), SLOPE_BASE_Y])
		var bounds := _mesh_bounds(module.find_child("BridgeBay", true, false) as Node3D)
		var bbox_min: Vector3 = bounds["min"] as Vector3
		var bbox_max: Vector3 = bounds["max"] as Vector3
		_expect(_near(bbox_max.y, SLOPE_BASE_Y + 2.5, 0.012) and _near(bbox_min.y, SLOPE_BASE_Y, 0.012),
			"%s stays level with its base at y=%.2f and top at y=%.2f" % [node_name, SLOPE_BASE_Y, SLOPE_BASE_Y + 2.5])
		_expect(bbox_min.x >= previous_right - 0.0005, "%s starts at or after the previous bay boundary (%.4f >= %.4f)" % [node_name, bbox_min.x, previous_right])
		previous_right = bbox_max.x
	_expect(_near(previous_right, 3.0014, 0.003), "Three -2/0/+2 bays end at x=+3.00 m (+0.0014 m tolerance)")


func _check_scene_landings(scene: Node3D) -> void:
	var bridge_deck_top := SLOPE_BASE_Y + 1.40
	for node_name: String in ["LandingB2Floor_W", "LandingB2Floor_E"]:
		var landing := scene.get_node_or_null(node_name) as Node3D
		_expect(landing != null, "B.2 landing floor %s is instantiated" % node_name)
		if landing == null:
			continue
		var bounds := _mesh_bounds(landing)
		var bbox_min: Vector3 = bounds["min"] as Vector3
		var bbox_max: Vector3 = bounds["max"] as Vector3
		_expect(_near(bbox_max.y, bridge_deck_top, 0.02),
			"%s top is flush with the bridge deck top (%.4f vs %.4f)" % [node_name, bbox_max.y, bridge_deck_top])
		var expected_x := -4.0 if node_name.ends_with("_W") else 4.0
		_expect(_near((bbox_min.x + bbox_max.x) * 0.5, expected_x, 0.05) and _near(bbox_max.x - bbox_min.x, 2.0, 0.05),
			"%s is a 2.00 m B.2 floor centered at x=%+.1f" % [node_name, expected_x])
		var near_edge := bbox_max.x if node_name.ends_with("_W") else bbox_min.x
		_expect(_near(near_edge, -3.0 if node_name.ends_with("_W") else 3.0, 0.05),
			"%s meets the bridge boundary at x=%+.1f" % [node_name, -3.0 if node_name.ends_with("_W") else 3.0])
		_expect(scene.get_node_or_null("LandingCollision_%s" % ("W" if node_name.ends_with("_W") else "E")) != null,
			"%s has a landing collision box" % node_name)


func _check_scene_footings(scene: Node3D) -> void:
	var footings := scene.find_children("Footing_*", "MeshInstance3D", true, false)
	_expect(footings.size() == 8, "Slope composition creates 8 merged footing groups (3 bays, paired boundary posts)")
	var paired := 0
	var tops_ok := true
	var heights: Array[float] = []
	for node: Node in footings:
		var footing := node as MeshInstance3D
		paired += 1 if int(footing.get_meta("paired_posts", 0)) == 2 else 0
		var aabb := footing.mesh.get_aabb()
		var top_y := footing.global_position.y + aabb.position.y + aabb.size.y
		var bottom_y := footing.global_position.y + aabb.position.y
		if not _near(top_y, SLOPE_BASE_Y, 0.002):
			tops_ok = false
		heights.append(bottom_y)
	_expect(paired == 4, "4 footings are widened for paired posts at the two shared bay boundaries")
	_expect(tops_ok, "All footing tops sit exactly at the module base y=%.2f" % SLOPE_BASE_Y)
	var minimum_height: float = float(heights.min()) if not heights.is_empty() else 0.0
	var maximum_height: float = float(heights.max()) if not heights.is_empty() else 0.0
	_expect(maximum_height - minimum_height > 0.6, "Footing bottoms follow the terrain drop (range %.2f m > 0.60 m)" % (maximum_height - minimum_height))
	var paired_footing := false
	for node: Node in footings:
		var footing := node as MeshInstance3D
		if int(footing.get_meta("paired_posts", 0)) == 2:
			paired_footing = _near(footing.mesh.get_aabb().size.x, 0.77, 0.001)
			break
	_expect(paired_footing, "Paired boundary footing width is 0.77 m (two 0.22 m posts + 0.55 m footing)")


func _check_scene_terrain_slope(scene: Node3D) -> void:
	var uphill: float = float(scene.call("_ground_height", -3.0, 0.0))
	var downhill: float = float(scene.call("_ground_height", 3.0, 0.0))
	_expect(uphill - downhill > 0.7, "Terrain falls from x=-3 to x=+3 (%.3f m to %.3f m, %.1f degrees)" % [uphill, downhill, rad_to_deg(atan2(uphill - downhill, 6.0))])
	_expect(scene.get_node_or_null("SlopeTerrain") != null and scene.get_node_or_null("SlopeTerrain/TerrainMesh") != null,
		"Sloped terrain mesh and collider exist")
	_expect(scene.get_node_or_null("ShowcasePad") != null and scene.get_node_or_null("ShowcasePadCollision") != null,
		"Flat showcase pad exists for the A/B comparison")
