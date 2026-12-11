class_name MaterialTerrainReference
extends RefCounted
## Original, unqualified visual-only terrain fixture. One unit = one metre.
## Paint RGBA = soil, rock, sand, grass; sum is coverage, remainder automatic.

const TERRAIN_SHADER: Shader = preload("res://systems/materials/terrain/terrain_reference.gdshader")
const TEXTURED_SHADER: Shader = preload("res://systems/materials/terrain/terrain_textured.gdshader")
const TERRAIN_LAYERS: Array[StringName] = [&"soil_dry", &"rock_natural", &"sand_dry", &"grass_ground"]
const LAYER_NAMES: Array[String] = ["soil", "rock", "sand", "grass"]
const MAP_NAMES: Array[String] = ["albedo", "normal", "orm"]
const CHUNK_SIZE: int = 8
const SUBDIVISIONS: int = 32
const SLOPE_RANGE := Vector2(0.06, 0.32)
const SAND_RANGE := Vector2(-0.65, 0.55)
const GRASS_RANGE := Vector2(-0.2, 1.15)


static func create_material(wetness: float = 0.0, macro_strength: float = 0.14) -> ShaderMaterial:
	if not _valid_amount(wetness) or not _valid_amount(macro_strength):
		return null
	return _create_shader_material(TERRAIN_SHADER, wetness, macro_strength)


