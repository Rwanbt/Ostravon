shader_type sky;
render_mode use_half_res_pass;

// R8 density is linear data. The field and projected ground shadow share
// the same world-space UV convention and coverage transfer function.
uniform sampler2D cloud_field : repeat_enable, filter_linear, hint_default_black;
uniform float cloud_period_m : hint_range(1.0, 10000.0) = 1600.0;
uniform vec2 cloud_phase = vec2(0.0);
uniform float cloud_base_m = 120.0;
uniform float cloud_thickness_m : hint_range(1.0, 500.0) = 70.0;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.5;
uniform float cloud_strength : hint_range(0.0, 2.0) = 1.0;
uniform int cloud_steps : hint_range(4, 24) = 16;
// Relative to the existing refined march; 1.0 preserves the manual reference.
uniform float cloud_adaptive_sampling_scale = 1.0;
uniform float sky_energy : hint_range(0.0, 4.0) = 1.0;
// World direction TO the sun. Zero selects the directional light built-in.
uniform vec3 cloud_sun_direction = vec3(0.0);
// Caller updates the world-space camera origin at a bounded cadence.
// The radiance cubemap always uses the world origin.
uniform vec3 cloud_camera_origin = vec3(0.0);
uniform bool cloud_refined_shape = false;
uniform bool cloud_volume_shape = false;
uniform bool cloud_cinematic_scatter = false;
uniform sampler3D cloud_volume : repeat_enable, filter_linear;
uniform bool cloud_sculpted_volume = false;
#include "res://systems/lighting/cinematic_cloud_density.gdshaderinc"

const float COVERAGE_FEATHER = 0.12;
const float MAX_CLOUD_DISTANCE = 3000.0;
const float EXTINCTION_PER_METER = CLOUD_EXTINCTION_PER_METER;
const int MAX_VIEW_STEPS = 72;

float field_density(vec2 world_xz) {
	float coverage = clamp(cloud_coverage, 0.0, 1.0);
	float threshold = 1.0 - coverage;
	float field = textureLod(cloud_field, world_xz / max(cloud_period_m, 1.0) + cloud_phase, 0.0).r;
	return smoothstep(threshold, threshold + COVERAGE_FEATHER, field);
}

// Orthogonal slices of the periodic field remove the extrusion-like vertical
// correlation of a single horizontal density map. The original footprint
// still limits the volume so the existing projected shadow remains relevant.
float refined_density(vec3 position, float height_fraction, float horizontal) {
	vec3 p = position / max(cloud_period_m, 1.0);
	p.xz += cloud_phase;
	vec2 drift = vec2(0.052, -0.037) * (height_fraction - 0.5);
	float body = field_density(position.xz + drift * cloud_period_m);
	float a = textureLod(cloud_field, p.xy * 8.0 + vec2(0.27, 0.43), 0.0).r;
	float b = textureLod(cloud_field, p.zy * 8.0 + vec2(0.61, 0.18), 0.0).r;
	float c = textureLod(cloud_field, p.xz * 19.0 + height_fraction * vec2(0.71, -0.63), 0.0).r;
	float billow = a * 0.42 + b * 0.42 + c * 0.16;
	float bottom = 0.03 + (1.0 - body) * 0.19 + (billow - 0.5) * 0.13;
	float top = 0.38 + body * 0.58 + (billow - 0.5) * 0.22;
	float envelope = smoothstep(bottom, bottom + 0.22, height_fraction)
		* (1.0 - smoothstep(top * 0.62, top, height_fraction));
	float erosion = smoothstep(0.04, 0.40, body + (billow - 0.55) * 0.65);
	return horizontal * envelope * erosion * mix(0.65, 1.25, billow);
}

