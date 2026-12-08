extends SceneTree

## Verifies that the environment variant keeps every Movement Lab node, size
## and collision intact while the PBR overlay and the daylight setup apply.

const ORIGINAL_SCENE_PATH := "res://labs/movement_lab/movement_lab.tscn"
const VARIANT_SCENE_PATH := "res://labs/movement_lab/movement_lab_environment.tscn"
const SETTINGS_PATH := "user://__environment_lab_test.json"
const LIBRARY_MATERIAL_PATHS: Array[String] = [
	"res://assets/materials/concrete.tres",
	"res://assets/materials/metal.tres",
	"res://assets/materials/metal_rusty.tres",
	"res://assets/materials/asphalt.tres",
	"res://assets/materials/dirt.tres",
	"res://assets/materials/grass.tres",
	"res://assets/materials/spawn_pad.tres",
]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(60.0).timeout.connect(_timeout)
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	var original: Node3D = (load(ORIGINAL_SCENE_PATH) as PackedScene).instantiate() as Node3D
	var variant: Node3D = (load(VARIANT_SCENE_PATH) as PackedScene).instantiate() as Node3D
	if not _expect(original != null and variant != null, "Both scenes load"):
		quit(1)
		return
	root.add_child(variant)
	await process_frame
	await process_frame

	_check_structure(original, variant)
	_check_geometry(original, variant)
	_check_player_untouched(original, variant)
	_check_materials(variant)
	_check_environment(variant)

	(root.get_node("MovementLabEnvironment") as Node).free()
	original.free()
	MovementSettingsStore.new().clear()
	print("Environment lab: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_structure(original: Node3D, variant: Node3D) -> void:
	var variant_paths := _collect_paths(variant.get_node("MovementLab") as Node3D)
	var missing: Array[String] = []
	for path: String in _collect_paths(original):
		if not variant_paths.has(path):
			missing.append(path)
	_expect(missing.is_empty(),
		"The variant keeps every original Movement Lab node, missing: %s" % [missing])


func _check_geometry(original: Node3D, variant: Node3D) -> void:
	var lab := variant.get_node("MovementLab") as Node3D
	var collision_count := 0
	for path: String in _collect_paths(original):
		var original_node := original.get_node(path)
		var variant_node := lab.get_node_or_null(path)
		if original_node is CSGShape3D:
			var original_csg := original_node as CSGShape3D
			var variant_csg := variant_node as CSGShape3D
			if original_csg.use_collision:
				collision_count += 1
			_expect(variant_csg != null
					and variant_csg.use_collision == original_csg.use_collision
					and variant_csg.position.is_equal_approx(original_csg.position)
					and variant_csg.rotation.is_equal_approx(original_csg.rotation)
					and variant_csg.scale.is_equal_approx(original_csg.scale),
				"CSG preserved: %s" % path)
			if original_csg is CSGBox3D:
				_expect((variant_csg as CSGBox3D).size.is_equal_approx((original_csg as CSGBox3D).size),
					"CSG box size preserved: %s" % path)
			if original_csg is CSGPolygon3D:
				var original_polygon := original_csg as CSGPolygon3D
				var variant_polygon := variant_csg as CSGPolygon3D
				_expect(variant_polygon.polygon == original_polygon.polygon
						and is_equal_approx(variant_polygon.depth, original_polygon.depth),
					"CSG polygon preserved: %s" % path)
		if original_node is MeshInstance3D:
			var original_mesh := original_node as MeshInstance3D
			var variant_mesh := variant_node as MeshInstance3D
			_expect(variant_mesh != null
					and variant_mesh.scale.is_equal_approx(original_mesh.scale)
					and variant_mesh.position.is_equal_approx(original_mesh.position),
				"Mesh instance transform preserved: %s" % path)
			if original_mesh.mesh is PlaneMesh:
				_expect((variant_mesh.mesh as PlaneMesh).size == (original_mesh.mesh as PlaneMesh).size,
					"Plane size preserved: %s" % path)
	_expect(collision_count > 0, "The original scene exposes CSG collisions (%d found)" % collision_count)


func _check_player_untouched(original: Node3D, variant: Node3D) -> void:
	var lab := variant.get_node("MovementLab") as Node3D
	var player_paths := _collect_paths(original.get_node("Player") as Node3D)
	var mismatches := 0
	for path: String in player_paths:
		var original_node := original.get_node("Player").get_node(path) as GeometryInstance3D
		var variant_node := lab.get_node("Player").get_node_or_null(path) as GeometryInstance3D
		if original_node == null:
			continue
		if variant_node == null or variant_node.material_override != original_node.material_override:
			mismatches += 1
	_expect(mismatches == 0, "Player materials are untouched by the environment overlay")


func _check_materials(variant: Node3D) -> void:
	var overlay := variant.get_node("EnvironmentOverlay")
	_expect(overlay.get_applied_material_count() > 0,
		"The overlay applies at least one material (%d applied)" % overlay.get_applied_material_count())
	var used_paths: Array[String] = []
	for node: Node in (variant.get_node("MovementLab") as Node).find_children(
			"*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		var material := geometry.material_override
		if material != null and material.resource_path != "" and not used_paths.has(material.resource_path):
			used_paths.append(material.resource_path)
	for library_path: String in LIBRARY_MATERIAL_PATHS:
		_expect(used_paths.has(library_path), "Library material used: %s" % library_path)
	var lab := variant.get_node("MovementLab")
	_expect_override(lab.get_node("Terrain"), "res://assets/materials/concrete.tres", "Terrain uses concrete")
	_expect_override(lab.get_node("Zones/FreeMovement/ZoneSurface"),
		"res://assets/materials/grass.tres", "Free Movement pad uses grass")
	_expect_override(lab.get_node("Zones/Ramps/ZoneSurface"),
		"res://assets/materials/dirt.tres", "Ramps pad uses dirt")
	_expect_override(lab.get_node("Zones/Stairs/LowStep1"),
		"res://assets/materials/metal.tres", "Stair steps use metal")
	_expect_override(lab.get_node("Zones/LowPassages/PassageWall1"),
		"res://assets/materials/metal_rusty.tres", "Low passage walls use rusty metal")
	_expect_override(lab.get_node("Zones/Spawn/SpawnPad"),
		"res://assets/materials/spawn_pad.tres", "Spawn pad uses the emissive accent")
	_expect_override(lab.get_node("Zones/Ramps/Ramp30Degrees"),
		"res://assets/materials/metal_rusty.tres", "Ramp geometry uses rusty metal")


func _check_environment(variant: Node3D) -> void:
	var lab := variant.get_node("MovementLab")
	var world_environment := lab.get_node("WorldEnvironment") as WorldEnvironment
	_expect(world_environment.environment != null
			and world_environment.environment.resource_path.ends_with("daylight_environment.tres"),
		"The variant swaps the placeholder environment for the daylight environment")
	var sun := lab.get_node("Sun") as DirectionalLight3D
	_expect(sun.shadow_enabled, "The sun casts shadows")
	_expect(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
		"The sun uses four shadow splits")
	_expect(sun.directional_shadow_max_distance <= 150.0,
		"Shadow distance stays bounded for the 100 m map")


func _expect_override(node: Node, expected_path: String, label: String) -> void:
	var geometry := node as GeometryInstance3D
	_expect(geometry != null and geometry.material_override != null
			and geometry.material_override.resource_path == expected_path, label)


func _collect_paths(node: Node, prefix := "") -> Array[String]:
	var paths: Array[String] = []
	for child: Node in node.get_children():
		var child_path: String = str(child.name) if prefix == "" else "%s/%s" % [prefix, child.name]
		paths.append(child_path)
		paths.append_array(_collect_paths(child, child_path))
	paths.sort()
	return paths


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		printerr("FAIL: ", label)
	return condition


func _timeout() -> void:
	printerr("FAIL: Environment lab suite timed out")
	quit(1)
