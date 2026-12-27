#define GROOM_CUSTOM_VERTEX
#include "res://systems/character/groom/rendering/hair_optics_common.gdshaderinc"
uniform sampler2D curve_data : filter_nearest, repeat_disable;
uniform int knot_count = 2;
uniform bool guide_motion_enabled = false;
uniform bool macro_motion_enabled = false;
uniform float macro_motion_angle = 0.0;
uniform sampler2D guide_motion_map : filter_nearest, repeat_disable;
uniform sampler2D guide_motion_delta : filter_nearest, repeat_disable;
varying float strand_tone;
uniform bool studio_tint_enabled = false;
#include "res://systems/character/groom/rendering/humanoit_root_pigment.gdshaderinc"
varying float studio_arc;
varying flat vec2 studio_root;
uniform sampler2D studio_tint_map : filter_nearest, repeat_disable;
varying flat vec4 studio_tint;
// Review-only dry, trimmed straight ends. Zero preserves legacy ribbons.
uniform float portrait_dry_finish : hint_range(0.0, 1.0) = 0.0;
// Review-only trimmed ends; independent of pigment and strand centerlines.
// Keep most of the nominal diameter until the last few percent of arc.
uniform float portrait_tip_finish : hint_range(0.0, 1.0) = 0.0;

vec4 curve_knot(int index) {
	int width = textureSize(curve_data, 0).x;
	return texelFetch(curve_data, ivec2(index % width, index / width), 0);
}

vec4 motion_binding(int index) {
	int width = textureSize(guide_motion_map, 0).x;
	return texelFetch(guide_motion_map, ivec2(index % width, index / width), 0);
}

vec3 guide_delta(int row, float f) {
	float x = clamp(f,0.0,1.0)*31.0;
	int i = int(floor(x));
	return mix(texelFetch(guide_motion_delta,ivec2(i,row),0).xyz,texelFetch(guide_motion_delta,ivec2(min(i+1,31),row),0).xyz,fract(x));
}

vec4 moving_knot(int base, int i, int source_id) {
	vec4 knot = curve_knot(base+i);
	if (macro_motion_enabled && i>1) {
		// One rigid rotation per strand about its pinned first edge.
		// All pairwise distances remain invariant, including the curl radius.
		vec3 root = curve_knot(base).xyz;
		vec3 axis = normalize(curve_knot(base+1).xyz-root);
		vec3 r = knot.xyz-root;
		float c = cos(macro_motion_angle);
		float s = sin(macro_motion_angle);
		knot.xyz = root+r*c+cross(axis,r)*s+axis*dot(axis,r)*(1.0-c);
	} else if (guide_motion_enabled && i>1) {
		int id = source_id*2;
		vec4 binding = motion_binding(id);
		vec4 weights = motion_binding(id+1);
		float gate = weights.w>binding.w ? smoothstep(binding.w,weights.w,knot.w) : 0.0;
		vec3 delta = guide_delta(int(binding.x+0.5),knot.w)*weights.x;
		delta += guide_delta(int(binding.y+0.5),knot.w)*weights.y;
		delta += guide_delta(int(binding.z+0.5),knot.w)*weights.z;
		knot.xyz += delta*gate;
	}
	return knot;
}

