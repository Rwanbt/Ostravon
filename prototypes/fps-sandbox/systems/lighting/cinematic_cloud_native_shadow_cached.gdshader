shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
// Specialized for a published optical tile and casters below the slab.
// The controller must retain the general shader when these conditions fail.
uniform sampler2D cloud_projection : repeat_enable, filter_linear;
uniform vec3 cloud_projection_sun=vec3(0.0);
uniform vec3 cloud_sun_direction=vec3(0.0,1.0,0.0);
uniform float cloud_base_m=160.0;
uniform float cloud_period_m=1600.0;
uniform vec2 cloud_phase=vec2(0.0);
uniform bool cloud_soft_projection=false;
varying vec2 projected_uv;
void vertex() {
	vec3 world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	vec3 baked_sun=dot(cloud_projection_sun,cloud_projection_sun)>0.1 ? cloud_projection_sun : cloud_sun_direction;
	projected_uv=(world_position.xz+baked_sun.xz*(cloud_base_m-world_position.y)/max(baked_sun.y,0.05))/cloud_period_m+cloud_phase;
}
void fragment() {
	float opacity=textureLod(cloud_projection,projected_uv,0.0).r;
	float threshold=0.5;
	if (cloud_soft_projection) {
		vec2 cell=floor((projected_uv-cloud_phase)*cloud_period_m*2.0);
		threshold=fract(52.9829189*fract(dot(cell,vec2(0.06711056,0.00583715))));
	}
	ALPHA=(cloud_soft_projection ? opacity>threshold : opacity>=threshold) ? 1.0 : 0.0;
	ALPHA_SCISSOR_THRESHOLD=0.5;
	ALBEDO=vec3(1.0);
}