float volume_density(vec3 world_position, float thickness) {
	float height_fraction = (world_position.y - cloud_base_m) / thickness;
	if (height_fraction <= 0.0 || height_fraction >= 1.0) {
		return 0.0;
	}
	if (cloud_volume_shape) {
		return cloud_density_3d(world_position,thickness);
	}
	float horizontal = field_density(world_position.xz);
	if (horizontal <= 0.001) {
		return 0.0;
	}
	if (cloud_refined_shape) {
		return refined_density(world_position, height_fraction, horizontal);
	}
	// Reuse the periodic field at a finer scale for continuous billows.
	// It shapes the vertical envelope only: the shadow's base footprint
	// still uses the original unwarped coverage transfer.
	vec2 detail_uv = world_position.xz / max(cloud_period_m, 1.0) * 4.0
		+ cloud_phase * 4.0 + vec2(0.37, 0.61)
		+ height_fraction * vec2(0.09, -0.07);
	float detail = textureLod(cloud_field, detail_uv, 0.0).r;
	float floor_height = mix(0.02, 0.19, detail) * (1.0 - horizontal * 0.45);
	float ceiling = mix(0.46, 0.96, horizontal) + (detail - 0.5) * 0.17;
	ceiling = clamp(ceiling, 0.35, 1.0);
	float envelope = smoothstep(floor_height, floor_height + 0.25, height_fraction)
		* (1.0 - smoothstep(ceiling * 0.48, ceiling, height_fraction));
	return horizontal * envelope;
}

vec3 clear_atmosphere(vec3 ray, vec3 sun, vec3 sun_color, float sun_energy) {
	float elevation = max(ray.y, 0.0);
	float daylight = smoothstep(-0.15, 0.30, sun.y);
	float low_sun = 1.0 - smoothstep(0.08, 0.50, sun.y);
	float alignment = max(dot(ray, sun), 0.0);
	vec3 horizon = mix(vec3(0.50, 0.57, 0.63), vec3(0.65, 0.73, 0.80), daylight);
	vec3 zenith = mix(vec3(0.055, 0.09, 0.17), vec3(0.10, 0.26, 0.50), daylight);
	vec3 sky_color = mix(horizon, zenith, pow(elevation, 0.42));
	float warm_haze = low_sun * daylight * exp(-elevation * 4.5) * pow(alignment, 3.0);
	sky_color = mix(sky_color, vec3(0.92, 0.46, 0.23) * sun_color, warm_haze * 0.72);
	float aureole = pow(alignment, 24.0) * 0.18 + pow(alignment, 180.0) * 0.35;
	sky_color += sun_color * aureole * min(sun_energy, 2.5) * smoothstep(-0.08, 0.04, sun.y);
	sky_color = mix(vec3(0.16, 0.18, 0.19) * (0.25 + 0.75 * daylight),
		sky_color, smoothstep(-0.20, 0.0, ray.y));
	return sky_color;
}

float sunlight_transmission(vec3 position, vec3 sun, float thickness, float local_density) {
	// Two directional optical-depth samples attenuate light inside the
	// volume. The march ends at the slab top and stays bounded at low sun.
	float light_distance = clamp((cloud_base_m + thickness - position.y)
		/ max(sun.y, cloud_atmospheric_volume ? 0.05 : 0.12), 0.0, thickness * (cloud_atmospheric_volume ? 6.0 : 3.0));
	if (cloud_sculpted_volume) {
		// Four midpoint samples of the same volume, integrated in metres.
		// The bounded path avoids the near-horizon singularity; this is a
		// single-scattering approximation, not a multiple-scattering solve.
		if (sun.y <= 0.0) { return 0.0; }
		float depth = 0.0;
		int count = cloud_atmospheric_volume ? 6 : 4;
		for (int i=0; i<6; i++) {
			if (i>=count) { break; }
			float a = float(i)/float(count);
			float b = float(i+1)/float(count);
			if (cloud_atmospheric_volume) { a*=a; b*=b; }
			depth += volume_density(position+sun*(light_distance*(a+b)*0.5),thickness)*light_distance*(b-a);
		}
		return exp(-cloud_extinction(thickness)*cloud_strength*depth);
	}
	float density_near = volume_density(position + sun * light_distance * 0.18, thickness);
	float density_far = volume_density(position + sun * light_distance * 0.57, thickness);
	return exp(-EXTINCTION_PER_METER * cloud_strength
		* light_distance * (local_density * 0.18 + density_near * 0.42 + density_far * 0.40));
}