#ifdef STUDIO_PORTRAIT
// Humanoit b802c2a render.js and strand-light.js (MIT notice in humanoit_root_pigment).
// Evaluate the sky ray on Ostravon's existing rest volume instead of baking G.
varying vec2 coverage_edge;
varying flat float depth_seed;
varying flat float rest_span;
varying vec3 scalp_direction;
float sky_depth(vec3 p) {
	vec3 d = p - vec3(0.0, 1.56, 0.055);
	d.y = max(d.y, 0.0);
	d.y += 0.55 * length(d) + 1e-7;
	d = normalize(d) * density_cell_m;
	return 0.56 * cell_tau(p + 0.32*d) + cell_tau(p + 1.12*d)
		+ 1.38 * cell_tau(p + 2.35*d) + 1.84 * cell_tau(p + 3.9*d)
		+ 2.25 * cell_tau(p + 6.0*d);
}
#endif
void vertex() {
	int i = int(UV.x + 0.5);
	int base = int(INSTANCE_CUSTOM.x + 0.5);
	int source_id = int(INSTANCE_CUSTOM.w+0.5);
	vec4 knot = moving_knot(base,i,source_id);
	vec3 before = moving_knot(base,max(i-1,0),source_id).xyz;
	vec3 after = moving_knot(base,min(i+1,knot_count-1),source_id).xyz;
	vec3 edge = after - before;
	if (dot(edge, edge) < 1e-12) {
		edge = i < knot_count - 1 ? after - knot.xyz : knot.xyz - before;
	}
	vec3 axis = normalize(edge);
	mat3 mv = mat3(MODELVIEW_MATRIX);
	vec3 view_axis = normalize(mv * axis);
	vec3 view_pos = (MODELVIEW_MATRIX * vec4(knot.xyz, 1.0)).xyz;
	vec3 to_camera = PROJECTION_MATRIX[3][3] > 0.5 ? vec3(0.0, 0.0, 1.0) : normalize(-view_pos);
	vec3 side = cross(view_axis, to_camera);
	// At end-on incidence there is no unique camera-facing plane.
	if (dot(side, side) < 1e-10) {
		vec3 ref = abs(view_axis.y) < 0.9 ? vec3(0.0,1.0,0.0) : vec3(1.0,0.0,0.0);
		side = cross(view_axis, ref);
	}
	side = normalize(side);
	vec3 local_side = normalize(transpose(mv) * side);
	float f = knot.w;
	float taper = mix(0.8,1.0,smoothstep(0.0,0.08,f)) * mix(1.0,0.12,smoothstep(0.7,1.0,f));
	// A blunt cut preserves shaft diameter until close to the tip.
	// Individual endpoints are still tapered, never square billboard ends.
	if (portrait_dry_finish > 0.0) {
		float cut_start = mix(0.84,0.91,clamp(INSTANCE_CUSTOM.z,0.0,1.0));
		float dry_taper = mix(0.8,1.0,smoothstep(0.0,0.08,f)) * mix(1.0,0.12,smoothstep(cut_start,1.0,f));
		taper = mix(taper,dry_taper,portrait_dry_finish);
	}
	if (portrait_tip_finish > 0.0) {
		// Stable integer hash of the source id (not the compressed pigment
		// range). The cut profile is independent of camera or frame time.
		uint h = uint(source_id) * 747796405u + 2891336453u;
		h = (h ^ (h >> 16u)) * 2246822519u;
		float u = float(h & 65535u) / 65535.0;
		float cut_start = mix(0.94,0.975,u);
		float cut = mix(0.8,1.0,smoothstep(0.0,0.08,f)) * mix(1.0,0.12,smoothstep(cut_start,1.0,f));
		taper = mix(taper,cut,portrait_tip_finish);
	}
	float radius = INSTANCE_CUSTOM.y * taper;
#ifdef STUDIO_PORTRAIT
	// The first segment is rigid and its normalized arc recovers total rest length.
	depth_seed = float((uint(source_id) * 2654435761u) >> 8u) / 16777216.0;
	vec4 first = curve_knot(base+1);
	rest_span = distance(first.xyz, curve_knot(base).xyz) / max(first.w, 1e-8);
	vec3 outward = knot.xyz - vec3(0.0, 1.56, 0.055);
	outward.y = max(outward.y, 0.0);
	scalp_direction = normalize(mv * outward + vec3(1e-8));
	float z = PROJECTION_MATRIX[3][3] > 0.5 ? 1.0 : max(0.001, -view_pos.z);
	float px = 0.5 * VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]) / z;
	coverage_edge = vec2(UV.y * (radius * px + 1.12), radius * px);
	radius += 1.12 / px;
