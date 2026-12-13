shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Coverage is unchanged. Match the advanced tube model's optical settings;
// approximate cylindrical normals analytically to avoid planar glints.
#include "res://systems/character/groom/rendering/hair_optics_common.gdshaderinc"
uniform sampler2D strand_atlas : filter_linear, repeat_disable;
uniform bool debug_coverage = false;
varying vec3 fiber_axis;
varying vec3 optical_depth;
varying float footprint;

void fragment() {
	vec3 n = safe_normal(NORMAL);
	vec3 t = TANGENT - n * dot(TANGENT, n);
	vec3 reference = abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	t = dot(t, t) > 0.000001 ? safe_unit(t) : safe_unit(cross(n, reference));
	fiber_axis = t;
	footprint = clamp(length(dFdx(t)) + length(dFdy(t)), 0.0, 0.45);
	vec4 tex = texture(strand_atlas, UV);
	ALPHA = tex.a;
	ALPHA_HASH_SCALE = 1.0;
	float tone = clamp(tex.r, 0.0, 1.0);
	optical_depth = pigment_depth(color.rgb, tone, clamp(UV2.x, 0.0, 1.0));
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
	// The ribbon normal is not the normal of any one visible cylindrical fibre.
	// Use a representative view-facing radial direction for the environment.
	vec3 radial = VIEW - t * dot(t, VIEW);
	NORMAL = dot(radial, radial) > 0.000001 ? safe_unit(radial) : n;
	if (debug_coverage) {
		ALBEDO = vec3(0.0);
		EMISSION = vec3(0.0, 1.0, 0.0);
		AO = 1.0;
	}
}

void light() {
	if (!debug_coverage) {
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
	// Cosine-weighted mean over the visible half-cylinder, rather than a
	// planar ribbon normal. The integral is normalized by projected width.
	float angle = acos(azimuth);
	float front = cross_l * clamp(((PI-angle)*cos(angle)+sin(angle))*0.25, 0.0, 1.0);
	float back = cross_l * clamp((angle*cos(PI-angle)+sin(angle))*0.25, 0.0, 1.0);
	float ndv = cross_v * PI * 0.25;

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
}
