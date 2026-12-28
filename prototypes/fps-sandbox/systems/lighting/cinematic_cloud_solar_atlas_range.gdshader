shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Second bake pass: R = depth, G/B = min/max over the texel and its four
// periodic neighbours. Border texels map to their wrapped interior twin.
uniform sampler2D depth_atlas : filter_nearest, repeat_disable;
uniform float solar_page_resolution = 256.0;
uniform float solar_slices = 17.0;
uniform float solar_columns = 5.0;

float page_depth(vec2 tile, vec2 q) {
	q = mod(q, solar_page_resolution);
	return texelFetch(depth_atlas, ivec2(tile * (solar_page_resolution + 2.0) + q + 1.0), 0).r;
}

void fragment() {
	vec2 pixel = floor(FRAGCOORD.xy);
	float tile_size = solar_page_resolution + 2.0;
	vec2 tile = floor(pixel / tile_size);
	vec3 result = vec3(0.0);
	if (tile.x + tile.y * solar_columns < solar_slices) {
		vec2 q = mod(mod(pixel, tile_size) - 1.0, solar_page_resolution);
		float d = page_depth(tile, q);
		float a = page_depth(tile, q + vec2(1.0, 0.0));
		float b = page_depth(tile, q - vec2(1.0, 0.0));
		float c = page_depth(tile, q + vec2(0.0, 1.0));
		float e = page_depth(tile, q - vec2(0.0, 1.0));
		result = vec3(d, min(d, min(min(a, b), min(c, e))), max(d, max(max(a, b), max(c, e))));
	}
	COLOR = vec4(result, 1.0);
}
