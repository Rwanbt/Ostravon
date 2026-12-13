shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://systems/materials/surface_variation_common.gdshaderinc"
#include "res://systems/materials/context_weathering.gdshaderinc"

// Original triangular lattice blend, translation only. Each lattice vertex
// has one deterministic offset shared by every map. No rotation of tangent axes.
uniform float stochastic_cells_per_tile : hint_range(0.5, 4.0) = 1.0;

vec2 cell_offset(vec2 id) {
	return vec2(variation_hash(vec3(id, 17.0)), variation_hash(vec3(id, 83.0)));
}

void vertex() {
	surface_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV * tile_scale;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	// Equilateral grid converted to lattice coordinates. Barycentric weights
	// are continuous on triangle boundaries; zero-weight neighbours disappear.
	vec2 p = vec2(uv.x - uv.y * 0.577350269, uv.y * 1.154700538) * stochastic_cells_per_tile;
	vec2 id = floor(p);
	vec2 f = fract(p);
	vec2 a = id;
	vec2 b = id + vec2(1.0, 0.0);
	vec2 c = id + vec2(0.0, 1.0);
	vec3 weights = vec3(1.0 - f.x - f.y, f.x, f.y);
	if (f.x + f.y > 1.0) {
		a = id + vec2(1.0, 1.0);
		weights = vec3(f.x + f.y - 1.0, 1.0 - f.y, 1.0 - f.x);
	}
	weights = max(weights, vec3(0.0));
	weights = weights * weights;
	weights /= max(dot(weights, vec3(1.0)), 0.0001);
	vec2 ua = uv + cell_offset(a);
	vec2 ub = uv + cell_offset(b);
	vec2 uc = uv + cell_offset(c);
	// Gradients computed before floor/hash and reused in all texture fetches.
	vec3 color = textureGrad(base_color_map, ua, dx, dy).rgb * weights.x
		+ textureGrad(base_color_map, ub, dx, dy).rgb * weights.y
		+ textureGrad(base_color_map, uc, dx, dy).rgb * weights.z;
	vec3 orm = textureGrad(orm_map, ua, dx, dy).rgb * weights.x
		+ textureGrad(orm_map, ub, dx, dy).rgb * weights.y
		+ textureGrad(orm_map, uc, dx, dy).rgb * weights.z;
	vec3 na = decode_tangent_normal(textureGrad(normal_map, ua, dx, dy).rg);
	vec3 nb = decode_tangent_normal(textureGrad(normal_map, ub, dx, dy).rg);
	vec3 nc = decode_tangent_normal(textureGrad(normal_map, uc, dx, dy).rg);
	vec3 normal = normalize(na * weights.x + nb * weights.y + nc * weights.z);
	color *= macro_factor(surface_world_position);
	float effective_wet = contextual_surface(surface_world_position, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), color, orm);
	ALBEDO = color * tint.rgb * mix(1.0, 0.62, effective_wet * (1.0 - orm.b));
	ROUGHNESS = mix(orm.g, min(orm.g, max(0.08, orm.g * 0.38)), effective_wet);
	METALLIC = orm.b;
	AO = ao_enabled ? orm.r : 1.0;
	NORMAL_MAP = normal * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = normal_strength;
}
