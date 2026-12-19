shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://systems/lighting/cinematic_cold.gdshaderinc"
#include "res://systems/lighting/cinematic_wood.gdshaderinc"
#include "res://systems/lighting/cinematic_colonization.gdshaderinc"
// Local laboratory grass: original vertex colors and instance colors retained.
// A quadratic bend preserves the rooted vertices and bounds displacement.
uniform vec4 tint:source_color=vec4(1.0);
uniform float roughness=0.92;
uniform float metallic=0.0;
uniform float specular=0.5;
uniform float vegetation_moisture=0.0;
uniform float vegetation_leaf_detail=0.0;
uniform float vegetation_leaf_optics=0.0;
uniform float vegetation_senescence=0.0;
uniform float vegetation_botanical=0.0;
uniform float vegetation_wood=0.0;
uniform sampler2D botanical_data:filter_linear_mipmap,repeat_disable;
uniform vec2 vegetation_wind=vec2(0.0);
uniform float vegetation_phase=0.0;
varying vec3 terrain_world_position;
varying float blade_height;
varying vec3 bio_local_position;
varying flat float plant_age_seed;
varying float botanical_f0;
void vertex(){
	float height=max(VERTEX.y,0.0);
	blade_height=height;
	bio_local_position=VERTEX;
	// Stable per-instance variation, independent of wind, frame and camera.
	plant_age_seed=cold_hash(floor(MODEL_MATRIX[3].xyz*256.0));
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
// Analytic leaf microstructure; no texture repetition or extra samplers.
// Differentiating a bounded height field in view space avoids authored tangents.
vec3 leaf_surface_normal(vec3 n,vec3 dpdx,vec3 dpdy,float dhdx,float dhdy) {
	vec3 r1=cross(dpdy,n);
	vec3 r2=cross(n,dpdx);
	float det=dot(dpdx,r1);
	if (abs(det)<1e-12) { return n; }
	vec3 gradient=(r1*dhdx+r2*dhdy)/det;
	float magnitude=length(gradient);
	return normalize(n-gradient*(min(magnitude,0.24)/max(magnitude,0.00001)));
}
// Four padded tiles; the data channels are linear height, pigment and wax.
vec3 botanical_sample(vec2 uv,float morphology,vec2 uv_dx,vec2 uv_dy) {
	float tile=clamp(floor(morphology*3.0+0.5),0.0,3.0);
	vec2 coordinate=(vec2(tile*256.0+8.5,8.5)+uv*vec2(239.0,495.0))/vec2(1024.0,512.0);
	// Limit the mip footprint to the replicated border and fade fine detail
	// before the texture can sample a neighbouring morphology.
	vec2 dx=uv_dx*vec2(239.0,495.0)/vec2(1024.0,512.0);
	vec2 dy=uv_dy*vec2(239.0,495.0)/vec2(1024.0,512.0);
	float footprint=max(length(dx*vec2(1024.0,512.0)),length(dy*vec2(1024.0,512.0)));
	return textureGrad(botanical_data,coordinate,dx*min(1.0,8.0/max(footprint,0.001)),dy*min(1.0,8.0/max(footprint,0.001))).rgb;
}
void fragment(){
	float moisture=clamp(vegetation_moisture,0.0,1.0);
	float film=moisture*mix(0.65,1.0,smoothstep(0.0,0.28,blade_height));
	ALBEDO=COLOR.rgb*tint.rgb*mix(vec3(1.0),vec3(0.76,0.83,0.72),film);
	ROUGHNESS=mix(roughness,min(roughness,0.36),film);
	METALLIC=metallic;
	SPECULAR=specular;
	BACKLIGHT=vec3(0.0);
	botanical_f0=0.04;
	float distance_weight=organic_distance_weight(length(VERTEX));
	bool leaf=UV.y>=0.0 && UV2.x>0.0;
	bool wood=UV.y>=0.0 && UV2.x==0.0 && UV2.y>=0.5;
	// UVs are authored per leaf; stems and seed heads use a negative sentinel.
	// Screen-space filtering removes subpixel venation instead of aliasing.
	if (vegetation_leaf_detail>0.0) {
		vec2 uv=clamp(UV,vec2(0.0),vec2(1.0));
		float footprint=max(fwidth(uv.x),fwidth(uv.y));
		float detail=vegetation_leaf_detail*(1.0-smoothstep(0.035,0.19,footprint))*distance_weight;
		if (leaf && (!organic_detail_lod || detail>0.0)) {
			float centre=1.0-smoothstep(0.015,0.065,abs(uv.x-0.5));
			float ribs=1.0-smoothstep(0.045,0.16,abs(fract(uv.y*8.0-abs(uv.x-0.5)*1.8)-0.5));
			float edge=smoothstep(0.27,0.5,abs(uv.x-0.5));
			float variation=0.5+0.5*sin(uv.y*13.0+uv.x*7.0);
			ALBEDO*=mix(vec3(1.0),vec3(0.94,1.04,0.91)*(0.91+0.18*centre+0.07*ribs+0.09*variation-0.08*edge),detail);
			ROUGHNESS=mix(ROUGHNESS,mix(0.76,0.34,film)+0.08*edge,detail);
		}
	}
	if (vegetation_leaf_optics>0.0) {
		// Derivatives are evaluated outside per-leaf branches for stable quads.
		vec2 uv=clamp(UV,vec2(0.0),vec2(1.0));
		float footprint=max(fwidth(UV.x),fwidth(UV.y));
		vec2 uv_dx=dFdx(uv),uv_dy=dFdy(uv);
		// Preserve low-frequency optical response. Only replace unresolved
		// rib variation by its approximate area mean in the distant band.
		float rib_weight=distance_weight;
		float midrib=0.08;
		float side_ribs=0.176;
		if (!organic_detail_lod || (leaf && rib_weight>0.0)) {
			midrib=mix(0.08,exp(-pow((uv.x-0.5)*22.0,2.0)),rib_weight);
			side_ribs=mix(0.176,pow(0.5+0.5*cos(6.283185*(uv.y*9.0-abs(uv.x-0.5)*2.2)),10.0),rib_weight);
		}
		float relief=0.0;
		if (!organic_detail_lod || (leaf && distance_weight>0.0)) { relief=(0.00013*midrib+0.000035*side_ribs)*sin(uv.y*PI); }
		vec3 surface_data=vec3(0.5);
		float botanical_fade=vegetation_botanical*(1.0-smoothstep(0.015,0.055,footprint))*distance_weight;
		if (vegetation_botanical>0.0 && (!organic_detail_lod || (leaf && botanical_fade>0.0))) {
			surface_data=botanical_sample(uv,UV2.y,uv_dx,uv_dy);
			relief=mix(relief,0.00018*surface_data.r,botanical_fade);
		}
		float dhdx=dFdx(relief);
		float dhdy=dFdy(relief);
		vec3 dpdx=dFdx(VERTEX);
		vec3 dpdy=dFdy(VERTEX);
		if (leaf) {
			float optics=clamp(vegetation_leaf_optics,0.0,1.0);
			float close_detail=optics*(1.0-smoothstep(0.025,0.13,footprint))*distance_weight;
			float thickness=clamp(UV2.x,0.0,1.0);
			float morphology=clamp(UV2.y,0.0,1.0);
			float edge=smoothstep(0.28,0.5,abs(uv.x-0.5));
			float optical_depth=thickness*(0.78+0.44*midrib+0.14*side_ribs-0.24*edge);
			// Relative spectral attenuation: blue/red absorbed more than green.
			// This is an artistic thin-sheet approximation, not measured leaf spectra.
			vec3 transmitted=exp(-optical_depth*vec3(3.2,1.45,4.2));
			BACKLIGHT=optics*0.52*transmitted*mix(vec3(1.0),vec3(0.84,0.96,0.88),film);
			if (!organic_detail_lod || close_detail>0.0) {
				float chlorophyll=0.5+0.5*sin(uv.y*19.0+sin(uv.x*21.0)*0.65);
				ALBEDO*=mix(vec3(1.0),mix(vec3(0.88,0.96,0.78),vec3(1.09,1.02,0.91),chlorophyll),close_detail*0.65);
			}
			float dry_roughness=mix(0.72,0.59,morphology)+0.08*midrib;
			ROUGHNESS=mix(ROUGHNESS,mix(dry_roughness,0.30+0.12*midrib,film),optics);
			SPECULAR=mix(SPECULAR,mix(0.36,0.52,film),optics);
			if (!organic_detail_lod || close_detail>0.0) { NORMAL=leaf_surface_normal(normalize(NORMAL),dpdx,dpdy,dhdx*close_detail,dhdy*close_detail); }
			if (vegetation_botanical>0.0) {
				float wax=mix(0.35,surface_data.b,botanical_fade);
				float family=floor(morphology*3.0+0.5);
				vec3 family_tint=family<0.5 ? vec3(0.91,1.02,0.82) : (family<1.5 ? vec3(1.08,0.98,0.76) : (family<2.5 ? vec3(0.86,1.04,0.95) : vec3(0.94,1.0,0.87)));
				ALBEDO*=mix(vec3(1.0),family_tint,vegetation_botanical)*mix(1.0,0.76+0.48*surface_data.g,botanical_fade)*mix(1.0,0.94-0.04*(1.0-wax),film*vegetation_botanical);
				vec3 absorption=family<1.5 ? vec3(3.0,1.6,4.0) : vec3(3.5,1.35,4.5);
				BACKLIGHT=mix(BACKLIGHT,optics*0.52*exp(-optical_depth*absorption)*mix(vec3(1.0),vec3(0.84,0.96,0.88),film),vegetation_botanical);
				ROUGHNESS=mix(ROUGHNESS,mix(0.82-0.18*wax,0.62-0.14*wax,film),vegetation_botanical);
				SPECULAR=mix(SPECULAR,mix(0.29+0.09*wax,0.26+0.12*wax,film),vegetation_botanical);
			}
			if (vegetation_senescence>0.0) {
				// Relative age is art-directed, not a calendar or biological simulation.
				float age=clamp(vegetation_senescence,0.0,1.0);
				float susceptibility=mix(1.12,0.80,morphology);
				float local_age=clamp(age*(susceptibility+0.38*(plant_age_seed-0.5)),0.0,1.0);
				float broad_pattern=0.5;
				if (!organic_detail_lod || close_detail>0.0) { broad_pattern=0.5+0.5*sin(uv.y*13.0+uv.x*9.0+plant_age_seed*6.283185); }
				float margin=pow(abs(uv.x-0.5)*2.0,2.0);
				float tip=smoothstep(0.40,1.0,uv.y);
				float patch=mix(0.5,broad_pattern,close_detail);
				float stress=local_age*(0.78+0.32*tip+0.18*margin+0.13*patch-0.15*midrib*close_detail);
				float yellow=smoothstep(0.12,0.59,stress);
				float dry=smoothstep(0.49,0.94,stress);
				vec3 ochre=mix(vec3(0.40,0.32,0.075),vec3(0.30,0.25,0.075),morphology);
				vec3 brown=mix(vec3(0.23,0.12,0.045),vec3(0.15,0.075,0.032),morphology);
				// Rain wets senescent tissue without restoring its green pigment.
				vec3 aged=mix(ochre,brown,dry)*mix(0.86,1.07,plant_age_seed)*mix(vec3(1.0),vec3(0.72,0.78,0.67),film);
				ALBEDO=mix(ALBEDO,aged,yellow*optics);
				BACKLIGHT=mix(BACKLIGHT,optics*0.52*exp(-optical_depth*vec3(1.9,2.5,4.7))*mix(vec3(1.0),vec3(0.84,0.96,0.88),film)*(1.0-0.65*dry),yellow);
				ROUGHNESS=mix(ROUGHNESS,mix(0.87,0.40,film),dry*optics);
				SPECULAR=mix(SPECULAR,mix(0.25,0.46,film),dry*optics);
				if (vegetation_botanical>0.0) {
					ROUGHNESS=max(ROUGHNESS,mix(0.82,0.54,film));
					SPECULAR=min(SPECULAR,0.35);
				}
			}
		}
	}
	if (vegetation_botanical>0.0 && UV.y>=0.0 && UV2.x>0.0) {
		// Match Godot dielectric F0 in the dedicated continuous receiver.
		botanical_f0=mix(0.04,0.16*SPECULAR*SPECULAR,vegetation_botanical);
	}
	if (vegetation_wood>0.0) {
		// Compute derivatives for the whole quad, including non-wood fragments.
		float dry=step(0.75,UV2.y);
		float footprint=max(fwidth(UV.x),fwidth(UV.y));
		float fine=(1.0-smoothstep(0.025,0.095,footprint))*distance_weight;
		vec3 grain=vec3(0.0,1.0,0.0);
		if (!organic_detail_lod || (wood && fine>0.0)) { grain=wood_pattern(clamp(UV,vec2(0.0),vec2(1.0)),dry); }
		float dhdx=dFdx(grain.x);
		float dhdy=dFdy(grain.x);
		vec3 dpdx=dFdx(VERTEX);
		vec3 dpdy=dFdy(VERTEX);
		if (wood) {
			float strength=clamp(vegetation_wood,0.0,1.0);
			vec3 bark=mix(vec3(0.16,0.105,0.058),vec3(0.28,0.22,0.15),dry);
			bark*=mix(1.0,grain.y,fine)*mix(0.88,1.12,plant_age_seed);
			bark*=mix(vec3(1.0),vec3(0.59,0.64,0.68),film);
			ALBEDO=mix(ALBEDO,bark*tint.rgb,strength);
			ROUGHNESS=mix(ROUGHNESS,mix(0.87+0.06*dry,0.62+0.09*dry,film)+0.04*grain.z*fine,strength);
			SPECULAR=mix(SPECULAR,mix(0.28,0.35,film),strength);
			botanical_f0=mix(0.04,0.16*SPECULAR*SPECULAR,strength);
			if (!organic_detail_lod || fine>0.0) { NORMAL=leaf_surface_normal(normalize(NORMAL),dpdx,dpdy,dhdx*fine*strength,dhdy*fine*strength); }
		}
	}

	float bio_footprint=2.0*length(fwidth(bio_local_position));
	if (bio_colonization>0.0 && vegetation_wood>0.0 && UV2.x==0.0 && UV2.y>=0.5 && UV.y>=0.0) {
		vec3 world_n=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
		vec3 cover=bio_cover(bio_local_position*2.0,world_n,1.0,plant_age_seed,bio_footprint,distance_weight);
		ALBEDO=bio_albedo(ALBEDO,cover,film);
		ROUGHNESS=bio_roughness(ROUGHNESS,cover,film);
	}

	if (dot(cold_cover,cold_cover)>0.0) {
		vec3 m=cold_masks(terrain_world_position,normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz));
		ALBEDO=cold_albedo(ALBEDO,m);
		ROUGHNESS=cold_roughness(ROUGHNESS,m);
		METALLIC*=1.0-max(m.x,m.y*0.7);
		BACKLIGHT*=1.0-clamp(max(m.x,m.y*0.8),0.0,1.0);
	}
}
