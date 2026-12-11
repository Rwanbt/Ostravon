shader_type spatial;
render_mode cull_back;

uniform sampler2D eye_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 iris_color : source_color = vec4(0.35, 0.48, 0.34, 1.0);
uniform float iris_scale : hint_range(0.85, 1.15) = 1.0;
uniform float pupil_scale : hint_range(0.7, 1.4) = 1.0;

// The CC0 MPFB grey eye atlas has two separate iris islands.
const vec2 CENTER_A = vec2(0.293, 0.702);
const vec2 CENTER_B = vec2(0.706, 0.296);
const float IRIS = 0.116;
const float PUPIL = 0.032;
const float OUTER = 0.205;

void fragment() {
	vec2 center = distance(UV, CENTER_A) < distance(UV, CENTER_B) ? CENTER_A : CENTER_B;
	vec2 offset = UV - center;
	float radius = length(offset);
	float iris_radius = IRIS * iris_scale;
	float pupil_radius = PUPIL * pupil_scale;
	float mapped = radius;
	if (radius < pupil_radius) {
		mapped = radius / pupil_radius * PUPIL;
	} else if (radius < iris_radius) {
		mapped = mix(PUPIL, IRIS, (radius - pupil_radius) / (iris_radius - pupil_radius));
	} else if (radius < OUTER) {
		mapped = mix(IRIS, OUTER, (radius - iris_radius) / (OUTER - iris_radius));
	}
	vec2 sample_uv = center + offset * (mapped / max(radius, 0.00001));
	vec4 source = texture(eye_texture, sample_uv);
	// The separate clear cornea island has zero alpha. Rendering it opaque
	// occludes the textured iris underneath.
	if (source.a < 0.5) {
		discard;
	}
	vec3 base = source.rgb;
	float mask = smoothstep(PUPIL, PUPIL + 0.009, mapped) * (1.0 - smoothstep(IRIS - 0.009, IRIS + 0.002, mapped));
	float detail = dot(base, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = mix(base, iris_color.rgb * (0.32 + 1.4 * detail), mask);
	ROUGHNESS = 0.24;
	SPECULAR = 0.5;
}