#endif
	VERTEX = knot.xyz + local_side * (UV.y * radius);
	NORMAL = normalize(cross(local_side, axis));
	TANGENT = axis;
	BINORMAL = local_side;
	UV = vec2(f,UV.y);
	strand_tone = INSTANCE_CUSTOM.z;
	studio_tint = vec4(0.0);
	studio_arc = 0.0;
	studio_root = vec2(0.0);
	if (studio_tint_enabled) {
		int width = textureSize(studio_tint_map, 0).x;
		ivec2 cell = ivec2(source_id % width, source_id / width);
		studio_tint = texelFetch(studio_tint_map, cell, 0);
		cell.y += textureSize(studio_tint_map, 0).y / 2;
		vec2 rest = texelFetch(studio_tint_map, cell, 0).xy;
		studio_arc = f * rest.x;
		studio_root = vec2(rest.y, fract(float(source_id) * 0.75487766));
	}
	density_position = knot.xyz;
	density_view_x = normalize(MODELVIEW_MATRIX[0].xyz);
	density_view_y = normalize(MODELVIEW_MATRIX[1].xyz);
	density_view_z = normalize(MODELVIEW_MATRIX[2].xyz);
}
uniform bool debug_coverage = false;
uniform bool impostor_bake_mask = false;
// Local look-development control. Unity retains the shared reference response.
uniform float portrait_specular_gain : hint_range(1.0, 3.0) = 1.0;
varying vec3 fiber_axis;
varying vec3 optical_depth;
varying float footprint;

void fragment() {
#ifdef STUDIO_PORTRAIT
	float x = coverage_edge.x;
	float r = coverage_edge.y;
	vec2 u = clamp(0.5 + vec2(x+r,x-r)/2.24, vec2(0.0), vec2(1.0));
	vec2 integral = u*u*(3.0-2.0*u);
	// Humanoit strand-detail.js:sampleFiber. Four millimetres of root fade.
	float entry = min(0.22*rest_span, 0.004*(0.83+0.34*fract(strand_tone*13.17)));
	float fade = smoothstep(0.0, min(0.021,0.082*rest_span), (1.0-UV.x)*rest_span);
	fade *= mix(0.03,1.0,smoothstep(0.0,entry,UV.x*rest_span));
	// Attenuate back-facing roots when transparent batches overlap (render.js).
	float facing_view = dot(scalp_direction, VIEW);
	float visibility = mix(0.28,1.0,smoothstep(-0.42,0.28,facing_view));
	visibility *= mix(smoothstep(-0.08,0.2,facing_view),1.0,smoothstep(0.15,0.42,UV.x));
	float coverage = (integral.x-integral.y)*fade;
	float opacity = coverage * mix(visibility, 1.0, smoothstep(0.53, 0.84, UV.x));
	// Anchor the transparent stack on a stable subset of shafts. Without a
	// hair depth pass, rear highlights stop abruptly at the opaque skull.
	float interior = smoothstep(0.004, 0.018, UV.x * rest_span)
		* smoothstep(0.002, 0.012, (1.0-UV.x) * rest_span);
	ALPHA = depth_seed < opacity * interior * 0.65 ? 1.0 : opacity;
#endif
	vec3 n = safe_normal(NORMAL);
	vec3 t = TANGENT - n * dot(TANGENT, n);
	vec3 reference = abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	t = dot(t, t) > 0.000001 ? safe_unit(t) : safe_unit(cross(n, reference));
	fiber_axis = t;
	footprint = clamp(length(dFdx(t)) + length(dFdy(t)), 0.0, 0.45);
	float tone = clamp(strand_tone, 0.0, 1.0);
	vec3 pigment = color.rgb;
	if (studio_tint.a > 0.0) {
		// 8 mm natural roots, Humanoit's default 14 mm feather.
		float growth = hairGrowth(vec2(0.008, 0.014), studio_arc, studio_root.x, studio_root.y);
		pigment = hairPigment(color.rgb, studio_tint.rgb, studio_tint.a, color.rgb, growth);
	}
	optical_depth = pigment_depth(pigment, tone, clamp(UV.x, 0.0, 1.0));
	ALBEDO = attenuation_color(optical_depth, 0.78);
	METALLIC = 0.0;
	SPECULAR = 0.25;
	ROUGHNESS = clamp(max(primary_roughness, footprint), 0.12, 0.9);
	// Artist-controlled, deliberately small unshadowed fill, NOT a transport
	// solution. Zero disables it; the ordinary environment still supplies IBL.
	float ambient_visibility = 1.0;
	if (density_valid && occlusion_strength > 0.0) {
#ifdef STUDIO_PORTRAIT
		ambient_visibility = exp(-min(sky_depth(density_position), 4.0) * occlusion_strength * 0.6);
#else
		ambient_visibility = exp(-min(cell_tau(density_position) * 2.0, 4.0) * occlusion_strength * 0.6);
#endif
		AO = ambient_visibility;
		AO_LIGHT_AFFECT = 0.0;
	}
	EMISSION = ALBEDO * ambient_fill * ambient_visibility;
	// The ribbon normal is not the normal of any one visible cylindrical fibre.
	// Use a representative view-facing radial direction for the environment.
	vec3 radial = VIEW - t * dot(t, VIEW);
	NORMAL = dot(radial, radial) > 0.000001 ? safe_unit(radial) : n;
	if (impostor_bake_mask) {
		ALBEDO = vec3(0.0);
		EMISSION = vec3(1.0);
		SPECULAR = 0.0;
		ROUGHNESS = 1.0;
		AO = 1.0;
	} else if (debug_coverage) {
		ALBEDO = vec3(0.0);
		EMISSION = vec3(0.0, 1.0, 0.0);
		AO = 1.0;
	}
}

