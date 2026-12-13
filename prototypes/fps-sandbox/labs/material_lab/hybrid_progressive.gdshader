shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://systems/materials/surface_variation_common.gdshaderinc"
#include "res://systems/materials/context_weathering.gdshaderinc"
#include "res://systems/materials/structured_grid.gdshaderinc"

// Editor experiment: common shading at every LOD; residual POM is approximate.
// Depth 0 = top, 1 = bottom. UV is continuous across repeated tiles.
// The adapter supplies the physical depth divided by the effective tile size.
uniform sampler2D depth_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float relief_uv : hint_range(0.0, 0.125) = 0.01;
uniform int max_steps : hint_range(8, 32) = 24;
uniform float fade_start_m : hint_range(1.0, 20.0) = 6.0;
uniform float fade_end_m : hint_range(2.0, 40.0) = 12.0;

uniform vec3 detail_camera_world;
uniform float morph_near_m = 1.4;
uniform float morph_far_m = 2.2;
uniform float geometry_gain = 1.0;
varying float geometry_weight;

void vertex() {
	// Evaluate at the undeformed top plane, not at the current depth.
	// The explicit camera also stays identical in shadow passes.
	vec3 top = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	geometry_weight = geometry_gain * (1.0 - smoothstep(morph_near_m, morph_far_m, distance(top, detail_camera_world)));
	VERTEX.y *= geometry_weight;
	surface_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 trace_relief(vec2 uv, vec2 dx, vec2 dy, vec3 view_tangent, float distance_m, float residual) {
	float angle = view_tangent.z;
	float fade = smoothstep(0.12, 0.28, angle)
		* (1.0 - smoothstep(fade_start_m, fade_end_m, distance_m));
	// Skip detail when a pixel covers a large fraction of a tile.
	fade *= (1.0 - smoothstep(0.012, 0.04, max(length(dx), length(dy)))) * residual;
	if (fade <= 0.0001 || relief_uv <= 0.000001) {
		return uv;
	}
	vec2 ray = view_tangent.xy / max(angle, 0.12) * relief_uv * fade;
	// Clamp only the extreme ray displacement, not the texture coordinates.
	float ray_length = length(ray);
	if (ray_length <= 0.000001) {
		return uv;
	}
	ray *= min(1.0, 0.12 / ray_length);
	int layers = int(mix(float(max_steps), 8.0, clamp(angle, 0.0, 1.0)) + 0.5);
	float step_depth = 1.0 / float(layers);
	vec2 step_uv = ray * step_depth;
	vec2 current_uv = uv;
	float layer = 0.0;
	float error = textureGrad(depth_map, current_uv, dx, dy).r;
	vec2 previous_uv = current_uv;
	float previous_error = error;
	for (int i = 0; i < 32; i++) {
		if (i >= layers || error <= 0.0) {
			break;
		}
		previous_uv = current_uv;
		previous_error = error;
		current_uv -= step_uv;
		layer += step_depth;
		error = textureGrad(depth_map, current_uv, dx, dy).r - layer;
	}
	// Linear refinement across the last bracket; finite even at depth zero.
	float weight = clamp(previous_error / max(previous_error - error, 0.000001), 0.0, 1.0);
	return mix(previous_uv, current_uv, weight);
}

void fragment() {
	vec2 base_uv = UV * tile_scale;
	vec2 dx = dFdx(base_uv);
	vec2 dy = dFdy(base_uv);
	// Godot tangent frame: texture V is opposite its BINORMAL convention.
	vec3 view_tangent = normalize(vec3(dot(VIEW, TANGENT), -dot(VIEW, BINORMAL), dot(VIEW, NORMAL)));
	vec2 uv = trace_relief(base_uv, dx, dy, view_tangent, length(VERTEX), 1.0 - clamp(geometry_weight, 0.0, 1.0));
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
