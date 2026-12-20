shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Local review shader: scanned asphalt without visible repetition, macro tone
// variation at metre scale and optional ageing cracks. World XZ projection.
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D height_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float relief_depth_m = 0.006;
uniform float cavity_strength : hint_range(0.0, 1.0) = 0.75;
uniform float tile_m = 2.6;
uniform float albedo_gain = 1.35;
uniform float age : hint_range(0.0, 1.0) = 0.3;
uniform float normal_strength = 1.7;
uniform float macro_strength : hint_range(0.0, 1.0) = 1.0;
uniform float detail_sharpness : hint_range(0.5, 1.0) = 1.0; // derivative scale, <1 = sharper
uniform float mip_contrast : hint_range(0.0, 0.4) = 0.0;
uniform float wear_amount : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float crack_amount : hint_range(0.0, 1.0) = 0.0;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float amplitude = 0.5;
	float sum = 0.0;
	for (int i = 0; i < 4; i++) {
		sum += amplitude * value_noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		amplitude *= 0.5;
	}
	return sum;
}

float cell_edge(vec2 p) {
	vec2 cell = floor(p);
	vec2 local = fract(p);
	float nearest = 8.0;
	float second = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = g + hash22(cell + g) - local;
			float d = dot(r, r);
			if (d < nearest) { second = nearest; nearest = d; }
			else if (d < second) { second = d; }
		}
	}
	return sqrt(second) - sqrt(nearest);
}

// Returns x = crack opening (0..1), y = raised lip, for a ground point.
vec2 crack_field(vec2 ground, float aa) {
	vec2 warp = (vec2(value_noise(ground * 1.7), value_noise(ground * 1.7 + 31.0)) - 0.5);
	float primary = cell_edge(ground / 1.15 + warp * 0.55);
	float primary_line = 1.0 - smoothstep(0.0035, 0.0035 + aa / 1.15, primary);
	primary_line *= smoothstep(0.28, 0.55, value_noise(ground * 3.1 + 5.1));
	float secondary = cell_edge(ground / 0.30 + warp * 0.9);
	float secondary_line = 1.0 - smoothstep(0.006, 0.006 + aa / 0.30, secondary);
	secondary_line *= (1.0 - smoothstep(0.04, 0.22, primary)) * smoothstep(0.35, 0.65, value_noise(ground * 8.0 + 2.3));
	float area = smoothstep(0.40, 0.62, fbm(ground * 0.21 + 3.7));
	float opening = max(primary_line, secondary_line * 0.65) * area;
	float lip = (1.0 - smoothstep(0.0035, 0.012, primary)) * (1.0 - primary_line) * area;
	return vec2(opening, lip);
}