void light() {
	if (!debug_coverage && !impostor_bake_mask) {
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
	// Stable fibre-to-fibre cuticle tilt variation breaks the continuous
	// sheet-like highlight, without screen-space noise or flicker.
	float tilt = (clamp(strand_tone,0.0,1.0)-0.5)*0.065*portrait_dry_finish;
	float r = longitudinal(theta, primary_shift+tilt, primary_roughness, footprint) * r_azimuth;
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
#ifdef STUDIO_PORTRAIT
	// Humanoit render.js: dual longitudinal highlights, modulated by Godot lights.
	float facing = clamp(dot(scalp_direction,l)*0.55+0.54,0.09,1.0);
	float half_angle = dot(t,safe_unit(l+v));
	float sheen = exp(-pow(abs(half_angle-0.06)*6.0,2.0));
	float glint = exp(-pow(abs(half_angle+0.21)*4.0,2.0));
	// Keep the existing physical lobes dominant under multiple studio lamps.
	// Dense roots overlap in projection. Fade the extra studio lobe there
	// so it does not trace the scalp through the outer strands.
	float shaft = smoothstep(0.06, 0.55, UV.x);
	lobes += 0.42 * shaft * facing * (primary_strength * sheen * vec3(0.23,0.217,0.204)
		+ secondary_strength * glint * sqrt(ALBEDO) * 0.32);
#endif
	float diffuse = 0.58 * front * (0.35 + 0.65 * cross_l);
	vec3 irradiance = clamp(LIGHT_COLOR / PI, vec3(0.0), vec3(8.0)) * clamp(ATTENUATION, 0.0, 1.0);
	if (density_valid && occlusion_strength > 0.0) {
		// A small visibility floor is an artistic approximation for scattered
		// light absent from this single-scattering model.
		irradiance *= mix(0.15, 1.0, local_visibility(l));
	}
	DIFFUSE_LIGHT = min(DIFFUSE_LIGHT + irradiance * diffuse, vec3(8.0));
		SPECULAR_LIGHT = min(SPECULAR_LIGHT + irradiance * lobes * clamp(SPECULAR_AMOUNT, 0.0, 2.0) * portrait_specular_gain, vec3(4.0));
	}
}
