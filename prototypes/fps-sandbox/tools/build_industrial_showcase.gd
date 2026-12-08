extends SceneTree

## Builds the reusable industrial showcase subscene from the CC0 asset kit.
## Run headless after an import:
##   godot --headless --path . --script res://tools/build_industrial_showcase.gd

const OUTPUT_PATH := "res://labs/environment_showcase/industrial_showcase.tscn"
const MATERIAL_ROOT := "res://assets/environment/materials"
const MODEL_ROOT := "res://assets/environment/models"
const MESH_ROOT := "res://assets/environment/meshes"

const ZONE_WIDTH := 26.0
const ZONE_DEPTH := 22.0

var _root: Node3D
var _prop_counts: Dictionary = {}
var _random := RandomNumberGenerator.new()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_PATH.get_base_dir()))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MESH_ROOT))
	_random.seed = 20261206
	_root = Node3D.new()
	_root.name = "IndustrialShowcase"
	_build_ground()
	_build_curbs()
	_build_walls()
	_build_container()
	_build_gantry()
	_build_props()
	_build_vegetation()
	_build_signs()
	_set_owners(_root)
	var packed := PackedScene.new()
	var error := packed.pack(_root)
	if error != OK:
		push_error("Pack failed: %s" % error_string(error))
	else:
		error = ResourceSaver.save(packed, OUTPUT_PATH)
		print("Saved ", OUTPUT_PATH, " -> ", error_string(error))
	_root.free()
	quit(0)


func _material(name: String) -> Material:
	return load("%s/%s.tres" % [MATERIAL_ROOT, name]) as Material


func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = _ground_mesh()
	ground.material_override = _material("ground_blend")
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(ground)
	ground.owner = _root


func _ground_mesh() -> ArrayMesh:
	var columns := int(ZONE_WIDTH / 0.5)
	var rows := int(ZONE_DEPTH / 0.5)
	var noise := FastNoiseLite.new()
	noise.seed = 20261206
	noise.frequency = 0.18
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(rows):
		for column in range(columns):
			var x0 := -ZONE_WIDTH * 0.5 + column * 0.5
			var x1 := x0 + 0.5
			var z0 := -ZONE_DEPTH * 0.5 + row * 0.5
			var z1 := z0 + 0.5
			var p00 := Vector3(x0, _ground_height(noise, x0, z0), z0)
			var p10 := Vector3(x1, _ground_height(noise, x1, z0), z0)
			var p01 := Vector3(x0, _ground_height(noise, x0, z1), z1)
			var p11 := Vector3(x1, _ground_height(noise, x1, z1), z1)
			_add_triangle(surface, p00, p01, p10)
			_add_triangle(surface, p10, p01, p11)
	surface.generate_normals()
	return surface.commit()


func _ground_height(noise: FastNoiseLite, x: float, z: float) -> float:
	var edge_falloff := clampf((ZONE_WIDTH * 0.5 - absf(x)) / 3.0, 0.0, 1.0) \
		* clampf((ZONE_DEPTH * 0.5 - absf(z)) / 3.0, 0.0, 1.0)
	return noise.get_noise_2d(x, z) * 0.045 * edge_falloff


func _add_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (b - a).cross(c - a).normalized()
	surface.set_normal(normal)
	surface.add_vertex(a)
	surface.set_normal(normal)
	surface.add_vertex(b)
	surface.set_normal(normal)
	surface.add_vertex(c)


func _build_curbs() -> void:
	var concrete := _material("concrete_barrier")
	_solid_box("CurbNorth", Vector3(0, 0.06, -ZONE_DEPTH * 0.5), Vector3(ZONE_WIDTH, 0.12, 0.3), concrete, 0.0, false)
	_solid_box("CurbSouth", Vector3(0, 0.06, ZONE_DEPTH * 0.5), Vector3(ZONE_WIDTH, 0.12, 0.3), concrete, 0.0, false)
	_solid_box("CurbWest", Vector3(-ZONE_WIDTH * 0.5, 0.06, 0), Vector3(0.3, 0.12, ZONE_DEPTH), concrete, 0.0, false)


