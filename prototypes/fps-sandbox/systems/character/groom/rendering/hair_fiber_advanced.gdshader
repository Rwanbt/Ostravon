shader_type spatial;
render_mode depth_draw_opaque, cull_back;

// Original opaque-fibre approximation, not a normalized hair BSDF.
// R: surface reflection; TT: forward transmission; TRT: tinted internal
// reflection. Azimuthal and longitudinal factors are bounded peak lobes.
// RGB optical depths are relative artistic coefficients, not measured spectra.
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

void vertex() {
	density_position = VERTEX;
	// BODY-local mesh; orthonormal transform in the preview stage.
	density_view_x = normalize(MODELVIEW_MATRIX[0].xyz);
	density_view_y = normalize(MODELVIEW_MATRIX[1].xyz);
	density_view_z = normalize(MODELVIEW_MATRIX[2].xyz);
}

float cell_tau(vec3 position) {
	vec3 uvw = (position - density_min) / max(density_size, vec3(0.0001));
	if (any(lessThan(uvw, vec3(0.0))) || any(greaterThan(uvw, vec3(1.0)))) {
		return 0.0;
	}
	return clamp(texture(density_volume, uvw).r * density_decode, 0.0, 4.0);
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

varying vec3 fiber_axis;
varying vec3 optical_depth;
varying float footprint;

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

void fragment() {
	vec3 n = safe_normal(NORMAL);
	vec3 t = TANGENT - n * dot(TANGENT, n);
	vec3 reference = abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	t = dot(t, t) > 0.000001 ? safe_unit(t) : safe_unit(cross(n, reference));
	fiber_axis = t;
	footprint = clamp(length(dFdx(t)) + length(dFdy(t)), 0.0, 0.45);
	float tone = clamp(dot(COLOR.rgb, vec3(0.33333333)), 0.0, 1.0);
	optical_depth = pigment_depth(color.rgb, tone, clamp(UV.x, 0.0, 1.0));
	ALBEDO = attenuation_color(optical_depth, 0.78);
	METALLIC = 0.0;
	SPECULAR = 0.25;
	ROUGHNESS = clamp(max(primary_roughness, footprint), 0.12, 0.9);
	// Artist-controlled, deliberately small unshadowed fill, NOT a transport
	// solution. Zero disables it; the ordinary environment still supplies IBL.
	float ambient_visibility = 1.0;
	if (density_valid && occlusion_strength > 0.0) {
		ambient_visibility = exp(-min(cell_tau(density_position) * 2.0, 4.0) * occlusion_strength * 0.6);
		AO = ambient_visibility;
		AO_LIGHT_AFFECT = 0.0;
	}
	EMISSION = ALBEDO * ambient_fill * ambient_visibility;
}

void light() {
	vec3 n = safe_normal(NORMAL);
	vec3 t = safe_unit(fiber_axis);
	vec3 l = safe_unit(LIGHT);
	vec3 v = safe_unit(VIEW);
	float tl = clamp(dot(t, l), -1.0, 1.0);
	float tv = clamp(dot(t, v), -1.0, 1.0);
	float theta = 0.5 * (asin(tl) + asin(tv));
	vec3 lp = l - t * tl;
	vec3 vp = v - t * tv;
	float cross_l = sqrt(max(dot(lp, lp), 0.0));
	float cross_v = sqrt(max(dot(vp, vp), 0.0));
	float az_valid = smoothstep(0.0, 0.15, cross_l * cross_v);
	float azimuth = clamp(dot(lp, vp) / max(cross_l * cross_v, 0.0001), -1.0, 1.0);
	float same = 0.5 + 0.5 * azimuth;
	float opposite = 1.0 - same;
	float front = clamp(dot(n, l), 0.0, 1.0);
	float back = clamp(-dot(n, l), 0.0, 1.0);
	float ndv = clamp(dot(n, v), 0.0, 1.0);

	// Schlick-shaped surface reflection, capped to prevent grazing blowout.
	float fresnel = 0.046 + 0.254 * pow(1.0 - ndv, 5.0);
	float r_azimuth = same * same;
	float tt_azimuth = opposite * opposite;
	float trt_azimuth = 0.25 + 0.75 * same;
	float r = longitudinal(theta, primary_shift, primary_roughness, footprint) * r_azimuth;
	float tt = longitudinal(theta, -0.5 * primary_shift, secondary_roughness, footprint) * tt_azimuth;
	float trt = longitudinal(theta, secondary_shift, secondary_roughness, footprint) * trt_azimuth;
	// Longer oblique paths are bounded, avoiding singular path lengths at
	// axial incidence. TRT traverses more absorbing material than TT.
	float path = 1.0 + 0.65 * (1.0 - cross_l * cross_v);
	vec3 tt_tint = attenuation_color(optical_depth, path * 0.85);
	vec3 trt_tint = attenuation_color(optical_depth, path * 1.65);
	float normalization = max(1.0, primary_strength + secondary_strength + transmission);
	float reflected = r * primary_strength * fresnel * front;
	vec3 internal = trt_tint * trt * secondary_strength * (0.12 + 0.10 * fresnel) * front;
	vec3 transmitted = tt_tint * tt * transmission * (1.0 - fresnel) * (0.25 + 0.75 * back);
	vec3 lobes = (vec3(reflected) + internal + transmitted) * cross_l * az_valid / normalization;

	// Broad, intentionally nonphysical diffuse approximation for legibility.
	// Godot multiplies DIFFUSE_LIGHT by ALBEDO; spectral path lobes are kept
	// in SPECULAR_LIGHT to avoid applying the selected pigment twice.
	float diffuse = 0.58 * front * (0.35 + 0.65 * cross_l);
	vec3 irradiance = clamp(LIGHT_COLOR / PI, vec3(0.0), vec3(8.0)) * clamp(ATTENUATION, 0.0, 1.0);
	if (density_valid && occlusion_strength > 0.0) {
		// A small visibility floor is an artistic approximation for scattered
		// light absent from this single-scattering model.
		irradiance *= mix(0.15, 1.0, local_visibility(l));
	}
	DIFFUSE_LIGHT = min(DIFFUSE_LIGHT + irradiance * diffuse, vec3(8.0));
	SPECULAR_LIGHT = min(SPECULAR_LIGHT + irradiance * lobes * clamp(SPECULAR_AMOUNT, 0.0, 2.0), vec3(4.0));
}
