extends SceneTree

## Builds the E0.2 industrial showcase subscene from the CC0 environment kit.
## Run headless after an import:
##   godot --headless --path . --script res://tools/build_industrial_showcase_e02.gd

const OUTPUT_PATH := "res://labs/environment_showcase/industrial_showcase_e02.tscn"
const GRASS_MESH_PATH := "res://assets/environment/meshes/grass_clump.res"
const MATERIAL_ROOT := "res://assets/environment/materials"
const MODEL_ROOT := "res://assets/environment/models"

const ZONE_WIDTH := 26.0
const ZONE_DEPTH := 22.0
const GROUND_CELL := 0.5

var _root: Node3D
var _counts: Dictionary = {}
var _random := RandomNumberGenerator.new()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_PATH.get_base_dir()))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(GRASS_MESH_PATH.get_base_dir()))
	_random.seed = 20261206
	_root = Node3D.new()
	_root.name = "IndustrialShowcaseE02"
	_build_ground()
	_build_perimeter()
	_build_container()
	_build_gantry()
	_build_small_props()
	_build_pipes_and_lamp()
	_build_vegetation()
	_build_signage()
	_assign_owners(_root)
	var packed := PackedScene.new()
	var pack_error := packed.pack(_root)
	if pack_error != OK:
		push_error("Pack failed: %s" % error_string(pack_error))
	else:
		var save_error := ResourceSaver.save(packed, OUTPUT_PATH)
		print("Saved ", OUTPUT_PATH, " -> ", error_string(save_error))
	_root.free()
	quit(0)


func _material(material_name: String) -> Material:
	return load("%s/%s.tres" % [MATERIAL_ROOT, material_name]) as Material


func _model(model_name: String) -> PackedScene:
	return load("%s/%s/%s_1k.gltf" % [MODEL_ROOT, model_name, model_name]) as PackedScene


func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = _ground_mesh()
	ground.material_override = _material("ground_blend")
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(ground)
	ground.owner = _root
	_add_gravel_patch("GravelPatchWest", Vector2(-9.5, 4.5), Vector2(3.2, 2.0))
	_add_gravel_patch("GravelPatchEast", Vector2(7.0, -6.0), Vector2(2.4, 1.6))


func _ground_mesh() -> ArrayMesh:
	var columns := int(ZONE_WIDTH / GROUND_CELL)
	var rows := int(ZONE_DEPTH / GROUND_CELL)
	var noise := FastNoiseLite.new()
	noise.seed = 20261206
	noise.frequency = 0.18
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(rows):
		for column in range(columns):
			var x0 := -ZONE_WIDTH * 0.5 + column * GROUND_CELL
			var x1 := x0 + GROUND_CELL
			var z0 := -ZONE_DEPTH * 0.5 + row * GROUND_CELL
			var z1 := z0 + GROUND_CELL
			_add_ground_triangle(surface, noise,
				Vector2(x0, z0), Vector2(x0, z1), Vector2(x1, z0))
			_add_ground_triangle(surface, noise,
				Vector2(x1, z0), Vector2(x0, z1), Vector2(x1, z1))
	surface.generate_normals()
	return surface.commit()


func _ground_height(noise: FastNoiseLite, point: Vector2) -> float:
	var edge_falloff := clampf((ZONE_WIDTH * 0.5 - absf(point.x)) / 3.0, 0.0, 1.0) \
		* clampf((ZONE_DEPTH * 0.5 - absf(point.y)) / 3.0, 0.0, 1.0)
	return noise.get_noise_2d(point.x, point.y) * 0.045 * edge_falloff


func _add_ground_triangle(surface: SurfaceTool, noise: FastNoiseLite,
		a: Vector2, b: Vector2, c: Vector2) -> void:
	for point: Vector2 in [a, b, c]:
		surface.set_normal(_ground_normal(noise, point))
		surface.add_vertex(Vector3(point.x, _ground_height(noise, point), point.y))


func _ground_normal(noise: FastNoiseLite, point: Vector2) -> Vector3:
	var epsilon := 0.05
	var dx := _ground_height(noise, point + Vector2(epsilon, 0)) - _ground_height(noise, point - Vector2(epsilon, 0))
	var dz := _ground_height(noise, point + Vector2(0, epsilon)) - _ground_height(noise, point - Vector2(0, epsilon))
	return Vector3(-dx, 2.0 * epsilon, -dz).normalized()