func _build_walls() -> void:
	var wall := _material("concrete_wall")
	var barrier := _material("concrete_barrier")
	var rusty := _material("metal_rusty")
	var corrugated := _material("corrugated_metal")
	_solid_box("WestWallNorth", Vector3(-12.8, 1.7, -6), Vector3(0.35, 3.4, 8.0), wall)
	_solid_box("WestWallSouth", Vector3(-12.8, 1.4, 5.5), Vector3(0.35, 2.8, 9.0), wall)
	_solid_box("WestDoorLintel", Vector3(-12.8, 3.1, -0.5), Vector3(0.35, 0.4, 3.0), rusty)
	_solid_box("WestWallPanels", Vector3(-12.55, 1.5, 5.5), Vector3(0.08, 2.2, 7.5), corrugated, 0.0, false)
	_solid_box("NorthWallWest", Vector3(-7.4, 1.9, -10.8), Vector3(10.8, 3.8, 0.35), wall)
	_solid_box("NorthWallEast", Vector3(8.4, 1.6, -10.8), Vector3(8.8, 3.2, 0.35), wall)
	_solid_box("NorthLintel", Vector3(0.5, 3.4, -10.8), Vector3(6.0, 0.35, 0.35), rusty, 0.0, false)
	_solid_box("SouthFence", Vector3(-6.0, 1.0, 10.8), Vector3(13.5, 2.0, 0.12), corrugated)
	_solid_box("SouthFencePostWest", Vector3(-12.7, 1.1, 10.8), Vector3(0.2, 2.2, 0.2), rusty)
	_solid_box("SouthFencePostEast", Vector3(0.7, 1.1, 10.8), Vector3(0.2, 2.2, 0.2), rusty)
	for index in range(3):
		_prop("concrete_road_barrier", Vector3(12.5, 0, -6.0 + index * 6.0), PI * 0.5, 1.0,
			Vector3(0.64, 0.83, 1.55), Vector3(0, 0.42, 0))
	_solid_box("EastGatePost", Vector3(12.8, 1.4, 3.0), Vector3(0.25, 2.8, 0.25), barrier)
	_solid_box("EastGateBeam", Vector3(10.8, 2.7, 3.0), Vector3(4.0, 0.25, 0.25), rusty, 0.0, false)


func _build_container() -> void:
	var holder := Node3D.new()
	holder.name = "Container"
	holder.position = Vector3(-6.5, 0, -6.6)
	holder.rotation.y = deg_to_rad(12.0)
	_root.add_child(holder)
	holder.owner = _root
	var painted := _material("metal_painted")
	var rusty := _material("metal_rusty")
	_solid_box("Body", Vector3(0, 1.3, 0), Vector3(5.8, 2.6, 2.4), painted, 0.0, true, holder)
	_solid_box("Roof", Vector3(0, 2.62, 0), Vector3(5.9, 0.08, 2.5), rusty, 0.0, false, holder)
	for index in range(8):
		var x := -2.8 + index * 0.8
		_solid_box("RibWest%d" % index, Vector3(x, 1.3, -1.22), Vector3(0.12, 2.5, 0.06), rusty, 0.0, false, holder)
		_solid_box("RibEast%d" % index, Vector3(x, 1.3, 1.22), Vector3(0.12, 2.5, 0.06), rusty, 0.0, false, holder)
	_solid_box("DoorFrame", Vector3(2.85, 1.3, 0), Vector3(0.12, 2.5, 2.2), rusty, 0.0, false, holder)
	_solid_box("DoorBar", Vector3(2.95, 1.3, 0.9), Vector3(0.06, 2.3, 0.08), _material("metal"), 0.0, false, holder)


func _build_gantry() -> void:
	var rusty := _material("metal_rusty")
	var metal := _material("metal")
	_solid_box("GantryPostWest", Vector3(3.5, 2.6, -5.0), Vector3(0.35, 5.2, 0.35), rusty)
	_solid_box("GantryPostEast", Vector3(7.5, 2.6, -5.0), Vector3(0.35, 5.2, 0.35), rusty)
	_solid_box("GantryBeam", Vector3(5.5, 5.1, -5.0), Vector3(4.4, 0.4, 0.4), rusty, 0.0, false)
	_solid_box("GantryBrace", Vector3(5.5, 4.4, -5.0), Vector3(4.0, 0.16, 0.16), metal, 0.0, false)
	_solid_box("HoistChain", Vector3(5.5, 3.9, -5.0), Vector3(0.06, 2.0, 0.06), metal, 0.0, false)
	_solid_box("HoistHook", Vector3(5.5, 2.82, -5.0), Vector3(0.22, 0.3, 0.12), rusty, 0.0, false)