static func _create_shader_material(shader: Shader, wetness: float, macro_strength: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("slope_range", SLOPE_RANGE)
	material.set_shader_parameter("sand_range", SAND_RANGE)
	material.set_shader_parameter("grass_range", GRASS_RANGE)
	material.set_shader_parameter("wetness", wetness)
	material.set_shader_parameter("macro_strength", macro_strength)
	return material


## Fails closed until every original map is available as an imported resource.
static func create_textured_material(wetness: float = 0.0, macro_strength: float = 0.14) -> ShaderMaterial:
	if not _valid_amount(wetness) or not _valid_amount(macro_strength):
		return null
	var catalog := MaterialCatalog.new()
	if catalog.load_catalog() != OK:
		return null
	var material: ShaderMaterial = _create_shader_material(TEXTURED_SHADER, wetness, macro_strength)
	var tile_scales := Vector4.ZERO
	var normal_strengths := Vector4.ZERO
	var roughness_factors := Vector4.ZERO
	var metallic_factors := Vector4.ZERO
	for layer: int in range(TERRAIN_LAYERS.size()):
		var id: StringName = TERRAIN_LAYERS[layer]
		var master: ORMMaterial3D = _load_original_layer(catalog, id)
		if master == null:
			return null
		var prefix: String = LAYER_NAMES[layer]
		material.set_shader_parameter(prefix + "_albedo", master.albedo_texture)
		material.set_shader_parameter(prefix + "_normal", master.normal_texture)
		material.set_shader_parameter(prefix + "_orm", master.orm_texture)
		material.set_shader_parameter(prefix + "_tint", master.albedo_color)
		tile_scales[layer] = 1.0 / float(catalog.entry(id)["tile_meters"])
		normal_strengths[layer] = master.normal_scale
		roughness_factors[layer] = master.roughness
		metallic_factors[layer] = master.metallic
	material.set_shader_parameter("tile_scales", tile_scales)
	material.set_shader_parameter("normal_strengths", normal_strengths)
	material.set_shader_parameter("roughness_factors", roughness_factors)
	material.set_shader_parameter("metallic_factors", metallic_factors)
	return material


static func _load_original_layer(catalog: MaterialCatalog, id: StringName) -> ORMMaterial3D:
	var entry: Dictionary = catalog.entry(id)
	if entry.get("visual_kind") != "original" or entry.get("family") != "terrain":
		return null
	var prefix: String = (MaterialVisuals.LIBRARY % id).get_base_dir() + "/"
	# Preflight avoids loading an incomplete .tres while original maps are staged.
	for map_name: String in MAP_NAMES:
		if not ResourceLoader.exists(prefix + map_name + ".png", "Texture2D"):
			return null
	var master := MaterialVisuals.load_master(catalog, id) as ORMMaterial3D
	if master == null or master.resource_path != prefix + "material.tres" \
			or not master.normal_enabled or not master.ao_enabled:
		return null
	var textures: Array[Texture2D] = [master.albedo_texture, master.normal_texture, master.orm_texture]
	for index: int in range(textures.size()):
		var texture: Texture2D = textures[index]
		if texture == null or texture.resource_path != prefix + MAP_NAMES[index] + ".png" \
				or texture.get_size() != textures[0].get_size() or texture.get_width() <= 0 or texture.get_height() <= 0:
			return null
	if not is_finite(master.normal_scale) or master.normal_scale < 0.0 or master.normal_scale > 2.0:
		return null
	if not _valid_amount(master.roughness) or not _valid_amount(master.metallic):
		return null
	return master


static func set_wetness(material: ShaderMaterial, wetness: float) -> bool:
	if not _is_terrain_material(material) or not _valid_amount(wetness):
		return false
	material.set_shader_parameter("wetness", wetness)
	return true


static func set_macro_strength(material: ShaderMaterial, strength: float) -> bool:
	if not _is_terrain_material(material) or not _valid_amount(strength):
		return false
	material.set_shader_parameter("macro_strength", strength)
	return true


static func _is_terrain_material(material: ShaderMaterial) -> bool:
	return material != null and material.shader in [TERRAIN_SHADER, TEXTURED_SHADER]


static func _valid_amount(amount: float) -> bool:
	return is_finite(amount) and amount >= 0.0 and amount <= 1.0


## CPU reference for the shader equation. Zero is the invalid-input sentinel.
static func weights(world_position: Vector3, world_normal: Vector3, paint: Vector4) -> Vector4:
	if not world_position.is_finite() or not world_normal.is_finite() or not paint.is_finite():
		return Vector4.ZERO
	var normal_length: float = world_normal.length()
	if not is_finite(normal_length) or normal_length < 0.00001:
		return Vector4.ZERO
	for channel: int in range(4):
		if paint[channel] < 0.0 or paint[channel] > 1.0:
			return Vector4.ZERO
	var slope: float = 1.0 - clampf(world_normal.y / normal_length, 0.0, 1.0)
	var rock: float = smoothstep(SLOPE_RANGE.x, SLOPE_RANGE.y, slope)
	var sand: float = (1.0 - smoothstep(SAND_RANGE.x, SAND_RANGE.y, world_position.y)) * (1.0 - rock)
	var grass: float = smoothstep(GRASS_RANGE.x, GRASS_RANGE.y, world_position.y) * (1.0 - rock - sand)
	var automatic := Vector4(1.0 - rock - sand - grass, rock, sand, grass)
	var coverage: float = paint.dot(Vector4.ONE)
	return automatic * (1.0 - minf(coverage, 1.0)) + paint / maxf(coverage, 1.0)


static func build(wetness: float = 0.0, macro_strength: float = 0.14) -> Node3D:
	return _build_fixture(create_material(wetness, macro_strength))


static func build_textured(wetness: float = 0.0, macro_strength: float = 0.14) -> Node3D:
	return _build_fixture(create_textured_material(wetness, macro_strength))


static func _build_fixture(material: ShaderMaterial) -> Node3D:
	if material == null:
		return null
	var terrain := Node3D.new()
	terrain.name = "MaterialTerrainReference"
	terrain.set_meta(&"visual_only", true)
	for chunk_z: int in range(-1, 1):
		for chunk_x: int in range(-1, 1):
			terrain.add_child(_build_chunk(Vector2i(chunk_x, chunk_z) * CHUNK_SIZE, material))
	return terrain


static func height_at(world_xz: Vector2) -> float:
	return 1.35 * sin(0.65 * world_xz.x) + 0.75 * cos(0.5 * world_xz.y) \
		+ 0.38 * sin(0.65 * world_xz.x + 0.7 * world_xz.y) + 0.08 * world_xz.x


static func normal_at(world_xz: Vector2) -> Vector3:
	var diagonal: float = cos(0.65 * world_xz.x + 0.7 * world_xz.y)
	var dx: float = 1.35 * 0.65 * cos(0.65 * world_xz.x) + 0.38 * 0.65 * diagonal + 0.08
	var dz: float = -0.75 * 0.5 * sin(0.5 * world_xz.y) + 0.38 * 0.7 * diagonal
	return Vector3(-dx, 1.0, -dz).normalized()


static func paint_at(world_xz: Vector2) -> Vector4:
	# A soil trail crosses both axes; independent rock/sand/grass test patches.
	var trail_distance: float = absf(world_xz.y - 0.42 * world_xz.x - 0.7 * sin(world_xz.x * 0.55))
	var soil: float = 1.0 - smoothstep(0.38, 0.95, trail_distance)
	var rock: float = 0.7 * (1.0 - smoothstep(0.5, 2.4, world_xz.distance_to(Vector2(-3.0, 3.0))))
	var sand: float = 0.8 * (1.0 - smoothstep(0.5, 2.0, world_xz.distance_to(Vector2(3.0, -3.0))))
	var grass: float = 0.75 * (1.0 - smoothstep(0.5, 2.2, world_xz.distance_to(Vector2(3.0, 3.0))))
	return Vector4(soil, rock * (1.0 - soil), sand * (1.0 - soil), grass * (1.0 - soil))


static func _build_chunk(origin: Vector2i, material: ShaderMaterial) -> MeshInstance3D:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var stride: int = SUBDIVISIONS + 1
	for z: int in range(stride):
		for x: int in range(stride):
			var local_xz := Vector2(x, z) * (float(CHUNK_SIZE) / SUBDIVISIONS)
			var world_xz := Vector2(origin) + local_xz
			vertices.append(Vector3(local_xz.x, height_at(world_xz), local_xz.y))
			normals.append(normal_at(world_xz))
			var paint: Vector4 = paint_at(world_xz)
			colors.append(Color(paint.x, paint.y, paint.z, paint.w))
			if x < SUBDIVISIONS and z < SUBDIVISIONS:
				var a: int = z * stride + x
				# Godot's clockwise winding is front-facing from above.
				indices.append_array(PackedInt32Array([a, a + 1, a + stride, a + 1, a + stride + 1, a + stride]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.name = "Chunk_%d_%d" % [origin.x, origin.y]
	instance.mesh = mesh
	instance.material_override = material
	instance.position = Vector3(origin.x, 0.0, origin.y)
	return instance
