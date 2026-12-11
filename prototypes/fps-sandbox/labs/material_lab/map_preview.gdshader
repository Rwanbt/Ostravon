shader_type canvas_item;

uniform float tile_count : hint_range(1.0, 8.0) = 1.0;
uniform int channel : hint_range(0, 4) = 0;

void fragment() {
	vec2 uv = UV * tile_count;
	vec4 value = textureGrad(TEXTURE, uv, dFdx(uv), dFdy(uv));
	if (channel == 1) {
		value.rgb = vec3(value.r);
	} else if (channel == 2) {
		value.rgb = vec3(value.g);
	} else if (channel == 3) {
		value.rgb = vec3(value.b);
	} else if (channel == 4) {
		vec2 xy = value.rg * 2.0 - 1.0;
		value.b = sqrt(max(0.0, 1.0 - dot(xy, xy))) * 0.5 + 0.5;
	}
	COLOR = vec4(value.rgb, 1.0);
}
