shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://systems/materials/surface_variation_common.gdshaderinc"
#include "res://systems/materials/context_weathering.gdshaderinc"

uniform sampler2D geometry_mask : filter_linear_mipmap, repeat_disable;
uniform sampler2D substrate_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D substrate_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D substrate_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float substrate_scale = 0.625;
uniform float wear_strength : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	surface_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV * tile_scale;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	vec2 brick_uv = UV * substrate_scale;
	vec2 brick_dx = dFdx(brick_uv);
	vec2 brick_dy = dFdy(brick_uv);
	vec3 color = textureGrad(base_color_map, uv, dx, dy).rgb;
	vec3 orm = textureGrad(orm_map, uv, dx, dy).rgb;
	vec3 n = decode_tangent_normal(textureGrad(normal_map, uv, dx, dy).rg);
	if (wear_strength > 0.0) {
		float authored_edge = texture(geometry_mask, UV2).r;
		float noise = variation_noise(surface_world_position * 24.0);
		float exposed = smoothstep(0.18, 0.72, authored_edge * wear_strength * mix(0.65, 1.25, noise));
		if (exposed > 0.0) {
			color = mix(color, textureGrad(substrate_albedo, brick_uv, brick_dx, brick_dy).rgb, exposed);
			orm = mix(orm, textureGrad(substrate_orm, brick_uv, brick_dx, brick_dy).rgb, exposed);
			n = normalize(mix(n, decode_tangent_normal(textureGrad(substrate_normal, brick_uv, brick_dx, brick_dy).rg), exposed));
		}
	}
	color *= macro_factor(surface_world_position);
	float effective_wet = contextual_surface(surface_world_position, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), color, orm);
	ALBEDO = color * tint.rgb * mix(1.0, 0.62, effective_wet * (1.0 - orm.b));
	ROUGHNESS = mix(orm.g, min(orm.g, max(0.08, orm.g * 0.38)), effective_wet);
	METALLIC = orm.b;
	AO = ao_enabled ? orm.r : 1.0;
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = normal_strength;
}