func _add_gravel_patch(node_name: String, center: Vector2, size: Vector2) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 18
	var previous := Vector2.ZERO
	for index in range(segments + 1):
		var angle := TAU * index / segments
		var radius := 0.5 + 0.18 * sin(angle * 3.0) + 0.1 * sin(angle * 7.0)
		var point := Vector2(cos(angle), sin(angle)) * radius
		if index > 0:
			surface.set_normal(Vector3.UP)
			surface.add_vertex(Vector3(previous.x * size.x, 0.012, previous.y * size.y))
			surface.set_normal(Vector3.UP)
			surface.add_vertex(Vector3(point.x * size.x, 0.012, point.y * size.y))
			surface.set_normal(Vector3.UP)
			surface.add_vertex(Vector3.ZERO)
		previous = point
	var patch := MeshInstance3D.new()
	patch.name = node_name
	patch.position = Vector3(center.x, 0.0, center.y)
	patch.mesh = surface.commit()
	patch.material_override = _material("gravel")
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(patch)
	patch.owner = _root


func _build_perimeter() -> void:
	var concrete := _material("concrete_wall")
	var barrier := _material("concrete_barrier")
	var rusty := _material("metal_rusty")
	var corrugated := _material("corrugated_metal")
	_solid_box("WestWallNorth", Vector3(-12.8, 1.9, -5.0), Vector3(0.4, 3.8, 11.0), concrete)
	_solid_box("WestWallSouth", Vector3(-12.8, 1.5, 5.5), Vector3(0.4, 3.0, 11.0), concrete)
	_solid_box("WestDoorBeam", Vector3(-12.8, 3.4, 0.0), Vector3(0.4, 0.4, 3.2), rusty, 0.0, false)
	_solid_box("NorthWall", Vector3(-4.0, 1.7, -10.8), Vector3(17.6, 3.4, 0.4), concrete)
	_solid_box("NorthWallCorrugated", Vector3(-4.0, 1.7, -10.55), Vector3(9.0, 2.6, 0.06), corrugated, 0.0, false)
	_solid_box("NorthWallEast", Vector3(9.4, 1.2, -10.8), Vector3(6.8, 2.4, 0.4), concrete)
	_solid_box("SouthFence", Vector3(-5.0, 1.1, 10.8), Vector3(15.5, 2.2, 0.12), corrugated)
	_solid_box("SouthFencePostWest", Vector3(-12.7, 1.2, 10.8), Vector3(0.2, 2.4, 0.2), rusty)
	_solid_box("SouthFencePostEast", Vector3(2.7, 1.2, 10.8), Vector3(0.2, 2.4, 0.2), rusty)
	_solid_box("EastGatePost", Vector3(12.8, 1.5, 2.0), Vector3(0.25, 3.0, 0.25), barrier)
	_solid_box("EastGateBeam", Vector3(10.8, 2.9, 2.0), Vector3(4.2, 0.28, 0.28), rusty, 0.0, false)
	_prop("concrete_road_barrier", Vector3(11.0, 0, -6.5), deg_to_rad(96.0), 1.0,
		Vector3(1.55, 0.83, 0.64), Vector3(0, 0.42, 0))
	_prop("concrete_road_barrier", Vector3(9.8, 0, -1.0), deg_to_rad(58.0), 1.0,
		Vector3(1.55, 0.83, 0.64), Vector3(0, 0.42, 0))
	_prop("concrete_road_barrier", Vector3(11.4, 0, 6.0), deg_to_rad(112.0), 1.0,
		Vector3(1.55, 0.83, 0.64), Vector3(0, 0.42, 0))


func _build_container() -> void:
	var holder := Node3D.new()
	holder.name = "ShippingContainer"
	holder.position = Vector3(-7.0, 0, -7.2)
	holder.rotation.y = deg_to_rad(8.0)
	_root.add_child(holder)
	holder.owner = _root
	var painted := (_material("metal_painted") as StandardMaterial3D).duplicate() as StandardMaterial3D
	painted.albedo_color = Color(0.42, 0.55, 0.62)
	var rusty := _material("metal_rusty")
	_solid_box("Body", Vector3(0, 1.3, 0), Vector3(5.9, 2.6, 2.4), painted, 0.0, true, holder)
	_solid_box("Roof", Vector3(0, 2.66, 0), Vector3(6.0, 0.12, 2.5), rusty, 0.0, false, holder)
	_solid_box("Floor", Vector3(0, 0.03, 0), Vector3(6.0, 0.06, 2.5), rusty, 0.0, false, holder)
	for index in range(9):
		var x := -2.9 + index * 0.72
		_solid_box("RibWest%d" % index, Vector3(x, 1.3, -1.23), Vector3(0.1, 2.45, 0.06), rusty, 0.0, false, holder)
		_solid_box("RibEast%d" % index, Vector3(x, 1.3, 1.23), Vector3(0.1, 2.45, 0.06), rusty, 0.0, false, holder)
	_solid_box("DoorFrame", Vector3(2.9, 1.3, 0), Vector3(0.14, 2.45, 2.2), rusty, 0.0, false, holder)
	_solid_box("DoorBarTop", Vector3(3.0, 2.0, 0), Vector3(0.08, 0.08, 2.0), _material("metal"), 0.0, false, holder)
	_solid_box("DoorBarBottom", Vector3(3.0, 0.6, 0), Vector3(0.08, 0.08, 2.0), _material("metal"), 0.0, false, holder)


