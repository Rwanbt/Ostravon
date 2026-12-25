// Canonical linear 3D density for the sky and its projected direct shadows.
// Including shaders provide the shared textures, phase, coverage and slab.
const float CLOUD_EXTINCTION_PER_METER = 0.075;
uniform bool cloud_atmospheric_volume = false;

// Keep vertical optical depth comparable when extending the geometric slab.
float cloud_extinction(float thickness) {
	return CLOUD_EXTINCTION_PER_METER * (cloud_atmospheric_volume ? 100.0/max(thickness,1.0) : 1.0);
}

float cloud_density_3d(vec3 position, float thickness) {
	float height_fraction = (position.y - cloud_base_m) / thickness;
	if (height_fraction <= 0.0 || height_fraction >= 1.0 || cloud_coverage <= 0.0) { return 0.0; }
	vec2 uv = position.xz / cloud_period_m + cloud_phase;
	float macro = textureLod(cloud_field, uv, 0.0).r - (1.0-cloud_coverage);
	if (macro < -0.07) { return 0.0; }
	vec3 p = vec3(uv, (position.y-cloud_base_m)/cloud_period_m);
	if (cloud_atmospheric_volume) {
		p = vec3(uv*2.0,height_fraction*0.0625);
	}
	if (cloud_sculpted_volume) {
		// Integer horizontal shear preserves the shared tile and wind wrap.
		// Broad updraft cores rise higher; bases remain comparatively flat.
		vec3 q = vec3(p.x+p.y, p.y-p.x, p.z*1.65);
		float billow = textureLod(cloud_volume, q*5.0+vec3(0.13,0.37,0.61),0.0).r;
		vec3 detail_p = vec3(p.xy,p.z*1.35);
		float detail = textureLod(cloud_volume, detail_p*17.0+vec3(0.31,0.57,0.13),0.0).r;
		float fringe = textureLod(cloud_volume, detail_p*37.0+vec3(0.71,0.19,0.43),0.0).r;
		float core = smoothstep(-0.035,0.24,macro+(billow-0.5)*0.20);
		// Broken cumuli have variable towers, while high coverage favours a
		// continuous layer. Erode the fringe instead of adding white noise.
		float stratus = smoothstep(0.57,0.84,cloud_coverage);
		float floor_height = clamp(0.025+0.12*(1.0-core)+(billow-0.5)*0.12+(detail-0.5)*0.05,0.0,0.25);
		float ceiling = clamp(mix(0.54,0.98,core)+(billow-0.5)*0.32,0.30,0.995);
		floor_height = mix(floor_height,0.04+0.04*(1.0-core),stratus*0.65);
		float layer = (height_fraction-floor_height)/max(ceiling-floor_height,0.10);
		float envelope = smoothstep(0.0,0.25,layer)*(1.0-smoothstep(0.57,1.0,layer));
		float density = macro+(billow-0.5)*0.32+(detail-0.5)*0.11-(1.0-fringe)*(0.035+0.12*(1.0-core));
		return smoothstep(-0.045,0.15,density)*envelope*smoothstep(-0.07,0.02,macro)*mix(0.75,1.0,detail);
	}
	float body = textureLod(cloud_volume, p * 6.0, 0.0).r;
	float detail = textureLod(cloud_volume, p * 21.0 + vec3(0.31,0.57,0.13), 0.0).r;
	float vertical = sin(height_fraction*3.14159265);
	float taper = (1.0-vertical)*0.26;
	float density = macro + (body-0.5)*0.28 + (detail-0.5)*0.085 - taper;
	float cap = smoothstep(0.0,0.14,height_fraction)*(1.0-smoothstep(0.77,1.0,height_fraction));
	return smoothstep(-0.02,0.15,density)*cap*smoothstep(-0.07,0.02,macro);
}

// Visible-sky single scattering toward the sun for sculpted volumes. Shared by
// the sky and the solar atlas bake so the cache reproduces this exact model.
// The bounded path avoids the near-horizon singularity; this is a
// single-scattering approximation, not a multiple-scattering solve.
float cloud_sculpted_sun_transmission(vec3 position, vec3 sun, float thickness, float strength) {
	if (sun.y <= 0.0) { return 0.0; }
	float light_distance = clamp((cloud_base_m + thickness - position.y)
		/ max(sun.y, cloud_atmospheric_volume ? 0.05 : 0.12), 0.0, thickness * (cloud_atmospheric_volume ? 6.0 : 3.0));
	float depth = 0.0;
	int count = cloud_atmospheric_volume ? 6 : 4;
	for (int i=0; i<6; i++) {
		if (i>=count) { break; }
		float a = float(i)/float(count);
		float b = float(i+1)/float(count);
		if (cloud_atmospheric_volume) { a*=a; b*=b; }
		depth += cloud_density_3d(position+sun*(light_distance*(a+b)*0.5),thickness)*light_distance*(b-a);
	}
	return exp(-cloud_extinction(thickness)*strength*depth);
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
		depth += cloud_density_3d(position+sun*(entry+(float(i)+0.5)*interval),cloud_thickness_m)*interval*cloud_extinction(cloud_thickness_m);
		// All contributions are nonnegative. Once the silhouette threshold
		// is crossed, the remaining samples cannot change its classification.
		if (depth >= stop_depth) { break; }
	}
	return depth;
}
