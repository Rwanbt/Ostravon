// Shared skin overlay seam; owned by grooming, independent of animation.
uniform sampler2D scalp_coverage : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec4 scalp_color : source_color;
uniform float scalp_density = 0.0;
uniform float scalp_hairline = 0.15;
uniform float scalp_temple_recession = 0.0;
uniform float scalp_strip = 0.0;
uniform float scalp_strip_width = 0.5;
uniform sampler2D facial_coverage : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec4 beard_shadow_color : source_color;
uniform vec4 moustache_shadow_color : source_color;
uniform float beard_density = 0.0;
uniform float beard_length = 0.025;
uniform float beard_cheek = 0.8;
uniform float beard_chin = 1.0;
uniform float beard_sideburn = 0.75;
uniform float beard_cheek_line = 1.0;
uniform float beard_neck_line = 0.0;
uniform float beard_width = 1.0;
uniform float beard_goatee = 0.0;
uniform float beard_soul_patch = 0.0;
uniform float moustache_density = 0.0;
uniform float moustache_length = 0.015;
uniform float moustache_width = 1.0;
uniform float moustache_center_gap = 0.0;
uniform float scalp_length = 0.045;
uniform float scalp_texture_type = 0.0;
// Optional experimental groom-derived root shading, disabled outside the studio.
// No mipmap sampling until conservative per-chart mipmaps are qualified.
uniform sampler2D studio_scalp_coverage : hint_default_black, filter_linear, repeat_disable;
uniform vec4 studio_scalp_color : source_color;
uniform float studio_scalp_strength = 0.0;
uniform float studio_scalp_melanin = 0.45;
uniform float studio_scalp_redness = 0.2;
uniform sampler2D studio_scalp_detail : hint_default_black, filter_linear, repeat_disable;
uniform float studio_scalp_detail_strength = 0.0;

// Separate the optical support proxy from the baked directional micro-grooves.
// The uniform reference uses exactly the previous blend.
vec2 studio_scalp_layers(vec2 uv) {
	if (studio_scalp_strength <= 0.0) {
		return vec2(0.0);
	}
	float support = clamp(texture(studio_scalp_coverage, uv).r*studio_scalp_strength,0.0,0.88);
	float groove = 0.0;
	if (support > 0.0 && studio_scalp_detail_strength > 0.0) {
		groove = texture(studio_scalp_detail, uv).r*studio_scalp_detail_strength;
	}
	return vec2(support,groove);
}

vec3 apply_groom_overlay(vec3 base, vec2 uv, float detail, vec2 roots) {
	// Hair-root shadow derived from the same anatomical region and thresholds
	// as the procedural groom. It disappears when density is zero.
	vec4 scalp = texture(scalp_coverage, uv);
	float margin = scalp.r * 0.16 - 0.02;
	float hairline = mix(-0.013, 0.031, scalp_hairline) + scalp.g * scalp_temple_recession * 0.038;
	float coverage = smoothstep(hairline - 0.003, hairline + 0.003, margin) * scalp.b * scalp_density;
	float strip = 1.0-smoothstep(scalp_strip_width*0.065,scalp_strip_width*0.065+0.006,scalp.a*0.08);
	coverage *= mix(1.0,strip,scalp_strip);
	float short_hair = 1.0-smoothstep(0.005,0.025,scalp_length);
	base = mix(base, scalp_color.rgb * (0.65 + detail * 0.35), coverage * mix(mix(0.72,0.94,smoothstep(3.0,9.0,scalp_texture_type)),0.48,short_hair));
	if (roots.x > 0.0) {
		vec3 selected = -log(clamp(studio_scalp_color.rgb, vec3(0.012), vec3(1.0)));
		vec3 intrinsic = mix(vec3(0.52,0.80,1.17),vec3(0.20,0.68,1.10),studio_scalp_redness);
		vec3 root_pigment = exp(-clamp((selected+intrinsic*studio_scalp_melanin*0.75)*1.18,vec3(0.0),vec3(8.0))*0.78);
		base = mix(base, root_pigment*(0.78+detail*0.22)*(1.0-0.18*roots.y), roots.x);
	}
	// Stable anatomical root shading; the two masks use the same region
	// thresholds as the groom builder. Especially useful for fine stubble.
	vec4 face_hair = texture(facial_coverage,uv);
	float fx = face_hair.r*0.08;
	float fy = 1.405+face_hair.g*0.16;
	float cheek = smoothstep(0.015,0.05,fx);
	float sideburn = smoothstep(1.498,1.54,fy)*cheek;
	float beard = mix(mix(beard_chin,beard_cheek,cheek),beard_sideburn,sideburn);
	beard = mix(beard,(1.0-smoothstep(0.014,0.033,fx))*(1.0-smoothstep(1.48,1.50,fy)),beard_goatee);
	beard = mix(beard,(1.0-smoothstep(0.006,0.018,fx))*smoothstep(1.455,1.473,fy),beard_soul_patch);
	float upper = mix(1.475,1.545,beard_cheek_line)+sideburn*0.025;
	float lower = mix(1.425,1.481,beard_neck_line);
	beard *= smoothstep(lower-0.002,lower+0.002,fy)*(1.0-smoothstep(upper-0.002,upper+0.002,fy));
	beard *= (1.0-smoothstep(beard_width*0.073-0.001,beard_width*0.073+0.001,fx))*face_hair.b*beard_density;
	float moustache = face_hair.a*moustache_density*(1.0-smoothstep(moustache_width*0.036-0.001,moustache_width*0.036+0.001,fx));
	moustache *= mix(1.0,smoothstep(moustache_center_gap*0.014-0.001,moustache_center_gap*0.014+0.001,fx),step(0.001,moustache_center_gap));
	base = mix(base,beard_shadow_color.rgb,beard*mix(0.30,0.20,smoothstep(0.003,0.02,beard_length))*(0.6+0.4*detail));
	base = mix(base,moustache_shadow_color.rgb,moustache*mix(0.30,0.20,smoothstep(0.003,0.02,moustache_length))*(0.6+0.4*detail));
	return base;
}
