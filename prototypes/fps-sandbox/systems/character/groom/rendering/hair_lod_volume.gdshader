shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, blend_mix, shadows_disabled;

// Experimental isotropic complement to opaque retained fibers. The texture
// encodes full-source tau per cell; the missing fraction assumes uniform
// thinning. No directional scattering, multiple scattering or exact subset.
uniform sampler3D density_volume : filter_linear, repeat_disable;
uniform sampler2D opaque_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 volume_size = vec3(1.0);
uniform float density_decode = 4.0;
uniform float density_cell_m = 0.01;
uniform float missing_fraction : hint_range(0.0, 1.0) = 0.0;
uniform vec4 pigment : source_color = vec4(0.15, 0.08, 0.04, 1.0);
uniform int ray_steps : hint_range(8, 32, 1) = 32;

vec3 unproject_view(vec2 uv, float depth, mat4 inv_projection) {
	// Forward+ uses Vulkan NDC z in [0,1], with reverse Z (near=1).
	vec4 view = inv_projection * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return view.xyz / view.w;
}

vec2 ray_box(vec3 origin, vec3 direction, vec3 half_extent) {
	float entry = 0.0;
	float exit_distance = 1e20;
	for (int axis = 0; axis < 3; axis++) {
		float component = direction[axis];
		if (abs(component) < 1e-8) {
			if (abs(origin[axis]) > half_extent[axis]) {
				return vec2(1.0, 0.0);
			}
		} else {
			float a = (-half_extent[axis] - origin[axis]) / component;
			float b = (half_extent[axis] - origin[axis]) / component;
			entry = max(entry, min(a, b));
			exit_distance = min(exit_distance, max(a, b));
		}
	}
	return vec2(entry, exit_distance);
}

void fragment() {
	if (missing_fraction <= 0.0) {
		discard;
	}
	// Reconstruct from the near plane, not the camera position. This works
	// with orthographic cameras, cameras inside the box and near-plane cuts.
	mat4 view_to_local = inverse(MODEL_MATRIX) * INV_VIEW_MATRIX;
	vec3 near_view = unproject_view(SCREEN_UV, 1.0, INV_PROJECTION_MATRIX);
	vec3 mid_view = unproject_view(SCREEN_UV, 0.5, INV_PROJECTION_MATRIX);
	vec3 origin = (view_to_local * vec4(near_view, 1.0)).xyz;
	vec3 direction = normalize((view_to_local * vec4(mid_view - near_view, 0.0)).xyz);
	vec2 interval = ray_box(origin, direction, volume_size * 0.5);

	float raw_depth = texture(opaque_depth, SCREEN_UV).r;
	if (raw_depth > 0.0) {
		vec3 opaque_view = unproject_view(SCREEN_UV, raw_depth, INV_PROJECTION_MATRIX);
		vec3 opaque_local = (view_to_local * vec4(opaque_view, 1.0)).xyz;
		// In local meters along this ray. Stops at scalp, retained opaque
		// fibers and scene geometry without relying on the proxy box depth.
		interval.y = min(interval.y, dot(opaque_local - origin, direction));
	}
	float path_length = interval.y - interval.x;
	if (path_length <= 0.0) {
		discard;
	}
	int steps = clamp(ray_steps, 8, 32);
	float ds = path_length / float(steps);
	float optical_depth = 0.0;
	float factor = missing_fraction * density_decode * ds / max(density_cell_m, 1e-8);
	for (int i = 0; i < 32; i++) {
		if (i >= steps) {
			break;
		}
		float distance_along_ray = interval.x + (float(i) + 0.5) * ds;
		vec3 local = origin + direction * distance_along_ray;
		vec3 uvw = local / volume_size + vec3(0.5);
		optical_depth += max(texture(density_volume, uvw).r, 0.0) * factor;
	}
	// Constant approximate radiance: straight alpha with blend_mix, so
	// Godot applies the integrated opacity once rather than twice.
	ALBEDO = pigment.rgb;
	ALPHA = 1.0 - exp(-min(optical_depth, 16.0));
}
