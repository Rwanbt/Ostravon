// Shared lighting-independent material operations; no gameplay dependency.
uniform sampler2D base_color_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_scale : hint_range(0.01, 100.0) = 1.0;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform bool ao_enabled = true;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float macro_strength : hint_range(0.0, 0.35) = 0.14;
uniform float macro_size_m : hint_range(0.5, 50.0) = 8.0;
varying vec3 surface_world_position;

float variation_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float variation_noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(variation_hash(cell), variation_hash(cell + vec3(1,0,0)), f.x);
	float b = mix(variation_hash(cell + vec3(0,1,0)), variation_hash(cell + vec3(1,1,0)), f.x);
	float c = mix(variation_hash(cell + vec3(0,0,1)), variation_hash(cell + vec3(1,0,1)), f.x);
	float d = mix(variation_hash(cell + vec3(0,1,1)), variation_hash(cell + vec3(1,1,1)), f.x);
	return mix(mix(a,b,f.y), mix(c,d,f.y), f.z);
}

float macro_factor(vec3 position) {
	return 1.0 + macro_strength * (2.0 * variation_noise(position / macro_size_m) - 1.0);
}

vec3 decode_tangent_normal(vec2 rg) {
	vec2 xy = rg * 2.0 - 1.0;
	return normalize(vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0001))));
}

vec3 apply_wet_color(vec3 color, float metal) {
	return color * tint.rgb * mix(1.0, 0.62, wetness * (1.0 - metal));
}

float apply_wet_roughness(float roughness) {
	return mix(roughness, min(roughness, max(0.08, roughness * 0.38)), wetness);
}
