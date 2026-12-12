// Shared original artistic hair optical model; no calibrated spectral transport.
uniform vec4 color : source_color = vec4(0.35, 0.22, 0.13, 1.0);
uniform float melanin : hint_range(0.0, 1.0) = 0.45;
uniform float redness : hint_range(0.0, 1.0) = 0.2;
uniform float primary_roughness : hint_range(0.12, 0.8) = 0.28;
uniform float secondary_roughness : hint_range(0.12, 0.9) = 0.46;
uniform float primary_shift : hint_range(-0.45, 0.45) = 0.12;
uniform float secondary_shift : hint_range(-0.45, 0.45) = -0.22;
uniform float primary_strength : hint_range(0.0, 1.0) = 0.55;
uniform float secondary_strength : hint_range(0.0, 1.0) = 0.30;
uniform float transmission : hint_range(0.0, 0.5) = 0.22;
uniform float variation : hint_range(0.0, 1.0) = 0.65;
uniform float root_darkening : hint_range(0.0, 0.5) = 0.18;
uniform float tip_lightening : hint_range(0.0, 0.5) = 0.12;
uniform float ambient_fill : hint_range(0.0, 0.08) = 0.015;

// Local isotropic extinction grid (cell optical depth encoded as linear R).
// Short directional ray integral, not deep shadow maps or physical transport.
uniform sampler3D density_volume : filter_linear, repeat_disable;
uniform vec3 density_min = vec3(0.0);
uniform vec3 density_size = vec3(1.0);
uniform float density_cell_m = 0.01;
uniform float density_decode = 4.0;
uniform float occlusion_strength : hint_range(0.0, 1.0) = 0.0;
uniform bool density_valid = false;
varying vec3 density_position;
varying vec3 density_view_x;
varying vec3 density_view_y;
varying vec3 density_view_z;

#ifndef GROOM_CUSTOM_VERTEX
void vertex() {
	density_position = VERTEX;
	// BODY-local mesh; orthonormal transform in the preview stage.
	density_view_x = normalize(MODELVIEW_MATRIX[0].xyz);
	density_view_y = normalize(MODELVIEW_MATRIX[1].xyz);
	density_view_z = normalize(MODELVIEW_MATRIX[2].xyz);
}
#endif

float cell_tau(vec3 position) {
	vec3 uvw = (position - density_min) / max(density_size, vec3(0.0001));
	if (any(lessThan(uvw, vec3(0.0))) || any(greaterThan(uvw, vec3(1.0)))) {
		return 0.0;
	}
	// The historical normalized volume decodes with scale 4. HDR stores
	// the same linear quantity with a larger scale; keep the ray integral
	// bounded separately, rather than clipping each dense cell.
	return clamp(texture(density_volume, uvw).r, 0.0, 1.0) * max(density_decode, 0.0);
}

float local_visibility(vec3 direction) {
	vec3 local_dir = vec3(dot(direction, density_view_x), dot(direction, density_view_y), dot(direction, density_view_z));
	float depth = 0.0;
	// Begin beyond the surface sample to reduce self-extinction. Integrate
	// at cell-length intervals for a bounded local path (12 cells).
	for (int i = 0; i < 12; i++) {
		depth += cell_tau(density_position + local_dir * density_cell_m * (float(i) + 1.0));
	}
	return exp(-min(depth, 8.0) * occlusion_strength);
}

vec3 safe_unit(vec3 x) {
	return x * inversesqrt(max(dot(x, x), 0.00000001));
}

vec3 safe_normal(vec3 x) {
	return dot(x, x) > 0.000001 ? safe_unit(x) : vec3(0.0, 1.0, 0.0);
}

vec3 attenuation_color(vec3 extinction, float distance_scale) {
	return exp(-clamp(extinction * distance_scale, vec3(0.0), vec3(16.0)));
}

// Small positive floor permits dark pigments to retain some ambient response.
// The chosen linear RGB controls absorption in every path, not only ALBEDO.
vec3 pigment_depth(vec3 chosen, float strand_tone, float arc_fraction) {
	vec3 selected = -log(clamp(chosen, vec3(0.012), vec3(1.0)));
	vec3 intrinsic = mix(vec3(0.52, 0.80, 1.17), vec3(0.20, 0.68, 1.10), redness);
	float root = 1.0 + root_darkening * (1.0 - smoothstep(0.0, 0.32, arc_fraction));
	float tip = 1.0 - tip_lightening * smoothstep(0.55, 1.0, arc_fraction);
	// Mesh COLOR is a stable per-fibre grey tone, not an RGB pigment map.
	float strand = mix(1.0, 1.0 + 0.30 * (1.0 - strand_tone), variation);
	return clamp((selected + intrinsic * melanin * 0.75) * root * tip * strand, vec3(0.0), vec3(8.0));
}

// Use the mean of the signed longitudinal inclinations, rather than a
// potentially zero half-vector when the light is directly behind the fibre.
float longitudinal(float theta, float shift, float roughness, float filter_width) {
	float width = clamp(sqrt(roughness * roughness + filter_width * filter_width), 0.12, 1.2);
	float x = (theta - shift) / width;
	return exp(-0.5 * x * x) * roughness / width;
}