func _build_props() -> void:
	_prop("wooden_crate_01", Vector3(-9.2, 0, -2.0), 0.3, 1.0, Vector3(0.85, 0.4, 0.45), Vector3(0, 0.2, 0))
	_prop("wooden_crate_01", Vector3(-9.3, 0.38, -1.95), -0.4, 0.9, Vector3(0.8, 0.36, 0.4), Vector3(0, 0.18, 0))
	_prop("wooden_military_crate", Vector3(-7.9, 0, -1.4), 1.2, 1.0, Vector3(1.24, 0.47, 0.52), Vector3(0, 0.24, 0))
	_prop("wooden_military_crate", Vector3(-8.0, 0.45, -1.35), 1.05, 0.95)
	_prop("Barrel_01", Vector3(-11.6, 0, 7.6), 0.4, 1.0, Vector3(0.56, 0.88, 0.56), Vector3(0, 0.44, 0))
	_prop("Barrel_01", Vector3(-10.8, 0, 8.3), 1.7, 1.0)
	_prop("Barrel_01", Vector3(-11.3, 0, 9.0), 2.9, 1.0)
	_prop("industrial_pastic_container", Vector3(-11.0, 0, -8.2), 0.7, 1.0)
	_prop("planter_box_02", Vector3(9.6, 0, 8.6), -0.4, 1.0, Vector3(1.25, 0.45, 0.47), Vector3(0, 0.22, 0))
	_prop("modular_industrial_pipes_01", Vector3(-8.0, 0, -10.2), 0.0, 1.0)
	_prop("modular_industrial_pipes_01", Vector3(6.0, 0, -10.1), PI, 0.9)
	_prop("street_lamp_01", Vector3(-10.8, 0, 2.0), -PI * 0.5, 1.0)
	_prop("boulder_01", Vector3(10.4, 0, 8.8), 0.8, 0.85, Vector3(1.1, 0.85, 1.55), Vector3(0, 0.42, 0))
	_prop("rock_07", Vector3(11.4, 0, 6.6), 1.9, 3.2)
	_prop("rock_09", Vector3(-11.8, 0, 9.6), 0.5, 6.0)
	_prop("rock_07", Vector3(-5.2, 0, 9.8), 3.3, 2.2)
	_prop("rock_09", Vector3(4.0, 0, 10.0), 2.2, 5.0)
	_add_lamp_light(Vector3(-10.45, 3.55, 2.0))


func _add_lamp_light(position: Vector3) -> void:
	var light := SpotLight3D.new()
	light.name = "LampLight"
	light.position = position
	light.rotation_degrees = Vector3(-75, 0, 0)
	light.light_color = Color(1.0, 0.78, 0.5)
	light.light_energy = 2.2
	light.spot_range = 14.0
	light.spot_angle = 48.0
	light.shadow_enabled = true
	_root.add_child(light)
	light.owner = _root


func _build_vegetation() -> void:
	var grass_mesh := _merged_grass_mesh()
	if grass_mesh != null:
		var save_error := ResourceSaver.save(grass_mesh, "%s/grass_clump.res" % MESH_ROOT)
		if save_error != OK:
			push_error("Cannot save grass clump: %s" % error_string(save_error))
		_scatter_grass(grass_mesh, Rect2(-12.0, 6.0, 22.0, 4.5), 160)
		_scatter_grass(grass_mesh, Rect2(-12.5, -10.0, 3.0, 18.0), 90)
		_scatter_grass(grass_mesh, Rect2(8.5, 2.0, 3.5, 7.0), 60)
	_prop("fern_02", Vector3(-11.9, 0, -3.4), 0.2, 1.0)
	_prop("fern_02", Vector3(10.8, 0, 5.0), 1.8, 0.9)
	_prop("fern_02", Vector3(-4.0, 0, 10.2), 3.0, 0.8)
	_prop("shrub_01", Vector3(-8.0, 0, 9.9), 0.3, 0.9)
	_prop("shrub_01", Vector3(11.8, 0, -2.0), 2.1, 0.8)


