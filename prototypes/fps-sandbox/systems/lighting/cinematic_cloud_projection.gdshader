shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D cloud_field : repeat_enable, filter_linear;
uniform sampler3D cloud_volume : repeat_enable, filter_linear;
uniform float cloud_period_m=1600.0;
uniform float cloud_base_m=160.0;
uniform float cloud_thickness_m=100.0;
uniform float cloud_coverage=0.43;
uniform vec3 cloud_sun_direction=vec3(0.0,1.0,0.0);
uniform vec2 cloud_strip=vec2(0.0,1.0);
// Wind is deliberately excluded from the bake; receivers translate UVs.
const vec2 cloud_phase=vec2(0.0);
uniform bool cloud_sculpted_volume = false;
#include "res://systems/lighting/cinematic_cloud_density.gdshaderinc"
void fragment() {
	vec3 sun=cloud_sun_direction;
	vec3 entry=vec3(UV.x*cloud_period_m,cloud_base_m,(cloud_strip.x+UV.y*cloud_strip.y)*cloud_period_m);
	float depth=cloud_solar_optical_depth(entry,sun,10000.0);
	float opacity=1.0-exp(-depth);
	COLOR=vec4(vec3(opacity),1.0);
}
