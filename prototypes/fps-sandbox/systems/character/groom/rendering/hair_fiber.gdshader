shader_type spatial;
render_mode depth_draw_opaque, cull_back;

// Original bounded fibre-lighting approximation for opaque triangular tubes.
// TANGENT follows the longitudinal fibre axis; no alpha or depth override.
// Two shifted longitudinal highlights + approximate absorption/transmission,
// not a full hair BSDF, multiple scattering or transparent volume solution.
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

varying vec3 strand_axis;
varying float angular_filter;
varying vec3 pigment_transmittance;

vec3 safe_unit(vec3 value) {
	return value * inversesqrt(max(dot(value, value), 0.00000001));
}

// Relative spectral extinction coefficients, artistic rather than calibrated.
// Beer-Lambert-shaped absorption, with a warmer red-pigment contribution.
vec3 absorption(float pigment, float red_pigment, float path_length) {
	vec3 dark_extinction = vec3(0.70, 1.12, 1.68);
	vec3 warm_extinction = vec3(0.25, 0.85, 1.52);
	vec3 extinction = mix(dark_extinction, warm_extinction, red_pigment);
	return exp(-extinction * pigment * path_length);
}

// Bounded longitudinal lobe: zero tangent/half-vector dot is the highlight.
// Shift tilts the axis toward the tube normal, mimicking cuticle inclination.
float fiber_lobe(vec3 tangent, vec3 normal, vec3 half_dir, float shift, float roughness) {
	vec3 tilted = safe_unit(tangent + normal * shift);
	float longitudinal = dot(tilted, half_dir);
	float width = max(roughness, 0.12);
	float ratio = longitudinal / width;
	return exp(-0.5 * ratio * ratio);
}

void fragment() {
	vec3 n = safe_unit(NORMAL);
	vec3 t = TANGENT - n * dot(TANGENT, n);
	// The tube builders provide this frame. Retain a finite fallback for
	// malformed/missing mesh tangents rather than normalizing zero.
	vec3 reference = abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	t = dot(t, t) > 0.000001 ? safe_unit(t) : safe_unit(cross(n, reference));
	strand_axis = t;
	// Footprint-based widening in the fragment stage (not per-light).
	// A fixed roughness floor remains for nearly constant tangent fields.
	angular_filter = clamp(length(dFdx(t)) + length(dFdy(t)), 0.0, 0.45);
	float strand_tone = clamp(dot(COLOR.rgb, vec3(0.33333333)), 0.0, 1.0);
	float tone = mix(1.0, mix(0.72, 1.0, strand_tone), variation);
	pigment_transmittance = absorption(melanin, redness, 2.0);
	ALBEDO = clamp(color.rgb * absorption(melanin, redness, 0.85) * tone, vec3(0.0), vec3(1.0));
	METALLIC = 0.0;
	SPECULAR = 0.25;
	ROUGHNESS = clamp(max(primary_roughness, angular_filter), 0.12, 0.9);
}

void light() {
	vec3 n = safe_unit(NORMAL);
	vec3 t = safe_unit(strand_axis);
	vec3 l = safe_unit(LIGHT);
	vec3 v = safe_unit(VIEW);
	vec3 half_sum = l + v;
	float half_valid = smoothstep(0.00001, 0.04, dot(half_sum, half_sum));
	vec3 h = safe_unit(half_sum);
	float ndl = dot(n, l);
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	float front = clamp(ndl, 0.0, 1.0);
	float axial_light = clamp(dot(t, l), -1.0, 1.0);
	float cross_light = sqrt(max(0.0, 1.0 - axial_light * axial_light));
	float width1 = clamp(sqrt(primary_roughness * primary_roughness + angular_filter * angular_filter), 0.12, 0.95);
	float width2 = clamp(sqrt(secondary_roughness * secondary_roughness + angular_filter * angular_filter), 0.12, 0.95);
	// Broader footprints reduce peak energy rather than making bright bands wider.
	float lobe1 = fiber_lobe(t, n, h, primary_shift, width1) * primary_roughness / width1;
	float lobe2 = fiber_lobe(t, n, h, secondary_shift, width2) * secondary_roughness / width2;
	float strength_sum = max(1.0, primary_strength + secondary_strength);
	float fresnel = 0.04 + 0.20 * pow(1.0 - ndv, 3.0);
	vec3 secondary_tint = mix(vec3(1.0), pigment_transmittance, 0.8);
	vec3 highlights = (vec3(lobe1 * primary_strength) + secondary_tint * lobe2 * secondary_strength) / strength_sum;
	highlights *= fresnel * half_valid * front * cross_light;

	// Back-facing light contributes a small warm transmitted component, but
	// uses the same shadow/distance attenuation as all direct lighting.
	float back = clamp(-ndl, 0.0, 1.0);
	float forward_scatter = clamp(dot(-l, v), 0.0, 1.0);
	vec3 transmitted = pigment_transmittance * transmission * back * cross_light * (0.25 + 0.75 * forward_scatter);
	vec3 irradiance = clamp(LIGHT_COLOR / PI, vec3(0.0), vec3(8.0)) * clamp(ATTENUATION, 0.0, 1.0);
	vec3 diffuse = irradiance * clamp(vec3(0.72 * front * cross_light) + transmitted, vec3(0.0), vec3(1.0));
	vec3 specular = irradiance * highlights * clamp(SPECULAR_AMOUNT, 0.0, 2.0);
	// Keep accumulated direct light finite even with many overlapping lamps.
	DIFFUSE_LIGHT = min(DIFFUSE_LIGHT + diffuse, vec3(8.0));
	SPECULAR_LIGHT = min(SPECULAR_LIGHT + specular, vec3(4.0));
}
