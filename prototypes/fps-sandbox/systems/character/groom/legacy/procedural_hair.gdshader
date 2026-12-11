shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, diffuse_burley, specular_schlick_ggx;

uniform sampler2D strand_card : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 root_color : source_color = vec4(0.2,0.12,0.08,1.0);
uniform vec4 tip_color : source_color = vec4(0.3,0.2,0.12,1.0);
uniform float grey_amount = 0.0;
uniform float roughness = 0.48;

void fragment() {
	vec4 card = texture(strand_card, UV);
	vec3 pigment = mix(root_color.rgb, tip_color.rgb, smoothstep(0.1, 1.0, UV.y));
	float grey = smoothstep(1.0-grey_amount-0.06, 1.0-grey_amount+0.06, COLOR.r);
	pigment = mix(pigment, vec3(0.48,0.46,0.43), grey * step(0.001, grey_amount));
	ALBEDO = pigment * (0.50 + card.r * 0.65) * mix(0.8, 1.15, COLOR.g);
	ALPHA = card.a;
	ALPHA_SCISSOR_THRESHOLD = 0.32;
	ROUGHNESS = roughness;
	SPECULAR = 0.1;
}
