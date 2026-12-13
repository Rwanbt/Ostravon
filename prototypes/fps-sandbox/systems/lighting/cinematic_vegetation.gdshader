shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://systems/lighting/cinematic_cold.gdshaderinc"
// Local laboratory grass: original vertex colors and instance colors retained.
// A quadratic bend preserves the rooted vertices and bounds displacement.
uniform vec4 tint:source_color=vec4(1.0);
uniform float roughness=0.92;
uniform float metallic=0.0;
uniform float specular=0.5;
uniform float vegetation_moisture=0.0;
uniform float vegetation_leaf_detail=0.0;
uniform vec2 vegetation_wind=vec2(0.0);
uniform float vegetation_phase=0.0;
varying vec3 terrain_world_position;
varying float blade_height;
void vertex(){
	float height=max(VERTEX.y,0.0);
	blade_height=height;
	float speed=length(vegetation_wind);
	if(speed>0.0001){
		vec2 direction=vegetation_wind/speed;
		vec3 root=MODEL_MATRIX[3].xyz;
		float offset=dot(root.xz,vec2(0.46,0.31));
		float gust=0.64+0.24*sin(vegetation_phase+offset)+0.12*sin(2.0*vegetation_phase-offset*1.7);
		float amplitude=min(speed/12.0,1.0)*gust*(1.0+vegetation_moisture*0.16);
		vec3 local_bend=inverse(mat3(MODEL_MATRIX))*vec3(direction.x,0.0,direction.y)*amplitude;
		float weight=height*height*1.7;
		VERTEX+=local_bend*weight;
		// Inverse-transpose of the simple height-dependent shear.
		NORMAL=normalize(NORMAL-vec3(0.0,dot(NORMAL,local_bend)*height*3.4,0.0));
	}
	terrain_world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment(){
	float moisture=clamp(vegetation_moisture,0.0,1.0);
	float film=moisture*mix(0.65,1.0,smoothstep(0.0,0.28,blade_height));
	ALBEDO=COLOR.rgb*tint.rgb*mix(vec3(1.0),vec3(0.76,0.83,0.72),film);
	ROUGHNESS=mix(roughness,min(roughness,0.36),film);
	METALLIC=metallic;
	SPECULAR=specular;
	// UVs are authored per leaf; stems and seed heads use a negative sentinel.
	// Screen-space filtering removes subpixel venation instead of aliasing.
	if (vegetation_leaf_detail>0.0 && UV.y>=0.0) {
		vec2 uv=clamp(UV,vec2(0.0),vec2(1.0));
		float footprint=max(fwidth(uv.x),fwidth(uv.y));
		float detail=vegetation_leaf_detail*(1.0-smoothstep(0.035,0.19,footprint));
		float centre=1.0-smoothstep(0.015,0.065,abs(uv.x-0.5));
		float ribs=1.0-smoothstep(0.045,0.16,abs(fract(uv.y*8.0-abs(uv.x-0.5)*1.8)-0.5));
		float edge=smoothstep(0.27,0.5,abs(uv.x-0.5));
		float variation=0.5+0.5*sin(uv.y*13.0+uv.x*7.0);
		ALBEDO*=mix(vec3(1.0),vec3(0.94,1.04,0.91)*(0.91+0.18*centre+0.07*ribs+0.09*variation-0.08*edge),detail);
		ROUGHNESS=mix(ROUGHNESS,mix(0.76,0.34,film)+0.08*edge,detail);
	}
	if (dot(cold_cover,cold_cover)>0.0) {
		vec3 m=cold_masks(terrain_world_position,normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz));
		ALBEDO=cold_albedo(ALBEDO,m);
		ROUGHNESS=cold_roughness(ROUGHNESS,m);
		METALLIC*=1.0-max(m.x,m.y*0.7);
	}
}
