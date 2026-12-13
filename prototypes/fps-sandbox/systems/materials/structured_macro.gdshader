shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://systems/materials/surface_variation_common.gdshaderinc"
#include "res://systems/materials/context_weathering.gdshaderinc"

#include "res://systems/materials/structured_grid.gdshaderinc"

// UV supplied in metres, or normalized UV multiplied by mesh size in the adapter.
// Never perturb UVs: preserve brick/cobble joints and directional grain.
void vertex() {
	surface_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV * tile_scale;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	vec3 orm = textureGrad(orm_map, uv, dx, dy).rgb;
	vec3 color = textureGrad(base_color_map, uv, dx, dy).rgb * macro_factor(surface_world_position);
	if (stone_variation_strength > 0.0) {
		color *= stone_variation_with_gradient(uv, dx, dy);
	}
	float effective_wet = contextual_surface(surface_world_position, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), color, orm);
	ALBEDO = color * tint.rgb * mix(1.0, 0.62, effective_wet * (1.0 - orm.b));
	ROUGHNESS = mix(orm.g, min(orm.g, max(0.08, orm.g * 0.38)), effective_wet);
	METALLIC = orm.b;
	AO = ao_enabled ? orm.r : 1.0;
	NORMAL_MAP = decode_tangent_normal(textureGrad(normal_map, uv, dx, dy).rg) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = normal_strength;
}
