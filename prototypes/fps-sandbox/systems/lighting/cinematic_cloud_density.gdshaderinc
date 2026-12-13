// Canonical linear 3D density for the sky and its projected direct shadows.
// Including shaders provide the shared textures, phase, coverage and slab.
const float CLOUD_EXTINCTION_PER_METER = 0.075;

float cloud_density_3d(vec3 position, float thickness) {
	float height_fraction = (position.y - cloud_base_m) / thickness;
	if (height_fraction <= 0.0 || height_fraction >= 1.0 || cloud_coverage <= 0.0) { return 0.0; }
	vec2 uv = position.xz / cloud_period_m + cloud_phase;
	float macro = textureLod(cloud_field, uv, 0.0).r - (1.0-cloud_coverage);
	if (macro < -0.07) { return 0.0; }
	vec3 p = vec3(uv, (position.y-cloud_base_m)/cloud_period_m);
	float body = textureLod(cloud_volume, p * 6.0, 0.0).r;
	float detail = textureLod(cloud_volume, p * 21.0 + vec3(0.31,0.57,0.13), 0.0).r;
	float vertical = sin(height_fraction*3.14159265);
	float taper = (1.0-vertical)*0.26;
	float density = macro + (body-0.5)*0.28 + (detail-0.5)*0.085 - taper;
	float cap = smoothstep(0.0,0.14,height_fraction)*(1.0-smoothstep(0.77,1.0,height_fraction));
	return smoothstep(-0.02,0.15,density)*cap*smoothstep(-0.07,0.02,macro);
}

// Midpoint integration over the complete slab along the actual sun ray.
// Native shadow maps consume a binary silhouette derived from optical depth.
float cloud_solar_optical_depth(vec3 position, vec3 sun, float stop_depth) {
	if (sun.y <= 0.05 || cloud_coverage <= 0.0 || position.y >= cloud_base_m+cloud_thickness_m) { return 0.0; }
	float entry = max((cloud_base_m-position.y)/sun.y,0.0);
	float exit_distance = (cloud_base_m+cloud_thickness_m-position.y)/sun.y;
	float interval = (exit_distance-entry)/16.0;
	float depth = 0.0;
	for (int i=0; i<16; i++) {
		depth += cloud_density_3d(position+sun*(entry+(float(i)+0.5)*interval),cloud_thickness_m)*interval*CLOUD_EXTINCTION_PER_METER;
		// All contributions are nonnegative. Once the silhouette threshold
		// is crossed, the remaining samples cannot change its classification.
		if (depth >= stop_depth) { break; }
	}
	return depth;
}
