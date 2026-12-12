shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
// Rigid ellipsoid proxy, not captured per-pixel hair depth. The actual
// depth test against opaque scene geometry remains enabled.
uniform sampler2D hair_atlas : source_color, filter_linear, repeat_disable;
uniform vec4 atlas_rect;
uniform int alpha_mode = 0;
uniform bool depth_proxy_enabled = true;
uniform vec3 hair_center;
uniform vec3 proxy_center;
uniform vec3 proxy_radii;
uniform vec3 view_right;
uniform vec3 view_up;
uniform vec3 view_direction;
uniform float diameter_m;

void fragment() {
	vec2 texcoord = atlas_rect.xy + UV * atlas_rect.zw;
	vec4 rgba = texture(hair_atlas, texcoord);
	if (rgba.a <= 0.0) {
		discard;
	}
	// Input association is explicit: 0 = straight, 1 = premultiplied in
	// sampled linear RGB. Native viewport readback is not calibrated.
	ALBEDO = alpha_mode == 1 ? clamp(rgba.rgb / max(rgba.a, 0.0001), vec3(0.0), vec3(1.0)) : rgba.rgb;
	ALPHA = rgba.a;
	float offset = 0.0;
	if (depth_proxy_enabled) {
		vec3 point = hair_center + diameter_m * ((UV.x - 0.5) * view_right + (0.5 - UV.y) * view_up);
		vec3 origin = (point - proxy_center) / proxy_radii;
		vec3 direction = view_direction / proxy_radii;
		float a = dot(direction, direction);
		float b = dot(origin, direction);
		float c = dot(origin, origin) - 1.0;
		float discriminant = b*b - a*c;
		// Front intersection; pixels outside the ellipsoid retain plane depth.
		if (discriminant >= 0.0) {
			offset = (-b + sqrt(discriminant)) / a;
		}
	}
	vec3 view_point = VERTEX + (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, offset, 0.0)).xyz;
	vec4 clip = PROJECTION_MATRIX * vec4(view_point, 1.0);
	// Forward+ uses Vulkan [0,1] clip depth (including reversed Z).
	DEPTH = clamp(clip.z / clip.w, 0.0, 1.0);
}