void fragment() {
	vec2 uv = world_position.xz / tile_m;
	vec2 dx = dFdx(uv) * detail_sharpness;
	vec2 dy = dFdy(uv) * detail_sharpness;
	// Filtering averages the bright aggregate into the binder with distance;
	// restore part of that lost local contrast per mip level.
	float lod = max(log2(max(length(dFdx(uv)), length(dFdy(uv))) * 2048.0), 0.0);
	float restore = 1.0 + mip_contrast * min(lod, 6.0);
	vec3 view_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	// Two randomly offset copies blended through a smooth variation field:
	// the period disappears while every sample keeps the scan's real grain.
	float variation = value_noise(uv * 1.3) * 8.0;
	float index = floor(variation);
	float blend = smoothstep(0.2, 0.8, fract(variation));
	vec2 offset_a = sin(vec2(3.0, 7.0) * index);
	vec2 offset_b = sin(vec2(3.0, 7.0) * (index + 1.0));
	// World-space parallax occlusion on a horizontal surface: march away
	// from the camera until the ray reaches the scanned aggregate height.
	vec2 march = -view_world.xz / max(view_world.y, 0.18) * relief_depth_m / tile_m / 12.0;
	float ray = 0.0;
	float height = 1.0;
	for (int i = 0; i < 12; i++) {
		height = mix(textureGrad(height_map, uv + offset_a, dx, dy).r, textureGrad(height_map, uv + offset_b, dx, dy).r, blend);
		if (ray >= 1.0 - height) { break; }
		uv += march;
		ray += 1.0 / 12.0;
	}
	vec3 albedo = mix(textureGrad(albedo_map, uv + offset_a, dx, dy).rgb, textureGrad(albedo_map, uv + offset_b, dx, dy).rgb, blend);
	vec3 normal = mix(textureGrad(normal_map, uv + offset_a, dx, dy).rgb, textureGrad(normal_map, uv + offset_b, dx, dy).rgb, blend);
	float roughness = mix(textureGrad(rough_map, uv + offset_a, dx, dy).r, textureGrad(rough_map, uv + offset_b, dx, dy).r, blend);

	// A second, 3.7x larger copy keeps visible aggregate structure where the
	// fine grain has averaged out in the mip chain (mid and far distance).
	vec2 broad_uv = world_position.xz / (tile_m * 3.7) + vec2(0.37, 0.71);
	vec2 bdx = dFdx(broad_uv);
	vec2 bdy = dFdy(broad_uv);
	float far = smoothstep(2.5, 9.0, length(VERTEX));
	float broad_height = textureGrad(height_map, broad_uv, bdx, bdy).r;
	vec3 broad_normal = textureGrad(normal_map, broad_uv, bdx, bdy).rgb;
	height = mix(height, mix(height, broad_height, 0.55), far);
	normal = mix(normal, mix(normal, broad_normal, 0.5), far);
	albedo = mix(albedo, mix(albedo, textureGrad(albedo_map, broad_uv, bdx, bdy).rgb, 0.5), far);
	// Binder sits in the cavities; aggregate tops catch light and polish.
	height = clamp(0.5 + (height - 0.5) * restore, 0.0, 1.0);
	float cavity = smoothstep(0.15, 0.75, height);
	albedo *= mix(1.0 - 0.7 * cavity_strength, 1.45, pow(cavity, 1.6));
	albedo *= vec3(1.03, 1.0, 0.96);
	roughness = mix(min(roughness + 0.08, 1.0), roughness * 0.5, smoothstep(0.6, 0.9, height));
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	SPECULAR = mix(0.18, 0.42, cavity) * mix(0.3, 1.0, smoothstep(0.06, 0.5, facing));
	roughness = mix(roughness, max(roughness, 0.86), smoothstep(5.0, 16.0, length(VERTEX)));
	AO = mix(1.0 - 0.7 * cavity_strength, 1.0, cavity);
	vec2 ground = world_position.xz;
	float macro = mix(fbm(ground * 0.22), fbm(ground * 0.06 + 17.0), 0.45);
	albedo *= albedo_gain * mix(1.0, mix(0.62, 1.34, macro), macro_strength);
	// Oxidised binder lifts the dark asphalt toward grey with age.
	albedo = mix(albedo, albedo + vec3(0.055), age);
	roughness = clamp(roughness + (macro - 0.5) * 0.18 * macro_strength + age * 0.06, 0.25, 1.0);

	if (crack_amount > 0.0) {
		float aa = length(fwidth(ground)) * 1.2;
		vec2 field = crack_field(ground, aa);
		float crack = field.x * crack_amount;
		albedo *= (1.0 - 0.85 * crack) * (1.0 + 0.18 * field.y * crack_amount);
		roughness = mix(roughness, 1.0, crack);
		AO *= 1.0 - 0.65 * crack;
		// Groove depth as a heightfield in world space: n = (d*dc/dx, 1, d*dc/dz).
		float step_m = 0.004;
		float cx = crack_field(ground + vec2(step_m, 0.0), aa).x;
		float cz = crack_field(ground + vec2(0.0, step_m), aa).x;
		vec2 slope = (vec2(cx, cz) - field.x) / step_m * 0.006 * crack_amount;
		vec3 groove = normalize(vec3(slope.x, 1.0, slope.y));
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(groove - vec3(0.0, 1.0, 0.0), 0.0)).xyz);
	}
	if (wear_amount > 0.0) {
		// Wheel paths into the passage: polished binder, exposed lighter aggregate.
		float path = 0.0;
		for (int i = 0; i < 2; i++) {
			float centre = (i == 0 ? -0.85 : 0.85) + (value_noise(vec2(ground.y * 0.35, float(i) * 7.0)) - 0.5) * 0.25;
			path = max(path, 1.0 - smoothstep(0.14, 0.34, abs(ground.x - centre)));
		}
		path *= (1.0 - smoothstep(6.0, 9.5, ground.y)) * smoothstep(-0.2, 1.6, ground.y) * mix(0.55, 1.0, fbm(ground * 1.3 + 9.0));
		// Wind-blown dust collects at the foot of the walls and the threshold.
		float wall = smoothstep(3.55, 4.55, abs(ground.x)) * step(abs(ground.x), 4.8) * step(ground.y, 9.7);
		float threshold = 1.0 - smoothstep(1.85, 2.9, ground.y);
		float dust = clamp(max(wall, threshold * 0.75) * mix(0.35, 1.0, fbm(ground * 2.2 + 4.0)), 0.0, 1.0);
		albedo *= 1.0 + 0.10 * path * wear_amount;
		roughness = mix(roughness, roughness * 0.78, path * wear_amount);
		albedo = mix(albedo, vec3(0.20, 0.19, 0.17), dust * 0.45 * wear_amount);
		roughness = mix(roughness, 0.95, dust * 0.6 * wear_amount);
	}
	if (wetness > 0.0) {
		// Water films in the low areas of the macro surface first, then fills
		// the binder cavities; aggregate tops stay dull until fully wet.
		float basin = 1.0 - fbm(ground * 0.45 + 12.0);
		float pool = smoothstep(0.52, 0.62, basin + wetness * 0.18) * wetness;
		float film = max(pool, (1.0 - cavity) * wetness * 0.8);
		albedo *= mix(1.0, 0.62, max(film, wetness * 0.5));
		roughness = mix(roughness, 0.06, film);
		SPECULAR = mix(SPECULAR, 0.5, pool);
		normal = mix(normal, vec3(0.5, 0.5, 1.0), pool * 0.9);
	}
	ALBEDO = clamp(albedo, vec3(0.0), vec3(1.0));
	ROUGHNESS = roughness;
	NORMAL_MAP = normal;
	NORMAL_MAP_DEPTH = normal_strength * min(restore, 1.8);
}
