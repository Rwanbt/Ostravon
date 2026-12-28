shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, sss_mode_skin;

uniform sampler2D lip_relief : filter_linear_mipmap, repeat_disable;
uniform sampler2D skin_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D regions : filter_linear_mipmap, repeat_disable;
uniform sampler2D details : filter_linear_mipmap, repeat_disable;
uniform sampler2D pore_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D wrinkle_normal : hint_normal, filter_linear_mipmap, repeat_disable;
// RG normal, B albedo factor, A roughness offset; see generate_face_detail.py.
uniform sampler2D face_detail : filter_linear_mipmap_anisotropic, repeat_disable;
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
const float DEFAULT_PORES = 0.35;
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

vec2 cell_jitter(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xx + p.yz) * p.zy);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cell_jitter(i).x, cell_jitter(i + vec2(1.0, 0.0)).x, f.x),
		mix(cell_jitter(i + vec2(0.0, 1.0)).x, cell_jitter(i + vec2(1.0)).x, f.x), f.y);
}

// Rounds the pointed top of both ears at draw time. The canonical mesh cannot be
// edited: saved grooms are bound to its digest. Entries are (uv, lift in metres)
// for the rim vertices of the HM08 atlas.
uniform float ear_rounding = 1.0;
const int EAR_RIM_COUNT = 10;
const vec3 EAR_RIM[EAR_RIM_COUNT] = {
	vec3(0.83113, 0.371852, -0.0012),
	vec3(0.833894, 0.36814, 0.0004),
	vec3(0.832748, 0.371941, 0.001),
	vec3(0.834633, 0.368986, 0.0006),
	vec3(0.836252, 0.367842, 0.0007),
	vec3(0.83113, 0.661813, -0.0012),
	vec3(0.833894, 0.665525, 0.0004),
	vec3(0.832748, 0.661724, 0.001),
	vec3(0.834633, 0.664679, 0.0006),
	vec3(0.836252, 0.665822, 0.0007)
};

uniform sampler2D displacement : filter_nearest;
uniform sampler2D normal_shift : filter_nearest;
uniform float blink;
void vertex(){
	ivec2 cell=ivec2(VERTEX_ID%256,VERTEX_ID/256);
	vec3 delta=texelFetch(displacement,cell,0).xyz;
	float amount=blink*0.68;
	VERTEX+=delta*amount;
	NORMAL=normalize(NORMAL+texelFetch(normal_shift,cell,0).xyz*amount);

	float span = 1.0 - smoothstep(0.023,0.028,abs(UV.y-0.51684));
	float top = smoothstep(0.897,0.903,UV.x)*(1.0-smoothstep(0.906,0.9085,UV.x));
	float bottom = smoothstep(0.9095,0.912,UV.x)*(1.0-smoothstep(0.914,0.920,UV.x));
	float corner = smoothstep(0.009,0.016,abs(UV.y-0.51684));
	VERTEX.y += span*(1.0+corner*0.68)*(bottom*0.00065-top*0.00045);
	for (int i = 0; i < EAR_RIM_COUNT; i++) {
		if (distance(UV, EAR_RIM[i].xy) < 0.00005) {
			VERTEX.y += EAR_RIM[i].z * ear_rounding;
			break;
		}
	}
}