// Henyey-Greenstein phase relative to isotropic scattering; a bounded
// two-lobe approximation, not a full multiple-scattering transport solver.
float relative_phase(float cosine, float g) {
	return (1.0-g*g)/pow(max(1.0+g*g-2.0*g*cosine,0.001),1.5);
}

vec4 march_clouds(vec3 origin, vec3 ray, vec3 sun, vec3 sun_color, float sun_energy, int steps, bool adaptive) {
	float thickness = max(cloud_thickness_m, 1.0);
	// The horizontal limit and fade avoid both a singularity and a visible
	// hard cutoff where the finite cloud slab meets the horizon.
	if (abs(ray.y) < (cloud_atmospheric_volume ? 0.025 : 0.04) || cloud_coverage <= 0.0 || cloud_strength <= 0.0) {
		return vec4(0.0);
	}
	float near_plane = (cloud_base_m - origin.y) / ray.y;
	float far_plane = (cloud_base_m + thickness - origin.y) / ray.y;
	float entry = max(min(near_plane, far_plane), 0.0);
	float exit_distance = min(max(near_plane, far_plane), cloud_atmospheric_volume ? 18000.0 : MAX_CLOUD_DISTANCE);
	if (exit_distance <= entry) {
		return vec4(0.0);
	}
	float horizon_fade = cloud_atmospheric_volume ? smoothstep(0.025,0.085,abs(ray.y)) : smoothstep(0.04, 0.22, abs(ray.y));
	float distance_fade = 1.0 - (cloud_atmospheric_volume ? smoothstep(4500.0,16000.0,entry) : smoothstep(650.0, 1800.0, entry));
	float visibility = horizon_fade * distance_fade;
	if (visibility <= 0.001) {
		return vec4(0.0);
	}
	float span = exit_distance - entry;
	float step_length = span / float(steps);
	int max_steps = steps;
	float sample_offset = 0.5;
	if (adaptive) {
		// Keep the reference cost unchanged. The detailed profile uses more
		// samples plus a deterministic direction-space offset to break bands.
		max_steps = cloud_refined_shape ? MAX_VIEW_STEPS : 48;
		float target_steps = cloud_refined_shape ? (cloud_sculpted_volume ? float(steps)*1.25 : 28.0) * clamp(cloud_adaptive_sampling_scale, 0.333333, 1.0) : float(steps);
		step_length = max(thickness / target_steps, span / float(max_steps));
		if (cloud_refined_shape) {
			vec3 cell = floor(ray * 2048.0);
			float noise = fract(52.9829189 * fract(dot(cell, vec3(0.06711056, 0.00583715, 0.01382471))));
			sample_offset = mix(0.16, 0.84, noise);
		}
	}
	float transmission = 1.0;
	vec3 radiance = vec3(0.0);
	float daylight = smoothstep(-0.15, 0.30, sun.y);
	float sun_visible = smoothstep(0.0, 0.12, sun.y);
	float forward_glow = pow(max(dot(ray, sun), 0.0), 8.0) * 0.22;
	vec3 ambient = mix(vec3(0.055, 0.075, 0.11), vec3(0.19, 0.23, 0.29), daylight);
	for (int index = 0; index < MAX_VIEW_STEPS; index++) {
		float distance_along = float(index) * step_length;
		float interval = min(step_length, span - distance_along);
		if (index >= max_steps || interval <= 0.0 || transmission < 0.015) {
			break;
		}
		vec3 position = origin + ray * (entry + distance_along + interval * sample_offset);
		float density = volume_density(position, thickness);
		if (density > 0.001) {
			float opacity = 1.0 - exp(-density * cloud_extinction(thickness) * cloud_strength * interval);
			float light = sunlight_transmission(position, sun, thickness, density);
			vec3 direct = sun_color * min(sun_energy, 2.0) * sun_visible
				* (0.34 + forward_glow) * light;
			vec3 sample_ambient = ambient;
			if (cloud_refined_shape) {
				float height = clamp((position.y - cloud_base_m) / thickness, 0.0, 1.0);
				// A bounded approximation of top-down skylight and multiple scattering.
				sample_ambient *= mix(0.72, 1.24, height);
				direct += sun_color * min(sun_energy, 2.0) * sun_visible * 0.065 * sqrt(light);
			}
			if (cloud_cinematic_scatter || cloud_sculpted_volume) {
				float cosine=dot(ray,sun);
				float phase=clamp(0.82*relative_phase(cosine,0.55)+0.18*relative_phase(cosine,-0.22),0.25,2.4);
				// Effective secondary scattering: weaker extinction and a broader lobe.
				float diffuse_light=pow(max(light,0.0),cloud_sculpted_volume ? 0.45 : 0.35);
				vec3 solar=sun_color*min(sun_energy,2.0)*sun_visible;
				direct=solar*(0.30*phase*light+0.13*diffuse_light);
				float height=clamp((position.y-cloud_base_m)/thickness,0.0,1.0);
				sample_ambient=ambient*mix(0.70,1.22,height);
				if (cloud_sculpted_volume) {
					// Preserve a shaded cloud body and a brighter sunlit rim rather
					// than lifting the whole volume with secondary scattering.
					direct=solar*(0.34*phase*light+0.085*diffuse_light);
					sample_ambient*=mix(0.68,1.06,sqrt(max(light,0.0)));
				}
				// Aerial perspective between camera and cloud: in-scattered sky
				// light reduces distant contrast without a full-screen filter.
				float air=exp(-(cloud_atmospheric_volume ? 0.00013 : 0.00055)*(entry+distance_along));
				vec3 air_light=clear_atmosphere(ray,sun,sun_color,sun_energy);
				sample_ambient=mix(air_light,sample_ambient,air);
				direct*=air;
			}
			radiance += transmission * opacity * (sample_ambient + direct);
			transmission *= 1.0 - opacity;
		}
	}
	return vec4(radiance, 1.0 - transmission) * visibility;
}

