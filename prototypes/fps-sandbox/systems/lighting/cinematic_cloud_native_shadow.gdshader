shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform sampler2D cloud_field : repeat_enable, filter_linear;
uniform float cloud_period_m = 1600.0;
uniform float cloud_altitude_m = 210.0;
uniform vec3 cloud_sun_direction = vec3(0.0, 1.0, 0.0);
uniform vec2 cloud_phase = vec2(0.0);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.43;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Intersect the actual cloud plane from this proxy, preserving the sun ray.
	vec2 projected = world_position.xz + cloud_sun_direction.xz *
		(cloud_altitude_m - world_position.y) / max(cloud_sun_direction.y, 0.05);
	float density = textureLod(cloud_field, projected / cloud_period_m + cloud_phase, 0.0).r;
	float threshold = 1.0 - cloud_coverage + 0.06;
	ALPHA = cloud_sun_direction.y > 0.05 && world_position.y < cloud_altitude_m &&
		density >= threshold ? 1.0 : 0.0;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = vec3(1.0);
}
