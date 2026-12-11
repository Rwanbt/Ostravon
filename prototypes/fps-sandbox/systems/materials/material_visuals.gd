class_name MaterialVisuals
extends RefCounted
## Client-only adapter. Logical catalog and gameplay never depend on this class.

const REFERENCE_LIBRARY := "res://assets/materials/references/%s/material.tres"
const LIBRARY := "res://assets/materials/library/%s/material.tres"
const PARALLAX_SHADER := preload("res://systems/materials/structured_parallax.gdshader")
const MACRO_SHADER := preload("res://systems/materials/structured_macro.gdshader")
const STOCHASTIC_SHADER := preload("res://systems/materials/organic_stochastic.gdshader")
const WET_SHADER := preload("res://systems/materials/wet_surface.gdshader")


static func load_master(catalog: MaterialCatalog, id: StringName) -> BaseMaterial3D:
	if not catalog.has(id) or catalog.entry(id).get("visual_kind") not in ["original", "native"]:
		return null
	var path := LIBRARY % id
	if not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path, "BaseMaterial3D") as BaseMaterial3D


static func load_reference(catalog: MaterialCatalog, id: StringName) -> BaseMaterial3D:
	# Explicit lab-only opt-in. The reference library is excluded from all exports.
	if not catalog.has(id):
		return null
	var path := REFERENCE_LIBRARY % id
	if not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path, "BaseMaterial3D") as BaseMaterial3D


static func variant(master: BaseMaterial3D, tile_factor: float, normal_strength: float,
		tint: Color = Color.WHITE) -> BaseMaterial3D:
	if master == null or not is_finite(tile_factor) or not is_finite(normal_strength):
		return null
	if tile_factor <= 0.0 or normal_strength < 0.0:
		return null
	var result := master.duplicate() as BaseMaterial3D
	result.uv1_scale *= tile_factor
	result.normal_scale = normal_strength
	result.albedo_color *= tint
	return result


static func wet_variant(master: ORMMaterial3D, wetness: float) -> ShaderMaterial:
	if master == null or not is_finite(wetness) or master.albedo_texture == null \
			or master.orm_texture == null or master.normal_texture == null:
		return null
	var result := ShaderMaterial.new()
	result.shader = WET_SHADER
	result.set_shader_parameter("base_color_map", master.albedo_texture)
	result.set_shader_parameter("normal_map", master.normal_texture)
	result.set_shader_parameter("orm_map", master.orm_texture)
	result.set_shader_parameter("tile_scale", master.uv1_scale.x)
	result.set_shader_parameter("normal_strength", master.normal_scale)
	result.set_shader_parameter("wetness", clampf(wetness, 0.0, 1.0))
	return result


static func variation(catalog: MaterialCatalog, id: StringName, master: ORMMaterial3D,
		mode: int, wetness: float, macro_strength: float = 0.14,
		stone_strength: float = 0.10) -> ShaderMaterial:
	# 1 = macro-only, 2 = stochastic. Both require metric UVs, not triplanar.
	if not catalog.has(id) or master == null or master.uv1_triplanar or not is_finite(macro_strength) \
			or not is_finite(stone_strength):
		return null
	var entry := catalog.entry(id)
	if entry.get("visual_kind") != "original" or mode not in [1, 2]:
		return null
	if mode == 2 and entry.get("pattern") != "organic":
		return null
	if master.resource_path.begins_with("res://assets/materials/references/"):
		return null
	var prefix := "res://assets/materials/library/%s/" % id
	for texture: Texture2D in [master.albedo_texture, master.normal_texture, master.orm_texture]:
		if texture == null or not texture.resource_path.begins_with(prefix):
			return null
	var result := wet_variant(master, wetness)
	if result == null:
		return null
	# Assign before uniforms: switching shader on an existing material discards
	# parameters that are not in its active shader.
	result.shader = MACRO_SHADER if mode == 1 else STOCHASTIC_SHADER
	result.set_shader_parameter("base_color_map", master.albedo_texture)
	result.set_shader_parameter("normal_map", master.normal_texture)
	result.set_shader_parameter("orm_map", master.orm_texture)
	result.set_shader_parameter("tile_scale", master.uv1_scale.x)
	result.set_shader_parameter("normal_strength", master.normal_scale)
	result.set_shader_parameter("wetness", clampf(wetness, 0.0, 1.0))
	result.set_shader_parameter("macro_strength", clampf(macro_strength, 0.0, 0.35))
	if mode == 1:
		# The recipe ID identifies the grid contract; never enable this for an
		# arbitrary scanned/organic or structured material with another layout.
		var structured_paving: bool = entry.get("recipe") == "cobble_v2"
		result.set_shader_parameter("stone_variation_strength",
			clampf(stone_strength, 0.0, 0.2) if structured_paving else 0.0)
		if structured_paving:
			result.set_shader_parameter("stone_grid", Vector2(10, 10))
			result.set_shader_parameter("stone_phase_cells", Vector2(0.25, 0.5))
	result.set_shader_parameter("tint", master.albedo_color)
	result.set_shader_parameter("ao_enabled", master.ao_enabled)
	return result


