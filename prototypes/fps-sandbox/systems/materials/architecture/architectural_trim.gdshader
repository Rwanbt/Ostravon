shader_type spatial;
#include "res://systems/lighting/cinematic_cold.gdshaderinc"
#include "res://systems/materials/architecture/climate_wetness.gdshaderinc"

uniform sampler2D trim_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D trim_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D trim_orm : filter_linear_mipmap, repeat_enable;

void fragment() {
	// Keep the full bilinear footprint inside the padded row, even at distance.
	// U remains unwrapped for derivatives and repeats in the hardware sampler.
	vec2 dimensions = vec2(textureSize(trim_albedo, 0));
	vec2 du = dFdx(UV * dimensions);
	vec2 dv = dFdy(UV * dimensions);
	float footprint_lod = log2(max(max(length(du), length(dv)), 1.0));
	float lod = clamp(footprint_lod, 0.0, 4.0);
	// Beyond the protected mip range, fade to the generated linear row means.
	// Sampling higher compressed mips could mix both materials in one block.
	float distant = smoothstep(4.0, 7.0, footprint_lod);
	vec3 row_mean = UV.y < 0.5 ? vec3(0.27316, 0.24226, 0.18684) : vec3(0.12562, 0.14691, 0.14691);
	ALBEDO = mix(textureLod(trim_albedo, UV, lod).rgb, row_mean, distant);
	vec2 xy = textureLod(trim_normal, UV, lod).rg * 2.0 - 1.0;
	xy *= 1.0 - distant;
	vec3 normal = normalize(vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0))));
	NORMAL_MAP = normal * 0.5 + 0.5;
	vec3 orm = mix(textureLod(trim_orm, UV, lod).rgb, vec3(0.9952, 0.72155, 0.0), distant);
	AO = orm.r;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	if (climate_wetness > 0.0) {
		vec3 world_p=(INV_VIEW_MATRIX*vec4(VERTEX,1.0)).xyz;
		vec3 world_n=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
		float film=climate_local_film(world_p,world_n);
		vec3 response=climate_film_response(film,ROUGHNESS,METALLIC);
		ALBEDO*=response.x;
		ROUGHNESS=response.y;
		NORMAL_MAP_DEPTH*=response.z;
	}
	if (dot(cold_cover,cold_cover)>0.0) {
		vec3 m=cold_masks((INV_VIEW_MATRIX*vec4(VERTEX,1.0)).xyz,normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz));
		ALBEDO=cold_albedo(ALBEDO,m);
		ROUGHNESS=cold_roughness(ROUGHNESS,m);
		METALLIC*=1.0-max(m.x,m.y*0.7);
		NORMAL_MAP_DEPTH*=1.0-0.65*m.x;
	}
}
