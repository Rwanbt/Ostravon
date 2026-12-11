// Explicit authored context, in world metres. No UV displacement, extra maps,
// gameplay or inferred geometry. All effects default to zero.
uniform vec4 context_amounts = vec4(0.0); // damp, dirt, moss, runoff
uniform float context_ground_y = 0.0;
uniform float context_damp_height_m : hint_range(0.1, 3.0) = 0.65;
uniform vec3 context_runoff_source = vec3(0.0, 1.65, 0.0);
uniform float context_runoff_width_m : hint_range(0.05, 2.0) = 0.24;
uniform float context_runoff_length_m : hint_range(0.1, 8.0) = 1.4;

float contextual_surface(vec3 p, vec3 world_normal, inout vec3 color, inout vec3 orm) {
	if (dot(context_amounts, vec4(1.0)) <= 0.0) {
		return wetness;
	}
	float height = p.y - context_ground_y;
	float side = 1.0 - smoothstep(0.25, 0.85, abs(world_normal.y));
	float up = smoothstep(0.1, 0.85, world_normal.y);
	float above = smoothstep(-0.15, -0.02, height);
	float patch = variation_noise(p * 2.8);
	float fine = variation_noise(p * 13.0);
	float base = above * (1.0 - smoothstep(context_damp_height_m * 0.2,
		context_damp_height_m * (0.7 + 0.6 * patch), height));
	float ground = up * above * (1.0 - smoothstep(0.03, 0.20, abs(height)));
	float contact = clamp(side * base + ground * smoothstep(0.25, 0.8, patch), 0.0, 1.0);
	vec3 delta = p - context_runoff_source;
	float down = -delta.y;
	float column = length(delta.xz);
	float streak = side * smoothstep(0.0, 0.08, down)
		* (1.0 - smoothstep(context_runoff_length_m * 0.5, context_runoff_length_m, down))
		* (1.0 - smoothstep(context_runoff_width_m * 0.12,
			context_runoff_width_m * (0.65 + 0.35 * patch), column))
		* mix(0.55, 1.0, fine);
	float damp = clamp(context_amounts.x * contact + context_amounts.w * streak * 0.75, 0.0, 1.0);
	float dirt = clamp(context_amounts.y * max(contact * mix(0.3, 0.85, patch), streak), 0.0, 1.0);
	float moss = context_amounts.z * contact * smoothstep(0.40, 0.76, patch)
		* mix(0.55, 1.0, fine);
	// Deposits are diffuse overlays; current adapter restricts this to masonry.
	color = mix(color, color * vec3(0.43, 0.36, 0.27), dirt * 0.65);
	color = mix(color, mix(vec3(0.045, 0.065, 0.018), vec3(0.13, 0.19, 0.045), fine), moss * 0.80);
	orm.g = mix(orm.g, max(orm.g, 0.88), max(dirt, moss) * 0.65);
	// Union of global and local wetness, applied once to the surface.
	return wetness + damp * (1.0 - wetness);
}