static func parallax(catalog: MaterialCatalog, id: StringName, master: ORMMaterial3D,
		repeat_factor: float, relief_strength: float, layers: int, wetness: float,
		macro_strength: float = 0.14, stone_strength: float = 0.10) -> ShaderMaterial:
	# repeat_factor is the artistic density multiplier, NOT normalized mesh extent.
	# Metric UVs are a caller contract; arbitrary sphere/triplanar UVs are unsupported.
	var entry := catalog.entry(id)
	if entry.get("pattern") != "structured" or entry.get("visual_kind") != "original":
		return null
	if not is_finite(repeat_factor) or repeat_factor < 0.25 or repeat_factor > 4.0 \
			or not is_finite(relief_strength) or relief_strength < 0.0 or relief_strength > 1.5 \
			or layers < 8 or layers > 32:
		return null
	# This shader is isotropic and assumes zero UV offset; do not silently
	# reinterpret authored transforms or accept swapped maps.
	if master == null or master.uv1_triplanar or not master.uv1_scale.is_finite() \
			or master.uv1_scale.x <= 0.0 or not is_equal_approx(master.uv1_scale.x, master.uv1_scale.y) \
			or not master.uv1_offset.is_zero_approx():
		return null
	var root_path := "res://assets/materials/library/%s/" % id
	if master.albedo_texture == null or master.normal_texture == null or master.orm_texture == null \
			or master.albedo_texture.resource_path != root_path + "albedo.png" \
			or master.normal_texture.resource_path != root_path + "normal.png" \
			or master.orm_texture.resource_path != root_path + "orm.png":
		return null
	var depth_path := "res://assets/materials/library/%s/depth.png" % id
	if not ResourceLoader.exists(depth_path):
		return null
	var depth := ResourceLoader.load(depth_path, "Texture2D") as Texture2D
	if depth == null:
		return null
	var result := variation(catalog, id, master, 1, wetness, macro_strength, stone_strength)
	if result == null:
		return null
	if depth.get_size() != master.albedo_texture.get_size():
		return null
	var parameters := {}
	for name: StringName in [&"base_color_map", &"normal_map", &"orm_map", &"tile_scale",
		&"normal_strength", &"wetness", &"macro_strength", &"tint", &"ao_enabled",
		&"stone_variation_strength"]:
		parameters[name] = result.get_shader_parameter(name)
	if entry.get("recipe") == "cobble_v2":
		parameters[&"stone_grid"] = Vector2(10, 10)
		parameters[&"stone_phase_cells"] = Vector2(0.25, 0.5)
	result.shader = PARALLAX_SHADER
	for name: StringName in parameters:
		result.set_shader_parameter(name, parameters[name])
	result.set_shader_parameter("depth_map", depth)
	result.set_shader_parameter("relief_uv", minf(float(entry["relief_m"]) * relief_strength
		* repeat_factor / float(entry["tile_meters"]), 0.125))
	result.set_shader_parameter("max_steps", layers)
	return result