func _merged_grass_mesh() -> ArrayMesh:
	var packed := load("%s/grass_medium_01/grass_medium_01_1k.gltf" % MODEL_ROOT) as PackedScene
	if packed == null:
		return null
	var instance := packed.instantiate()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material: Material = null
	for node: Node in instance.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			material = mesh_instance.mesh.surface_get_material(surface_index)
			surface.append_from(mesh_instance.mesh, surface_index, mesh_instance.transform)
	surface.set_material(material)
	var merged := surface.commit()
	instance.free()
	return merged


func _scatter_grass(grass_mesh: Mesh, area: Rect2, count: int) -> void:
	var multi_mesh := MultiMesh.new()
	multi_mesh.transform_format = MultiMesh.TRANSFORM_3D
	multi_mesh.mesh = grass_mesh
	multi_mesh.instance_count = count
	for index in range(count):
		var position := Vector3(
			_random.randf_range(area.position.x, area.position.x + area.size.x),
			0.0,
			_random.randf_range(area.position.y, area.position.y + area.size.y))
		var yaw := _random.randf_range(0.0, TAU)
		var scale_factor := _random.randf_range(0.7, 1.6)
		multi_mesh.set_instance_transform(index,
			Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_factor), position))
	var instance := MultiMeshInstance3D.new()
	instance.name = "Grass%d" % int(_prop_counts.get("grass", 0))
	_prop_counts["grass"] = int(_prop_counts.get("grass", 0)) + 1
	instance.multimesh = multi_mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(instance)
	instance.owner = _root


func _build_signs() -> void:
	var sign := Label3D.new()
	sign.name = "ZoneSign"
	sign.position = Vector3(11.0, 2.6, 0.0)
	sign.rotation_degrees = Vector3(0, -90, 0)
	sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sign.pixel_size = 0.012
	sign.font_size = 72
	sign.text = "INDUSTRIAL\nDEMO  E0.2"
	sign.modulate = Color(0.95, 0.82, 0.55)
	_root.add_child(sign)
	sign.owner = _root


func _solid_box(node_name: String, position: Vector3, size: Vector3, material: Material,
		rotation_y := 0.0, with_collision := true, parent: Node3D = null) -> Node3D:
	var holder: Node3D
	if with_collision:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		shape.shape = box_shape
		body.add_child(shape)
		holder = body
	else:
		holder = Node3D.new()
	holder.name = node_name
	holder.position = position
	holder.rotation.y = rotation_y
	(parent if parent != null else _root).add_child(holder)
	holder.owner = _root
	var mesh_instance := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	box_mesh.material = material
	mesh_instance.mesh = box_mesh
	holder.add_child(mesh_instance)
	mesh_instance.owner = _root
	return holder


func _prop(model: String, position: Vector3, rotation_y: float, scale_factor := 1.0,
		collision_size := Vector3.ZERO, collision_offset := Vector3.ZERO) -> Node3D:
	var packed := load("%s/%s/%s_1k.gltf" % [MODEL_ROOT, model, model]) as PackedScene
	if packed == null:
		push_error("Missing model %s" % model)
		return null
	var count := int(_prop_counts.get(model, 0))
	_prop_counts[model] = count + 1
	var holder := Node3D.new()
	holder.name = "%s%d" % [model.to_pascal_case(), count]
	holder.position = position
	holder.rotation.y = rotation_y
	holder.scale = Vector3.ONE * scale_factor
	_root.add_child(holder)
	holder.owner = _root
	if collision_size != Vector3.ZERO:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = collision_size
		shape.shape = box_shape
		shape.position = collision_offset
		body.add_child(shape)
		holder.add_child(body)
		body.owner = _root
		shape.owner = _root
	var instance := packed.instantiate()
	holder.add_child(instance)
	instance.owner = _root
	return holder


func _set_owners(node: Node) -> void:
	for child: Node in node.get_children():
		if child.owner == null:
			child.owner = _root
		_set_owners(child)
