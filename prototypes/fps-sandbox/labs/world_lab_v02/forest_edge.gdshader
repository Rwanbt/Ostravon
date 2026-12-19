shader_type spatial;
render_mode cull_disabled, specular_disabled, world_vertex_coords;

// Travelling gusts bend the upper vertices along a shared wind axis; COLOR.a
// carries the per-vertex wind weight (0 at the root, 1 at frond and blade tips).
uniform vec3 wind_direction = vec3(0.80, 0.0, 0.60);
uniform float wind_strength = 0.085;
uniform float wind_speed = 1.15;
uniform float gust_speed = 0.42;
uniform float gust_scale = 0.16;
uniform float flutter_speed = 3.1;
uniform float flutter_strength = 0.016;

varying float plant_tint;

void vertex() {
	vec2 wind = normalize(wind_direction.xz);
	vec2 root = MODEL_MATRIX[3].xz;
	float hash = fract(sin(dot(root, vec2(12.9898, 78.233))) * 43758.5453);
	plant_tint = hash;
	float weight = COLOR.a;
	float phase = dot(root, vec2(0.37, 0.23)) + hash * 1.7;
	float gust = sin(dot(VERTEX.xz, wind) * gust_scale - TIME * gust_speed
		+ 0.45 * sin(phase * 0.6));
	gust = gust * 0.5 + 0.5;
	float sway = sin(TIME * wind_speed + phase + dot(VERTEX.xz, wind) * 0.55);
	float flutter = sin(TIME * flutter_speed + phase * 2.3 + VERTEX.x * 2.4 + VERTEX.z * 1.9);
	float bend = weight * wind_strength * (0.30 + 0.70 * gust) * (0.55 + 0.45 * sway)
		+ weight * weight * flutter * flutter_strength;
	VERTEX.xz += wind * bend;
	VERTEX.y -= weight * weight * abs(bend) * 0.45;
}

void fragment() {
	float brightness = mix(0.58, 0.84, plant_tint);
	vec3 tint = mix(vec3(0.90, 1.0, 0.88), vec3(1.0, 0.98, 0.86), fract(plant_tint * 5.7));
	ALBEDO = COLOR.rgb * brightness * tint;
	ROUGHNESS = 0.95;
	BACKLIGHT = COLOR.rgb * 0.10;
}
