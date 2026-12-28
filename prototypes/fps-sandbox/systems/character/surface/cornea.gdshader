shader_type spatial;
render_mode blend_add, cull_back, depth_draw_never, ambient_light_disabled;

// Wet clear shell over the iris: it only adds the sharp light reflections.
uniform sampler2D eye_texture : source_color, filter_linear_mipmap, repeat_disable;

void fragment() {
	if (texture(eye_texture, UV).a >= 0.5) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ROUGHNESS = 0.045;
	SPECULAR = 0.55;
}