func _build_gantry() -> void:
	var rusty := _material("metal_rusty")
	var metal := _material("metal")
	_solid_box("GantryPostWest", Vector3(3.2, 2.7, -5.4), Vector3(0.32, 5.4, 0.32), rusty)
	_solid_box("GantryPostEast", Vector3(7.4, 2.7, -5.4), Vector3(0.32, 5.4, 0.32), rusty)
	_solid_box("GantryBeam", Vector3(5.3, 5.25, -5.4), Vector3(4.6, 0.36, 0.36), rusty, 0.0, false)
	_solid_box("GantryBrace", Vector3(5.3, 4.55, -5.4), Vector3(4.2, 0.14, 0.14), metal, 0.0, false)
	_solid_box("HoistChain", Vector3(5.3, 3.9, -5.4), Vector3(0.05, 2.2, 0.05), metal, 0.0, false)
	_solid_box("HoistHook", Vector3(5.3, 2.72, -5.4), Vector3(0.2, 0.3, 0.1), rusty, 0.0, false)


func _build_small_props() -> void:
	_prop("wooden_crate_01", Vector3(-9.6, 0, -2.4), 0.3, 1.0,
		Vector3(0.85, 0.4, 0.45), Vector3(0, 0.2, 0))
	_prop("wooden_crate_01", Vector3(-9.7, 0.38, -2.35), -0.4, 0.9,
		Vector3(0.8, 0.36, 0.4), Vector3(0, 0.18, 0))
	_prop("wooden_crate_01", Vector3(-10.8, 0, -1.2), 1.1, 1.0,
		Vector3(0.85, 0.4, 0.45), Vector3(0, 0.2, 0))
	_prop("wooden_military_crate", Vector3(-8.1, 0, -1.6), 1.2, 1.0,
		Vector3(1.24, 0.47, 0.52), Vector3(0, 0.24, 0))
	_prop("wooden_military_crate", Vector3(-8.2, 0.45, -1.55), 1.05, 0.95)
	_prop("Barrel_01", Vector3(-11.5, 0, 8.0), 0.4, 1.0,
		Vector3(0.56, 0.88, 0.56), Vector3(0, 0.44, 0))
	_prop("Barrel_01", Vector3(-10.7, 0, 8.7), 1.7, 1.0,
		Vector3(0.56, 0.88, 0.56), Vector3(0, 0.44, 0))
	_prop("Barrel_01", Vector3(-11.2, 0, 9.4), 2.9, 1.0,
		Vector3(0.56, 0.88, 0.56), Vector3(0, 0.44, 0))
	_prop("industrial_pastic_container", Vector3(-11.2, 0, -8.6), 0.7, 1.0)
	_prop("planter_box_02", Vector3(8.4, 0, 8.8), -0.4, 1.0,
		Vector3(1.25, 0.45, 0.47), Vector3(0, 0.22, 0))
	_prop("boulder_01", Vector3(10.2, 0, 9.0), 0.8, 0.9,
		Vector3(1.15, 0.9, 1.65), Vector3(0, 0.45, 0))
	_prop("rock_07", Vector3(11.3, 0, 6.8), 1.9, 3.0)
	_prop("rock_09", Vector3(-11.9, 0, 9.7), 0.5, 5.5)
	_prop("rock_07", Vector3(-5.4, 0, 9.9), 3.3, 2.2)
	_prop("rock_09", Vector3(4.2, 0, 10.0), 2.2, 4.5)
	_prop("rock_07", Vector3(8.0, 0, -9.6), 0.9, 2.4)


func _build_pipes_and_lamp() -> void:
	_prop("modular_industrial_pipes_01", Vector3(-7.6, 0, -10.1), 0.0, 1.0)
	_prop("modular_industrial_pipes_01", Vector3(6.2, 0, -10.0), PI, 0.9)
	_prop("street_lamp_01", Vector3(-11.0, 0, 2.4), -PI * 0.5, 1.0)
	var light := SpotLight3D.new()
	light.name = "LampLight"
	light.position = Vector3(-10.65, 3.6, 2.4)
	light.rotation_degrees = Vector3(-70, 0, 0)
	light.light_color = Color(1.0, 0.75, 0.45)
	light.light_energy = 2.6
	light.spot_range = 15.0
	light.spot_angle = 50.0
	light.shadow_enabled = true
	_root.add_child(light)
	light.owner = _root


