shader_type spatial;
render_mode cull_back;

// Procedural eye on the CC0 MPFB eye topology. Refraction and iris structure
// follow techniques seen in Humanoit (MIT); no code or maps are taken from it.
uniform sampler2D eye_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 iris_color : source_color = vec4(0.35, 0.48, 0.34, 1.0);
uniform float iris_scale : hint_range(0.85, 1.15) = 1.0;
uniform float pupil_scale : hint_range(0.7, 1.4) = 1.0;
// Depth of the iris plane under the cornea, in UV units.
uniform float anterior_depth : hint_range(0.0, 0.08) = 0.032;

// The CC0 MPFB grey eye atlas has two separate iris islands.
const vec2 CENTER_A = vec2(0.293, 0.702);
const vec2 CENTER_B = vec2(0.706, 0.296);
const float IRIS = 0.116;
const float PUPIL = 0.032;

varying vec3 model_normal;

void vertex() {
	model_normal = NORMAL;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0)), f.x), f.y);
}

// Noise sampled on a circle so the fibres have no angular seam.
float fibres(vec2 direction, float count, float radial) {
	return value_noise(direction * count + vec2(radial, radial * 0.7));
}

void fragment() {
	// The separate clear cornea island has zero alpha and is drawn by the next pass.
	if (texture(eye_texture, UV).a < 0.5) {
		discard;
	}
	vec2 center = distance(UV, CENTER_A) < distance(UV, CENTER_B) ? CENTER_A : CENTER_B;
	vec2 offset = UV - center;
	float iris_radius = IRIS * iris_scale;
	vec3 view_tangent = normalize(vec3(dot(VIEW, TANGENT), -dot(VIEW, BINORMAL), dot(VIEW, NORMAL)));
	float cornea = 1.0 - smoothstep(iris_radius * 0.9, iris_radius * 1.12, length(offset));
	// Fade the refraction at grazing angles, where a flat offset slits the pupil.
	cornea *= smoothstep(0.25, 0.8, view_tangent.z);
	offset -= view_tangent.xy / max(view_tangent.z, 0.35) * anterior_depth * cornea;

	float radius = length(offset);
	float r = radius / iris_radius;
	vec2 direction = offset / max(radius, 0.00001);
	float pupil = PUPIL * pupil_scale / iris_radius;
	// 0 at the pupil margin, 1 at the limbus: fibres stretch as the pupil changes.
	float ring = clamp((r - pupil) / (1.0 - pupil), 0.0, 1.0);

	float wobble = value_noise(direction * 5.0 + vec2(ring * 6.0));
	float coarse = fibres(direction, 17.0, ring * 3.0 + wobble);
	float fine = fibres(direction, 43.0, ring * 7.0 + wobble * 2.0);
	float grain = fibres(direction, 90.0, ring * 26.0);
	float strands = coarse * 0.45 + fine * 0.38 + grain * 0.17;
	float collar_at = 0.34 + 0.11 * (fibres(direction, 9.0, 2.0) - 0.5);
	float collar = exp(-pow((ring - collar_at) / 0.07, 2.0));
	float crypts = smoothstep(0.62, 0.86, value_noise(direction * 14.0 + vec2(ring * 9.0)))
		* smoothstep(collar_at, collar_at + 0.12, ring) * (1.0 - smoothstep(0.65, 0.85, ring));

	vec3 base = iris_color.rgb;
	// Warmer pigment gathers around the pupil, whatever the chosen colour.
	// Cool irises keep only a faint amber ring.
	float coolness = smoothstep(0.0, 0.12, base.b - base.r);
	// Never brighter than the chosen colour, or dark eyes glow around the pupil.
	vec3 warm = min(mix(base, vec3(0.23, 0.11, 0.025), mix(0.65, 0.22, coolness)), base * 1.35 + vec3(0.004));
	vec3 iris = mix(warm, base, smoothstep(0.12, 0.55, ring + (strands - 0.5) * 0.5));
	iris *= 0.34 + 0.8 * smoothstep(0.2, 0.85, strands);
	iris = mix(iris, iris * 1.45 + vec3(0.012), collar * 0.5);
	iris *= 1.0 - 0.55 * crypts;
	iris *= 1.0 - 0.82 * smoothstep(0.74, 1.0, ring);
	iris = mix(vec3(0.008, 0.005, 0.004), iris, smoothstep(0.0, 0.07, r - pupil));

	float out_of_iris = clamp((radius - iris_radius) / 0.09, 0.0, 1.0);
	vec3 white = vec3(0.42, 0.37, 0.34) * (0.93 + 0.14 * value_noise(UV * 38.0));
	white = mix(white, vec3(0.34, 0.18, 0.15), smoothstep(0.25, 1.0, out_of_iris) * 0.7);
	// Thin meandering vessels, denser away from the iris.
	float wander = value_noise(UV * 55.0) * 2.4;
	float vessel = 1.0 - smoothstep(0.0, 0.11, abs(value_noise(direction * 11.0 + vec2(radius * 14.0 + wander, wander)) - 0.5));
	white = mix(white, vec3(0.36, 0.08, 0.065), vessel * smoothstep(0.1, 0.8, out_of_iris) * 0.55);

	float limbus = smoothstep(0.9, 1.09, r);
	vec3 color = mix(iris, white, limbus);
	color = mix(color, color * 0.62, exp(-pow((r - 1.0) / 0.09, 2.0)));

	// The lids shade the top of the globe and both corners.
	vec3 n = normalize(model_normal);
	float lid = smoothstep(-0.04, 0.34, n.y) * 0.68 + smoothstep(-0.16, -0.4, n.y) * 0.2
		+ smoothstep(0.3, 0.75, abs(n.x)) * 0.32;
	color *= 1.0 - clamp(lid, 0.0, 0.75);

	ALBEDO = color;
	ROUGHNESS = mix(0.14, 0.24, limbus);
	SPECULAR = 0.35;
}
