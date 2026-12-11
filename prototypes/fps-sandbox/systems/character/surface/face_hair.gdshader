shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

uniform sampler2D strand_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 strand_color : source_color = vec4(0.2, 0.13, 0.09, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 source = texture(strand_texture, UV);
	ALBEDO = strand_color.rgb * mix(0.72, 1.0, source.r);
	ALPHA = source.a * opacity;
	ROUGHNESS = 0.78;
}
