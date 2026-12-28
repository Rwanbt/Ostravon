shader_type canvas_item;
render_mode unshaded, blend_disabled;
// First bake pass: optical depth toward the sun for every atlas page (height
// slice) at zero wind phase. One wrapped texel on each page edge keeps linear
// sampling continuous across the periodic seam.
uniform sampler2D cloud_field : repeat_enable, filter_linear, hint_default_black;
uniform float cloud_period_m = 1600.0;
uniform float cloud_base_m = 120.0;
uniform float cloud_thickness_m = 70.0;
uniform float cloud_coverage = 0.5;
uniform float cloud_strength = 1.0;
uniform vec3 cloud_sun_direction = vec3(0.0, 1.0, 0.0);
uniform sampler3D cloud_volume : repeat_enable, filter_linear;
uniform bool cloud_sculpted_volume = true;
uniform float solar_page_resolution = 256.0;
uniform float solar_slices = 17.0;
uniform float solar_columns = 5.0;
const vec2 cloud_phase = vec2(0.0);
#include "res://systems/lighting/cinematic_cloud_density.gdshaderinc"

void fragment() {
	vec2 pixel = floor(FRAGCOORD.xy);
	float tile_size = solar_page_resolution + 2.0;
	vec2 tile = floor(pixel / tile_size);
	float slice = tile.x + tile.y * solar_columns;
	float depth = 0.0;
	if (slice < solar_slices) {
		vec2 uv = (mod(pixel, tile_size) - 0.5) / solar_page_resolution;
		float h = slice / (solar_slices - 1.0);
		vec3 position = vec3(uv.x * cloud_period_m, cloud_base_m + h * cloud_thickness_m, uv.y * cloud_period_m);
		float light = cloud_sculpted_sun_transmission(position, normalize(cloud_sun_direction), cloud_thickness_m, cloud_strength);
		depth = -log(max(light, 0.00000001));
	}
	COLOR = vec4(vec3(depth), 1.0);
}