func _build_vegetation() -> void:
	var grass_mesh := _merged_grass_mesh()
	if grass_mesh != null:
		var save_error := ResourceSaver.save(grass_mesh, GRASS_MESH_PATH)
		if save_error != OK:
			push_error("Cannot save grass clump: %s" % error_string(save_error))
		_scatter_grass(grass_mesh, Rect2(-12.0, 5.5, 22.0, 4.8), 300)
		_scatter_grass(grass_mesh, Rect2(-12.4, -10.0, 2.6, 19.0), 170)
		_scatter_grass(grass_mesh, Rect2(8.5, 2.0, 3.8, 8.0), 130)
		_scatter_grass(grass_mesh, Rect2(-4.0, -9.6, 8.0, 2.0), 80)
	_prop("fern_02", Vector3(-11.9, 0, -3.6), 0.2, 1.0)
	_prop("fern_02", Vector3(10.8, 0, 5.2), 1.8, 0.9)
	_prop("fern_02", Vector3(-4.0, 0, 10.2), 3.0, 0.8)
	_prop("shrub_01", Vector3(-8.0, 0, 9.9), 0.3, 0.9)
	_prop("shrub_01", Vector3(11.8, 0, -2.2), 2.1, 0.8)


func _merged_grass_mesh() -> ArrayMesh:
	var packed := _model("grass_medium_01")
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
		var point := Vector3(
			_random.randf_range(area.position.x, area.position.x + area.size.x),
			0.0,
			_random.randf_range(area.position.y, area.position.y + area.size.y))
		var yaw := _random.randf_range(0.0, TAU)
		var scale_factor := _random.randf_range(1.0, 2.2)
		multi_mesh.set_instance_transform(index,
			Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_factor), point))
	var instance := MultiMeshInstance3D.new()
	var index: int = int(_counts.get("grass", 0))
	_counts["grass"] = index + 1
	instance.name = "Grass%d" % index
	instance.multimesh = multi_mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(instance)
	instance.owner = _root


func _build_signage() -> void:
	_add_label("ZoneSign", Vector3(11.6, 2.5, 1.2), Vector3(0, -90, 0), "INDUSTRIAL\nDEMO  E0.2",
		Color(0.95, 0.82, 0.55), 0.011, 72)
	_add_label("BaySign", Vector3(-12.55, 2.6, 3.0), Vector3(0, 90, 0), "LOADING BAY 02",
		Color(0.85, 0.7, 0.4), 0.008, 64)
	_add_label("CautionSign", Vector3(-7.0, 2.2, -5.9), Vector3(0, 0, 0), "CAUTION",
		Color(0.9, 0.55, 0.2), 0.007, 56)
	var paint := MeshInstance3D.new()
	paint.name = "WarningPlate"
	var paint_mesh := BoxMesh.new()
	paint_mesh.size = Vector3(4.2, 0.02, 0.18)
	paint.mesh = paint_mesh
	paint.position = Vector3(-2.2, 0.05, -2.0)
	paint.rotation.y = deg_to_rad(8.0)
	var paint_material := StandardMaterial3D.new()
	paint_material.albedo_color = Color(0.72, 0.58, 0.12)
	paint_material.roughness = 0.8
	paint.material_override = paint_material
	_root.add_child(paint)
	paint.owner = _root


func _add_label(node_name: String, position: Vector3, rotation: Vector3, text: String,
		color: Color, pixel_size: float, font_size: int) -> void:
	var label := Label3D.new()
	label.name = node_name
	label.position = position
	label.rotation_degrees = rotation
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.pixel_size = pixel_size
	label.font_size = font_size
	label.text = text
	label.modulate = color
	label.shaded = true
	_root.add_child(label)
	label.owner = _root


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
	var actual_parent: Node3D = parent if parent != null else _root
	actual_parent.add_child(holder)
	holder.owner = _root
	if with_collision:
		(holder.get_child(0) as Node).owner = _root
	var mesh_instance := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	box_mesh.material = material
	mesh_instance.mesh = box_mesh
	holder.add_child(mesh_instance)
	mesh_instance.owner = _root
	return holder


func _prop(model_name: String, position: Vector3, rotation_y: float, scale_factor := 1.0,
		collision_size := Vector3.ZERO, collision_offset := Vector3.ZERO) -> Node3D:
	var packed := _model(model_name)
	if packed == null:
		push_error("Missing model %s" % model_name)
		return null
	var index: int = int(_counts.get(model_name, 0))
	_counts[model_name] = index + 1
	var holder := Node3D.new()
	holder.name = "%s%d" % [model_name.to_pascal_case(), index]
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


func _assign_owners(node: Node) -> void:
	for child: Node in node.get_children():
		if child.owner == null:
			child.owner = _root
		_assign_owners(child)