void sky() {
	vec3 ray = normalize(EYEDIR);
	vec3 sun = vec3(0.0, 1.0, 0.0);
	vec3 sun_color = vec3(1.0, 0.96, 0.88);
	float sun_energy = 0.0;
	if (LIGHT0_ENABLED) {
		sun = normalize(LIGHT0_DIRECTION);
		sun_color = LIGHT0_COLOR;
		sun_energy = max(LIGHT0_ENERGY, 0.0);
	}
	if (dot(cloud_sun_direction, cloud_sun_direction) > 0.000001) {
		sun = normalize(cloud_sun_direction);
	}
	float energy = max(sky_energy, 0.0);
	if (AT_CUBEMAP_PASS) {
		// The cubemap has its own cheap integration; its unused half pass
		// must not repeat the expensive background march.
		if (AT_HALF_RES_PASS) {
			COLOR = vec3(0.0);
			ALPHA = 0.0;
		} else {
			vec3 atmosphere = clear_atmosphere(ray, sun, sun_color, sun_energy);
			vec4 clouds = march_clouds(vec3(0.0), ray, sun, sun_color, sun_energy, cloud_atmospheric_volume ? 8 : 4, false);
			COLOR = max(atmosphere * (1.0 - clouds.a) + clouds.rgb, vec3(0.0)) * energy;
		}
	} else if (AT_HALF_RES_PASS) {
		// Store premultiplied radiance so linear upsampling cannot darken
		// cloud edges through a second multiplication by opacity.
		vec4 clouds = march_clouds(cloud_camera_origin, ray, sun, sun_color, sun_energy,
			clamp(cloud_steps, 4, 24), true);
		COLOR = clouds.rgb * energy;
		ALPHA = clouds.a;
	} else {
		// Only the visible high-resolution sky needs the sharp solar disk.
		vec3 atmosphere = clear_atmosphere(ray, sun, sun_color, sun_energy);
		float disk = smoothstep(0.999965, 0.999989, dot(ray, sun));
		atmosphere += sun_color * disk * min(sun_energy, 2.5) * 5.0
			* smoothstep(-0.025, 0.01, sun.y);
		vec4 clouds = HALF_RES_COLOR;
		COLOR = max(atmosphere * energy * (1.0 - clouds.a) + clouds.rgb, vec3(0.0));
	}
}
