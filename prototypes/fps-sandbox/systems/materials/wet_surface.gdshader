shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D base_color_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_scale : hint_range(0.01, 100.0) = 1.0;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform bool ao_enabled = true;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

// UV contract: coordinates are authored in metres; no implicit world projection.
void fragment() {
	vec2 uv = UV * tile_scale;
	vec3 orm = texture(orm_map, uv).rgb;
	vec3 dry_color = texture(base_color_map, uv).rgb * tint.rgb;
	float dielectric_wetness = wetness * (1.0 - orm.b);
	ALBEDO = dry_color * mix(1.0, 0.62, dielectric_wetness);
	ROUGHNESS = mix(orm.g, max(0.08, orm.g * 0.38), wetness);
	METALLIC = orm.b;
	AO = ao_enabled ? orm.r : 1.0;
	NORMAL_MAP = texture(normal_map, uv).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
}
