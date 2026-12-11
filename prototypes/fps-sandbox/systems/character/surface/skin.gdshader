shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, sss_mode_skin;

uniform sampler2D skin_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D regions : filter_linear_mipmap, repeat_disable;
uniform sampler2D details : filter_linear_mipmap, repeat_disable;
uniform sampler2D pore_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D wrinkle_normal : hint_normal, filter_linear_mipmap, repeat_disable;
#include "res://systems/character/surface/groom_overlay.gdshaderinc"
uniform vec4 skin_tone : source_color = vec4(0.71, 0.55, 0.45, 1.0);
uniform vec4 reference_tone : source_color = vec4(0.71, 0.55, 0.45, 1.0);
uniform vec4 lip_color : source_color;
uniform vec4 freckle_color : source_color;
uniform vec4 mole_color : source_color;
uniform vec4 scar_color : source_color;
uniform float undertone = 0.0;
uniform float flush = 0.12;
uniform float lip_tint = 0.0;
uniform float lip_roughness = 0.53;
uniform float roughness = 0.58;
uniform float subsurface = 0.28;
uniform float pores = 0.35;
uniform float mottling = 0.16;
uniform float wrinkles = 0.0;
uniform float freckles = 0.0;
uniform float mole_strength = 0.0;
uniform float mole_x = -0.5;
uniform float mole_y = -0.1;
uniform float mole_size = 1.0;
uniform float scar_strength = 0.0;
uniform float scar_x = 0.55;
uniform float scar_y = -0.1;
uniform float scar_length = 1.0;
uniform float scar_width = 1.0;
uniform float scar_angle = 30.0;

// HM08 face atlas is rotated. Positive horizontal position increases UV.y.
vec2 mark_center(float horizontal, float vertical) {
	return vec2(0.875 + vertical * 0.073, 0.518 + horizontal * 0.098);
}

void fragment() {
	vec4 mask = texture(regions, UV);
	vec4 d = texture(details, UV);
	vec3 base = texture(skin_texture, UV).rgb;
	// Retain measured diffuse texture detail; apply pigmentation in linear space.
	vec3 tone_ratio = skin_tone.rgb / max(reference_tone.rgb, vec3(0.003));
	base *= tone_ratio;
	base *= vec3(1.0 + undertone * 0.13, 1.0 + undertone * 0.04, 1.0 - undertone * 0.12);
	base *= 1.0 + (d.b - 0.5) * 0.20 * mottling;
	base = mix(base, base * vec3(1.18, 0.78, 0.76), mask.b * flush);
	// Change pigmentation on lips without discarding existing photographic detail.
	float lip_luminance = dot(base, vec3(0.2126, 0.7152, 0.0722));
	base = mix(base, lip_color.rgb * (0.50 + lip_luminance), mask.r * lip_tint);
	float skin_only = mask.g * (1.0 - max(mask.r, mask.a));
	base = mix(base, freckle_color.rgb, d.r * freckles * skin_only * 0.82);
	base *= 1.0 - d.g * wrinkles * 0.16;
	vec2 mole_offset = (UV - mark_center(mole_x, mole_y)) * vec2(1.0, 0.85);
	float mole = (1.0 - smoothstep(0.0016, 0.0035, length(mole_offset) / mole_size))
		* mole_strength * skin_only;
	base = mix(base, mole_color.rgb, mole * 0.9);
	vec2 scar_offset = UV - mark_center(scar_x, scar_y);
	float angle = radians(scar_angle);
	vec2 scar_axis = vec2(cos(angle), sin(angle));
	vec2 scar = vec2(dot(scar_offset, scar_axis), dot(scar_offset, vec2(-scar_axis.y, scar_axis.x)));
	float taper = 1.0 - smoothstep(0.009, 0.021, abs(scar.x) / scar_length);
	float scar_mask = (1.0 - smoothstep(0.00045, 0.0017, abs(scar.y) / scar_width))
		* taper * scar_strength * skin_only;
	base = mix(base, scar_color.rgb, scar_mask * 0.78);
	vec2 studio_roots = studio_scalp_layers(UV);
	base = apply_groom_overlay(base, UV, d.a, studio_roots);
	ALBEDO = clamp(base, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(mix(roughness + (d.a - 0.5) * 0.14 * pores,
		lip_roughness, mask.r), 0.15, 0.95);
	SPECULAR = 0.36;
	// Dense roots are less skin-like: damp the broad skin highlight and SSS.
	// The directional option remains opt-in through the existing root layer.
	float root_material_weight = studio_roots.x*studio_scalp_detail_strength;
	ROUGHNESS = mix(ROUGHNESS,0.72+0.12*studio_roots.y,0.70*root_material_weight);
	SPECULAR = mix(SPECULAR,0.20,root_material_weight);
	// Tangent-space maps: pore and wrinkle strengths are independent.
	vec3 p = texture(pore_normal, UV * 5.0).rgb * 2.0 - 1.0;
	vec3 w = texture(wrinkle_normal, UV).rgb * 2.0 - 1.0;
	vec3 n = normalize(vec3(p.xy * pores * (1.0 - mask.r * 0.8) + w.xy * wrinkles, 1.0));
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	SSS_STRENGTH = subsurface*(1.0-0.65*root_material_weight);
}
