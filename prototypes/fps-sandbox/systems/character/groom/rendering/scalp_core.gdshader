shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// Original projected interior strand mass. Alpha hash preserves fractional
// coverage instead of making every nonzero atlas pixel an opaque shell.
uniform sampler2D strand_atlas : filter_linear, repeat_disable;
uniform vec4 color : source_color = vec4(0.35, 0.22, 0.13, 1.0);
uniform float roughness : hint_range(0.12, 0.9) = 0.38;
uniform float melanin : hint_range(0.0, 1.0) = 0.45;
uniform float redness : hint_range(0.0, 1.0) = 0.2;
uniform bool debug_coverage = false;
varying vec3 hair_axis;

void fragment() {
	vec4 tex = texture(strand_atlas, UV);
	ALPHA = tex.a;
	ALPHA_HASH_SCALE = 1.0;
	vec3 n = normalize(NORMAL);
	vec3 t = TANGENT - n * dot(TANGENT, n);
	hair_axis = t * inversesqrt(max(dot(t,t), 0.000001));
	vec3 extinction = mix(vec3(0.70,1.12,1.68), vec3(0.25,0.85,1.52), redness);
	ALBEDO = color.rgb * exp(-extinction * melanin * 0.85) * mix(0.72, 1.0, tex.r);
	ROUGHNESS = roughness;
	SPECULAR = 0.25;
	if (debug_coverage) {
		ALBEDO = vec3(0.0);
		EMISSION = vec3(0.0, 1.0, 0.0);
	}
}

void light() {
	if (!debug_coverage) {
		vec3 n = normalize(NORMAL);
		vec3 l = normalize(LIGHT);
		vec3 t = hair_axis;
		vec3 hv = LIGHT + VIEW;
		vec3 h = hv * inversesqrt(max(dot(hv,hv), 0.000001));
		float axial = clamp(dot(t,l),-1.0,1.0);
		float across = sqrt(max(0.0, 1.0 - axial*axial));
		float front = clamp(abs(dot(n,l)),0.0,1.0);
		float width = max(roughness, 0.12);
		float q = dot(t,h) / width;
		float glint = exp(-0.5*q*q) * front * across * 0.24;
		vec3 irradiance = clamp(LIGHT_COLOR / PI, vec3(0.0), vec3(8.0)) * clamp(ATTENUATION,0.0,1.0);
		DIFFUSE_LIGHT += irradiance * across * (0.25 + 0.55 * front);
		SPECULAR_LIGHT += irradiance * glint * SPECULAR_AMOUNT;
	}
}
