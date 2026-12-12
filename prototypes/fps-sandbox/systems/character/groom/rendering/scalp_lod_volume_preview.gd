extends RefCounted
## Experimental complement for removed independent fibers. Parent the returned
## node under the same body-local transform as the original source curves.
## This does not reconstruct the exact removed subset, its directional optics,
## or its motion. The existing full-source texture remains unmodified.
const VOLUME_SHADER: Shader = preload("res://systems/character/groom/rendering/hair_lod_volume.gdshader")
const MAX_STEPS: int = 32
const MIN_STEPS: int = 8

static func build(volume: Dictionary, hair_color: Color, missing_fraction: float, steps: int = MAX_STEPS) -> Dictionary:
	if not _valid_volume(volume) or not _valid_fraction(missing_fraction) or steps<MIN_STEPS or steps>MAX_STEPS:
		return {}
	for channel: float in [hair_color.r,hair_color.g,hair_color.b,hair_color.a]:
		if not _valid_fraction(channel):
			return {}
	var size: Vector3 = volume.bounds_size
	var material := ShaderMaterial.new()
	material.shader = VOLUME_SHADER
	material.set_shader_parameter("density_volume",volume.texture)
	material.set_shader_parameter("volume_size",size)
	material.set_shader_parameter("density_decode",float(volume.density_scale))
	material.set_shader_parameter("density_cell_m",float(volume.cell_size_m))
	material.set_shader_parameter("pigment",Color(hair_color.r,hair_color.g,hair_color.b,1.0))
	material.set_shader_parameter("ray_steps",steps)
	var box := BoxMesh.new()
	box.size = size
	var node := MeshInstance3D.new()
	node.name = "ExperimentalHairLodVolume"
	node.mesh = box
	node.material_override = material
	node.position = Vector3(volume.bounds_min)+size*0.5
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var result: Dictionary = {"node":node,"material":material,"metrics":{
		"experimental":true,"max_steps":steps,"missing_fraction":missing_fraction,
		"resolution":volume.resolution,"source_density_scale":volume.density_scale,
		"source_cell_size_m":volume.cell_size_m,"body_bounds_min":volume.bounds_min,
		"body_bounds_size":size,"uses_full_source_density":true}}
	set_fraction(result,missing_fraction)
	return result

## Zero disables rasterization entirely; changing the fraction does not rebake.
static func set_fraction(result: Dictionary, fraction: float) -> bool:
	var node: Variant = result.get("node")
	var material: Variant = result.get("material")
	if not _valid_fraction(fraction) or not node is MeshInstance3D or not is_instance_valid(node) or not material is ShaderMaterial or material.shader!=VOLUME_SHADER or not result.get("metrics") is Dictionary:
		return false
	material.set_shader_parameter("missing_fraction",fraction)
	node.visible = fraction>0.0
	result.metrics["missing_fraction"] = fraction
	return true

static func _valid_fraction(fraction: float) -> bool:
	return is_finite(fraction) and fraction>=0.0 and fraction<=1.0

static func _valid_volume(volume: Dictionary) -> bool:
	var texture: Variant = volume.get("texture")
	var minimum: Variant = volume.get("bounds_min")
	var size: Variant = volume.get("bounds_size")
	var resolution: Variant = volume.get("resolution")
	var cell: Variant = volume.get("cell_size_m")
	var decode: Variant = volume.get("density_scale")
	if not texture is Texture3D or not minimum is Vector3 or not size is Vector3 or not resolution is Vector3i:
		return false
	if not minimum.is_finite() or not size.is_finite() or size.x<=0.0 or size.y<=0.0 or size.z<=0.0:
		return false
	if not (cell is float or cell is int) or not (decode is float or decode is int):
		return false
	if not is_finite(float(cell)) or not is_finite(float(decode)) or cell<=0.0 or decode<=0.0 or decode>4.0:
		return false
	if resolution.x<8 or resolution.x>64 or resolution.y!=resolution.x or resolution.z!=resolution.x:
		return false
	if texture.get_width()!=resolution.x or texture.get_height()!=resolution.y or texture.get_depth()!=resolution.z:
		return false
	var expected: Vector3 = Vector3(resolution)*float(cell)
	return size.is_equal_approx(expected)