// HM08 face atlas: UV.x grows from forehead to chin, UV.y across the face.
float face_zone(vec2 uv, float down, float side, vec2 size) {
	vec2 offset = vec2(uv.x - down, abs(uv.y - 0.518) - side) / size;
	return exp(-dot(offset, offset));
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
	// Uneven blood and melanin keep skin from reading as painted plastic.
	float blood = value_noise(UV * 55.0) * 0.65 + value_noise(UV * 170.0) * 0.35;
	float melanin = value_noise(UV * 95.0 + 7.0) * 0.6 + value_noise(UV * 330.0) * 0.4;
	base *= mix(vec3(1.0), vec3(1.05, 0.9, 0.88), smoothstep(0.42, 0.78, blood));
	base *= 1.0 - 0.09 * smoothstep(0.5, 0.82, melanin);
	// Facial colour zones: thin skin over vessels, bone or follicles.
	float nose = face_zone(UV, 0.869, 0.0, vec2(0.012, 0.012));
	float cheeks = face_zone(UV, 0.868, 0.034, vec2(0.016, 0.018));
	float under_eyes = face_zone(UV, 0.851, 0.031, vec2(0.006, 0.014));
	float lids = face_zone(UV, 0.831, 0.031, vec2(0.006, 0.014));
	float forehead = face_zone(UV, 0.780, 0.0, vec2(0.030, 0.050));
	float jaw = face_zone(UV, 0.945, 0.020, vec2(0.022, 0.034));
	float nostrils = face_zone(UV, 0.881, 0.013, vec2(0.006, 0.007));
	float flush_zone = clamp(nose * 0.8 + cheeks * 0.7 + nostrils, 0.0, 1.0) * (1.0 - mask.r);
	base *= mix(vec3(1.0), vec3(1.04, 0.86, 0.84), flush_zone * (0.45 + blood * 0.55));
	base *= mix(vec3(1.0), vec3(0.9, 0.85, 0.92), under_eyes * 0.75);
	base *= mix(vec3(1.0), vec3(0.93, 0.82, 0.83), lids * 0.7);
	base *= mix(vec3(1.0), vec3(1.035, 1.0, 0.9), forehead * 0.7);
	base *= mix(vec3(1.0), vec3(0.91, 0.93, 0.93), jaw * (1.0 - mask.r) * 0.8);
	// The baked map only covers the face; elsewhere the tiled pore normal applies.
	vec2 face_uv = (UV - vec2(0.72, 0.388)) / 0.26;
	vec2 inside = smoothstep(vec2(0.0), vec2(0.03), face_uv) * smoothstep(vec2(0.0), vec2(0.03), 1.0 - face_uv);
	float face_weight = inside.x * inside.y;
	vec4 baked = mix(vec4(0.5), texture(face_detail, face_uv), face_weight);
	float detail_scale = pores / DEFAULT_PORES;
	float skin_area = 1.0 - mask.r;
	base *= 1.0 + (baked.b - 0.5) * clamp(detail_scale, 0.0, 1.5);
	float blemish = smoothstep(0.8, 0.93, value_noise(UV * 410.0 + 3.0)) * skin_area;
	base *= mix(vec3(1.0), vec3(0.93, 0.8, 0.78), blemish * 0.25);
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
	vec2 lip_uv = vec2((UV.y-0.51684)/0.056+0.5,(UV.x-0.9085)/0.031+0.5);
	vec4 relief = texture(lip_relief,lip_uv);
	base *= 1.0 - mask.r*(relief.g-0.502)*0.32;
	ALBEDO = clamp(base, vec3(0.0), vec3(1.0));
	float skin_roughness = roughness - 0.04 - nose * 0.07 + under_eyes * 0.04
		+ (d.a - 0.5) * 0.14 * pores * (1.0 - face_weight)
		+ (baked.a - 0.5) * clamp(detail_scale, 0.0, 1.5);
	float lip_surface = (relief.b-0.502)*0.22-relief.a*0.095+lip_roughness - 0.06 + (baked.a - 0.5);
	ROUGHNESS = clamp(mix(skin_roughness, lip_surface, mask.r), 0.15, 0.95);
	SPECULAR = 0.35;
	// Dense roots are less skin-like: damp the broad skin highlight and SSS.
	// The directional option remains opt-in through the existing root layer.
	float root_material_weight = studio_roots.x*studio_scalp_detail_strength;
	ROUGHNESS = mix(ROUGHNESS,0.72+0.12*studio_roots.y,0.70*root_material_weight);
	SPECULAR = mix(SPECULAR,0.20,root_material_weight);
	// Tangent-space maps: pore and wrinkle strengths are independent.
	vec3 p = texture(pore_normal, UV * 5.0).rgb * 2.0 - 1.0;
	vec3 w = texture(wrinkle_normal, UV).rgb * 2.0 - 1.0;
	vec3 n = normalize(vec3(p.xy * pores * (1.0 - mask.r * 0.8) + w.xy * wrinkles, 1.0));
	n.xy = mix(n.xy, w.xy * wrinkles + (baked.rg * 2.0 - 1.0) * detail_scale, face_weight);
	vec2 step_uv = vec2(1.0/512.0,1.0/256.0);
	vec2 slope = vec2(texture(lip_relief,lip_uv-vec2(step_uv.x,0)).r-texture(lip_relief,lip_uv+vec2(step_uv.x,0)).r,texture(lip_relief,lip_uv-vec2(0,step_uv.y)).r-texture(lip_relief,lip_uv+vec2(0,step_uv.y)).r);
	n.xy += slope.yx * mask.r * 0.26;
	n = normalize(n);
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	SSS_STRENGTH = subsurface*(1.0-0.65*root_material_weight);
	// Back light bleeds red through thin parts such as ears and nostrils.
	SSS_TRANSMITTANCE_COLOR = vec4(0.9, 0.22, 0.12, 1.0);
	SSS_TRANSMITTANCE_DEPTH = 0.016 * subsurface / 0.28;
	SSS_TRANSMITTANCE_BOOST = 0.0;
}
