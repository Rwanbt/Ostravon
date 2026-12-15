#include "res://systems/lighting/cinematic_cold.gdshaderinc"
#include "res://systems/lighting/cinematic_colonization.gdshaderinc"
#include "res://systems/materials/architecture/climate_wetness.gdshaderinc"

// Limited to opaque, single-layer ORM materials in the review scene.
uniform sampler2D orm_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_packed : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_flow : hint_anisotropy, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 orm_tint : source_color = vec4(1.0);
uniform vec3 orm_scale = vec3(1.0);
uniform vec3 orm_offset = vec3(0.0);
uniform bool orm_triplanar = false;
uniform float orm_sharpness = 1.0;
uniform bool orm_vertex_color = false;
uniform bool orm_ao = true;
uniform float orm_ao_light = 0.0;
uniform float orm_normal_strength = 1.0;
uniform float orm_specular = 0.5;
uniform float orm_anisotropy = 0.0;
varying vec3 terrain_world_position;
varying vec3 orm_tri_weights;
varying vec3 orm_tri_position;
varying vec3 bio_local_position;
varying flat float bio_seed;
// Fragment-to-light varyings: final normal-map frame is reconstructed in light().
varying vec3 orm_axis_view;
varying float orm_aniso_amount;

void vertex() {
	terrain_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	bio_local_position=VERTEX;
	bio_seed=cold_hash(floor(MODEL_MATRIX[3].xyz*32.0));
	if (orm_triplanar) {
		vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
		vec3 a = abs(n);
		vec3 axis = a.x >= max(a.y,a.z) ? vec3(0.0,0.0,-1.0) : vec3(1.0,0.0,0.0);
		float side = a.x >= max(a.y,a.z) ? sign(n.x) : (a.y >= a.z ? sign(n.y) : sign(n.z));
		vec3 t = normalize(axis - n * dot(n,axis));
		TANGENT = inverse(MODEL_NORMAL_MATRIX) * t;
		BINORMAL = inverse(MODEL_NORMAL_MATRIX) * (cross(n,t)*side);
		vec3 weights = pow(a,vec3(orm_sharpness));
		orm_tri_weights = weights / max(dot(weights,vec3(1.0)),0.00001);
		orm_tri_position = (terrain_world_position*orm_scale+orm_offset)*vec3(1.0,-1.0,1.0);
	} else {
		UV = UV*orm_scale.xy+orm_offset.xy;
		orm_tri_weights = vec3(0.0,1.0,0.0);
		orm_tri_position = vec3(0.0);
	}
}

vec4 orm_sample(sampler2D tex,vec2 uv) {
	if (!orm_triplanar) { return texture(tex,uv); }
	vec3 p=orm_tri_position;
	vec3 w=orm_tri_weights;
	return texture(tex,vec2(-p.z,p.y))*w.x+texture(tex,p.xz)*w.y+texture(tex,p.xy)*w.z;
}

void fragment() {
	vec3 packed=orm_sample(orm_packed,UV).rgb;
	ALBEDO=orm_sample(orm_albedo,UV).rgb*orm_tint.rgb*(orm_vertex_color ? COLOR.rgb : vec3(1.0));
	NORMAL_MAP=orm_sample(orm_normal,UV).rgb;
	NORMAL_MAP_DEPTH=orm_normal_strength;
	ROUGHNESS=packed.g;
	METALLIC=packed.b;
	AO=orm_ao ? packed.r : 1.0;
	AO_LIGHT_AFFECT=orm_ao_light;
	SPECULAR=orm_specular;
	vec4 flow=texture(orm_flow,UV);
	vec2 direction=flow.rg*2.0-1.0;
	if (dot(direction,direction)<0.0001) { direction=vec2(1.0,0.0); }
	direction=normalize(direction);
	orm_axis_view=normalize(TANGENT*direction.x+BINORMAL*direction.y);
	orm_aniso_amount=orm_anisotropy*flow.a;
	ANISOTROPY=orm_aniso_amount;
	ANISOTROPY_FLOW=direction;
	if (climate_wetness > 0.0) {
		vec3 world_p=(INV_VIEW_MATRIX*vec4(VERTEX,1.0)).xyz;
		vec3 world_n=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
		float film=climate_local_film(world_p,world_n);
		vec3 response=climate_film_response(film,ROUGHNESS,METALLIC);
		ALBEDO*=response.x;
		ROUGHNESS=response.y;
		NORMAL_MAP_DEPTH*=response.z;
	}
	if (bio_colonization>0.0) {
		vec3 world_n=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
		vec3 cover=bio_cover(bio_local_position,world_n,0.0,bio_seed,length(fwidth(bio_local_position)),organic_distance_weight(length(VERTEX)));
		float film=climate_local_film(terrain_world_position,world_n);
		ALBEDO=bio_albedo(ALBEDO,cover,film);
		ROUGHNESS=bio_roughness(ROUGHNESS,cover,film);
		float coat=max(cover.x,cover.y);
		float height=(cover.x*(0.0025+0.0025*cover.z)+cover.y*(0.00035+0.0005*cover.z))*organic_distance_weight(length(VERTEX));
		vec3 vx=dFdx(VERTEX),vy=dFdy(VERTEX);
		float hx=dFdx(height),hy=dFdy(height);
		vec2 relief=vec2(0.0);
		if (!organic_detail_lod || abs(hx)+abs(hy)>0.0) {
			relief=bio_normal_offset(normalize(NORMAL),normalize(TANGENT),normalize(BINORMAL),vx,vy,hx,hy);
		}
		NORMAL_MAP.xy=clamp(mix(NORMAL_MAP.xy,vec2(0.5),coat*0.70)+0.5*relief,vec2(0.03),vec2(0.97));
		NORMAL_MAP_DEPTH=mix(NORMAL_MAP_DEPTH,1.0,coat);
		METALLIC*=1.0-max(cover.x,cover.y);
	}
	if (dot(cold_cover,cold_cover)>0.0) {
		vec3 m=cold_masks((INV_VIEW_MATRIX*vec4(VERTEX,1.0)).xyz,normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz));
		ALBEDO=cold_albedo(ALBEDO,m);
		ROUGHNESS=cold_roughness(ROUGHNESS,m);
		METALLIC*=1.0-max(m.x,m.y*0.7);
		NORMAL_MAP_DEPTH*=1.0-0.65*m.x;
	}
}
