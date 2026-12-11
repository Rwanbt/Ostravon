shader_type spatial;

uniform sampler2D bark : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
varying float exposed;

void vertex() {
	exposed = COLOR.r;
}

void fragment() {
	float cut = smoothstep(0.055, 0.105, exposed);
	vec3 bark_color = texture(bark, UV).rgb;
	vec3 grain_color = texture(grain, UV * vec2(2.0, 3.1)).rgb;
	ALBEDO = mix(bark_color, grain_color, cut);
	ROUGHNESS = mix(0.84, 0.69, cut);
	NORMAL_MAP = mix(texture(bark_normal, UV).rgb, vec3(0.5, 0.5, 1.0), cut);
}
