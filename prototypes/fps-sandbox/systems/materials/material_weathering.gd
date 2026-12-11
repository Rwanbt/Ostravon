class_name MaterialWeathering
extends RefCounted
## Opt-in context for original masonry on supported UV shader variants.
## The caller authors ground and runoff positions in world metres.

static func apply(material: ShaderMaterial, id: StringName, amounts: Vector4,
		ground_y: float, source: Vector3, damp_height: float = 0.65,
		width: float = 0.24, length_m: float = 1.4) -> bool:
	if material == null or id not in [&"brick_red", &"cobble_stone", &"plaster_aged"]:
		return false
	if material.shader not in [MaterialVisuals.MACRO_SHADER, MaterialVisuals.PARALLAX_SHADER,
			MaterialVisuals.STOCHASTIC_SHADER]:
		return false
	if not amounts.is_finite() or not source.is_finite() or not is_finite(ground_y) \
			or not is_finite(damp_height) or not is_finite(width) or not is_finite(length_m):
		return false
	if damp_height < 0.1 or damp_height > 3.0 or width < 0.05 or width > 2.0 \
			or length_m < 0.1 or length_m > 8.0:
		return false
	for i in 4:
		if amounts[i] < 0.0 or amounts[i] > 1.0:
			return false
	material.set_shader_parameter("context_amounts", amounts)
	material.set_shader_parameter("context_ground_y", ground_y)
	material.set_shader_parameter("context_runoff_source", source)
	material.set_shader_parameter("context_damp_height_m", damp_height)
	material.set_shader_parameter("context_runoff_width_m", width)
	material.set_shader_parameter("context_runoff_length_m", length_m)
	return true
