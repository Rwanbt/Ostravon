shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Original procedural preview, no texture dependencies or qualified masters.
uniform vec2 slope_range = vec2(0.06, 0.32);
uniform vec2 sand_range = vec2(-0.65, 0.55);
uniform vec2 grass_range = vec2(-0.2, 1.15);
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float macro_strength : hint_range(0.0, 1.0) = 0.14;
varying vec3 terrain_world_position;
varying vec3 terrain_world_normal;
varying vec4 terrain_paint;

float terrain_hash(vec2 p) {
	vec3 h = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float terrain_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(terrain_hash(cell), terrain_hash(cell + vec2(1.0, 0.0)), f.x),
		mix(terrain_hash(cell + vec2(0.0, 1.0)), terrain_hash(cell + vec2(1.0)), f.x), f.y);
}

float filtered_noise(vec2 p, float footprint) {
	return mix(terrain_noise(p), 0.5, smoothstep(0.25, 0.85, footprint));
}

vec4 terrain_weights(vec3 world_position, vec3 world_normal, vec4 paint) {
	float slope = 1.0 - clamp(normalize(world_normal).y, 0.0, 1.0);
	float rock = smoothstep(slope_range.x, slope_range.y, slope);
	float sand = (1.0 - smoothstep(sand_range.x, sand_range.y, world_position.y)) * (1.0 - rock);
	float grass = smoothstep(grass_range.x, grass_range.y, world_position.y) * (1.0 - rock - sand);
	vec4 automatic = vec4(1.0 - rock - sand - grass, rock, sand, grass);
	paint = clamp(paint, vec4(0.0), vec4(1.0));
	float coverage = dot(paint, vec4(1.0));
	return automatic * (1.0 - min(coverage, 1.0)) + paint / max(coverage, 1.0);
}

void vertex() {
	terrain_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	terrain_world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	terrain_paint = COLOR;
}

void fragment() {
	vec2 p = terrain_world_position.xz;
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	vec4 weights = terrain_weights(terrain_world_position, terrain_world_normal, terrain_paint);
	// Six bounded noise evaluations, no texture fetches. Continuous lattice in
	// world metres, with derivative fading before details become subpixel.
	float macro = filtered_noise(p * 0.23, footprint * 0.23);
	float patch_noise = filtered_noise(p * 1.7 + vec2(17.0, 9.0), footprint * 1.7);
	float grains = filtered_noise(p * 36.0, footprint * 36.0);
	float stones = filtered_noise(p * 8.0 + vec2(4.0, 11.0), footprint * 8.0);
	float fibers = filtered_noise(p * vec2(27.0, 9.0) + vec2(8.0, 3.0), footprint * 27.0);
	float strata = filtered_noise(p * vec2(2.5, 11.0), footprint * 11.0);
	float ridge = abs(stones * 2.0 - 1.0);
	float ripples = mix(0.5 + 0.5 * sin(p.y * 28.0 + patch_noise * 5.0 + macro * 3.0),
		0.5, smoothstep(0.03, 0.12, footprint));
	vec3 soil = mix(vec3(0.045, 0.025, 0.012), vec3(0.19, 0.105, 0.047), patch_noise);
	soil *= mix(0.65, 1.35, grains);
	vec3 rock = mix(vec3(0.065, 0.060, 0.052), vec3(0.26, 0.245, 0.22), ridge * 0.7 + strata * 0.3);
	vec3 sand = mix(vec3(0.24, 0.155, 0.075), vec3(0.48, 0.36, 0.20), ripples * 0.55 + grains * 0.45);
	vec3 grass = mix(vec3(0.025, 0.043, 0.009), vec3(0.13, 0.20, 0.045), fibers);
	grass = mix(grass, soil, smoothstep(0.52, 0.85, patch_noise) * 0.65);
	vec3 color = (soil * weights.x + rock * weights.y + sand * weights.z + grass * weights.w);
	color *= 1.0 + (macro * 2.0 - 1.0) * clamp(macro_strength, 0.0, 1.0);
	float local_wet = clamp(wetness, 0.0, 1.0) * mix(0.35, 1.0,
		1.0 - smoothstep(-0.45, 0.9, terrain_world_position.y + (patch_noise - 0.5) * 0.4));
	ALBEDO = color * mix(1.0, 0.58, local_wet);
	float dry_roughness = dot(weights, vec4(0.89, 0.76, 0.93, 0.91));
	ROUGHNESS = mix(dry_roughness, 0.28, local_wet);
	METALLIC = 0.0;
	// Perturb the actual geometric normal using the screen-space surface gradient.
	// This is a visual bump, with no displacement or change to physical surfaces.
	float relief = dot(weights, vec4(grains * 0.008 + stones * 0.012,
		ridge * 0.024 + strata * 0.008, grains * 0.004 + ripples * 0.006, fibers * 0.01));
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	float relief_dx = dFdx(relief);
	float relief_dy = dFdy(relief);
	if (abs(det) > 0.00000001) {
		vec3 gradient = sign(det) * (relief_dx * r1 + relief_dy * r2);
		NORMAL = normalize(abs(det) * NORMAL - gradient);
	}
}
