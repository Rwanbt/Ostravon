shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Ground blend for the industrial showcase: concrete and asphalt broken up by
// macro noise, dirt accumulation and wet patches. Triplanar sampling keeps the
// detail stable on the displaced, non-UV ground mesh.

uniform sampler2D albedo_concrete : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_concrete : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_concrete : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D albedo_asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_asphalt : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_asphalt : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D albedo_dirt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float texture_scale = 0.28;
uniform float concrete_ratio = 0.55;
uniform float macro_scale = 0.06;
uniform float detail_scale = 0.55;
uniform float dirt_amount = 0.45;
uniform float puddle_amount = 0.35;
uniform float normal_strength = 1.1;
uniform float albedo_gain = 1.45;

varying vec3 world_position;
varying vec3 world_normal;
varying float local_height;

float hash(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 fraction = fract(point);
	vec2 smooth_fraction = fraction * fraction * (3.0 - 2.0 * fraction);
	float bottom = mix(hash(cell), hash(cell + vec2(1.0, 0.0)), smooth_fraction.x);
	float top = mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), smooth_fraction.x);
	return mix(bottom, top, smooth_fraction.y);
}

float fbm(vec2 point) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int octave = 0; octave < 4; octave++) {
		value += amplitude * value_noise(point);
		point *= 2.0;
		amplitude *= 0.5;
	}
	return value;
}

vec3 triplanar_weights(vec3 normal) {
	vec3 weights = pow(abs(normal), vec3(4.0));
	return weights / max(weights.x + weights.y + weights.z, 0.0001);
}

vec4 triplanar(sampler2D texture_sampler, vec3 position, vec3 weights, float scale) {
	vec4 x_projection = texture(texture_sampler, position.zy * scale);
	vec4 y_projection = texture(texture_sampler, position.xz * scale);
	vec4 z_projection = texture(texture_sampler, position.xy * scale);
	return x_projection * weights.x + y_projection * weights.y + z_projection * weights.z;
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	local_height = VERTEX.y;
}

void fragment() {
	vec3 weights = triplanar_weights(world_normal);
	float macro = fbm(world_position.xz * macro_scale);
	float detail = fbm(world_position.xz * detail_scale);
	float concrete_mix = smoothstep(0.5 - concrete_ratio * 0.5, 0.5 + concrete_ratio * 0.5, macro);

	vec3 concrete_albedo = triplanar(albedo_concrete, world_position, weights, texture_scale).rgb;
	vec3 asphalt_albedo = triplanar(albedo_asphalt, world_position, weights, texture_scale).rgb;
	vec3 albedo = mix(asphalt_albedo, concrete_albedo, concrete_mix);
	float roughness = mix(
		triplanar(roughness_asphalt, world_position, weights, texture_scale).r,
		triplanar(roughness_concrete, world_position, weights, texture_scale).r,
		concrete_mix);
	vec3 normal_sample = mix(
		triplanar(normal_asphalt, world_position, weights, texture_scale).rgb,
		triplanar(normal_concrete, world_position, weights, texture_scale).rgb,
		concrete_mix);

	float dirt_mask = smoothstep(0.55, 0.8, detail) * dirt_amount;
	vec3 dirt_albedo = triplanar(albedo_dirt, world_position, weights, texture_scale * 0.8).rgb;
	albedo = mix(albedo, dirt_albedo, dirt_mask);
	roughness = mix(roughness, 0.95, dirt_mask);

	float low_ground = smoothstep(0.03, -0.03, local_height);
	float puddle = smoothstep(0.62, 0.72, fbm(world_position.xz * 0.17)) * puddle_amount * low_ground;
	albedo = mix(albedo, albedo * 0.35, puddle) * albedo_gain;
	roughness = mix(roughness, 0.03, puddle);

	ALBEDO = albedo;
	ROUGHNESS = clamp(roughness, 0.0, 1.0);
	METALLIC = puddle * 0.5;
	vec2 normal_xy = (normal_sample.xy * 2.0 - 1.0) * normal_strength;
	vec3 perturbed_world_normal = normalize(world_normal + vec3(normal_xy.x, 0.0, normal_xy.y) * 0.4);
	NORMAL = normalize((VIEW_MATRIX * vec4(perturbed_world_normal, 0.0)).xyz);
	SPECULAR = 0.5;
}
