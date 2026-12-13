shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://systems/lighting/cinematic_cold.gdshaderinc"
#include "res://systems/materials/architecture/climate_wetness.gdshaderinc"
#include "res://systems/materials/surface_variation_common.gdshaderinc"
#include "res://systems/materials/architecture/context_weathering.gdshaderinc"

// UV is in metres with a valid tangent frame. The native texture tile scale
// is applied once; world variation never changes the structural grid.
uniform float realism_macro_strength : hint_range(0.0,1.0) = 0.65;
uniform float context_strength : hint_range(0.0,1.0) = 0.45;
uniform float ground_y = 0.0;
uniform float contact_height_m : hint_range(0.1,3.0) = 0.65;
uniform float contact : hint_range(0.0,1.0) = 1.0;
uniform float drip : hint_range(0.0,1.0) = 0.0;
uniform sampler2D drip_mask : filter_linear_mipmap, repeat_disable;
uniform bool use_context_mask = false; // UV2 R=contact, G=drip; authored coverage
uniform bool stochastic = false; // translation only, organic surfaces only
uniform bool vertex_color = false; // explicit authored per-brick albedo multiplier
uniform float mineral_strength : hint_range(0.0,1.0) = 0.0;
uniform float mineral_grain_m : hint_range(0.002,0.008) = 0.004;
uniform float mineral_cluster_m : hint_range(0.012,0.04) = 0.02;
uniform float base_albedo_contrast : hint_range(0.4,1.0) = 1.0;
uniform float base_albedo_mean : hint_range(0.0,1.0) = 0.35;
uniform float dust_strength : hint_range(0.0,1.0) = 0.0;
uniform float dust_upward : hint_range(0.0,1.0) = 0.65;
uniform float dust_splash : hint_range(0.0,1.0) = 0.5;
uniform float dust_splash_height : hint_range(0.08,0.8) = 0.24;
uniform vec4 dust_traffic = vec4(0.0); // world XZ center, half extents (m)
uniform float dust_traffic_strength : hint_range(0.0,1.0) = 0.9;
uniform sampler2D depth_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float relief_uv : hint_range(0.0,0.05) = 0.0;
uniform int pom_steps : hint_range(8,16) = 12;

void vertex() {
	surface_world_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

float signed_band(vec3 p, float footprint, float scale, vec3 phase) {
	float fade = 1.0 - smoothstep(0.15,0.65,footprint/scale);
	return (2.0 * variation_noise(p/scale+phase)-1.0)*fade;
}

// Dry mineral residue: gravity-facing deposition and a separate splash
// band. Patch values converge to their mean under minification.
float dry_deposit(vec3 p, vec3 world_normal, float footprint, float roughness) {
	float h = p.y-ground_y;
	float up = smoothstep(0.45,0.88,world_normal.y);
	float side = 1.0-smoothstep(0.20,0.75,abs(world_normal.y));
	if (up <= 0.0 && (side <= 0.0 || h < 0.0 || h >= dust_splash_height)) {
		return 0.0;
	}
	float broad = 0.5+0.5*signed_band(p,footprint,0.65,vec3(73,31,17));
	float fine = 0.5+0.5*signed_band(p,footprint,0.085,vec3(21,97,53));
	float patch = 0.65*broad+0.35*fine;
	float cap = dust_splash_height*(0.50+0.50*broad);
	float splash = side*dust_splash*(1.0-smoothstep(cap*0.12,cap,h))*step(0.0,h);
	float floor_dust = up*dust_upward;
	if (dust_traffic.z > 0.0 && dust_traffic.w > 0.0) {
		// Finite horizontal exclusion, softened at the edge and limited
		// to the authored ground level (not roofs or nearby walls).
		vec2 q = abs(p.xz-dust_traffic.xy);
		vec2 edge = min(dust_traffic.zw*0.5,vec2(max(0.08,footprint)));
		vec2 inside = vec2(1.0)-smoothstep(dust_traffic.zw-edge,dust_traffic.zw,q);
		float traffic = inside.x*inside.y*(1.0-smoothstep(0.06,0.22,abs(h)));
		floor_dust *= 1.0-dust_traffic_strength*traffic;
	}
	float retention = mix(0.65,1.0,clamp(roughness,0.0,1.0));
	return clamp(dust_strength*max(floor_dust,splash)*(0.25+0.75*patch)*retention,0.0,1.0);
}

vec2 trace_depth(vec2 uv, vec2 dx, vec2 dy, vec3 view_tangent, float distance_m) {
	float angle = view_tangent.z;
	float fade = smoothstep(0.15,0.35,angle)
		* (1.0-smoothstep(4.0,9.0,distance_m))
		* (1.0-smoothstep(0.012,0.04,max(length(dx),length(dy))));
	if (relief_uv <= 0.000001 || fade <= 0.0001) {
		return uv;
	}
	vec2 ray = view_tangent.xy/max(angle,0.15)*relief_uv*fade;
	ray *= min(1.0,0.08/max(length(ray),0.000001));
	int layers = int(mix(float(pom_steps),8.0,clamp(angle,0.0,1.0))+0.5);
	float step_depth = 1.0/float(layers);
	vec2 step_uv = ray*step_depth;
	vec2 current_uv = uv;
	vec2 previous_uv = uv;
	float layer = 0.0;
	float error = textureGrad(depth_map,current_uv,dx,dy).r;
	float previous_error = error;
	for (int i=0; i<16; i++) {
		if (i >= layers || error <= 0.0) {
			break;
		}
		previous_uv = current_uv;
		previous_error = error;
		current_uv -= step_uv;
		layer += step_depth;
		error = textureGrad(depth_map,current_uv,dx,dy).r-layer;
	}
	return mix(previous_uv,current_uv,clamp(previous_error/max(previous_error-error,0.000001),0.0,1.0));
}

vec2 cell_offset(vec2 id) {
	return vec2(variation_hash(vec3(id,17.0)),variation_hash(vec3(id,83.0)));
}

// Analytic value-noise gradient in its dimensionless lattice coordinates.
// Cubic interpolation makes the field and its first derivative continuous.
// No finite-difference texture samples and no screen-space random grain.
vec4 mineral_field(vec3 q) {
	vec3 i = floor(q);
	vec3 t = fract(q);
	vec3 f = t*t*(3.0-2.0*t);
	vec3 df = 6.0*t*(1.0-t);
	float a = variation_hash(i);
	float b = variation_hash(i+vec3(1,0,0));
	float c = variation_hash(i+vec3(0,1,0));
	float d = variation_hash(i+vec3(1,1,0));
	float e = variation_hash(i+vec3(0,0,1));
	float g = variation_hash(i+vec3(1,0,1));
	float h = variation_hash(i+vec3(0,1,1));
	float j = variation_hash(i+vec3(1,1,1));
	float ab = mix(a,b,f.x);
	float cd = mix(c,d,f.x);
	float eg = mix(e,g,f.x);
	float hj = mix(h,j,f.x);
	float lo = mix(ab,cd,f.y);
	float hi = mix(eg,hj,f.y);
	vec3 grad = vec3(
		mix(mix(b-a,d-c,f.y),mix(g-e,j-h,f.y),f.z)*df.x,
		mix(cd-ab,hj-eg,f.z)*df.y,
		(hi-lo)*df.z);
	return vec4(mix(lo,hi,f.z),grad);
}

float mineral_fade(float footprint, float scale) {
	return 1.0-smoothstep(0.12,0.45,footprint/scale);
}

void fragment() {
	vec2 uv = UV*tile_scale;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	vec3 p = surface_world_position;
	float footprint = max(length(dFdx(p)),length(dFdy(p)));
	vec3 view_tangent = normalize(vec3(dot(VIEW,TANGENT),-dot(VIEW,BINORMAL),dot(VIEW,NORMAL)));
	vec3 color;
	vec3 orm;
	vec3 n;
	if (stochastic) {
		// Existing triangular translation-only scheme, shared offsets for all
		// maps, continuous weights and unchanged tangent directions.
		vec2 lattice = vec2(uv.x-uv.y*0.577350269,uv.y*1.154700538);
		vec2 id = floor(lattice);
		vec2 f = fract(lattice);
		vec2 a = id;
		vec3 weights = vec3(1.0-f.x-f.y,f.x,f.y);
		if (f.x+f.y > 1.0) {
			a = id+vec2(1.0);
			weights = vec3(f.x+f.y-1.0,1.0-f.y,1.0-f.x);
		}
		weights = max(weights,vec3(0.0));
		weights *= weights;
		weights /= max(dot(weights,vec3(1.0)),0.0001);
		vec2 ua = uv+cell_offset(a);
		vec2 ub = uv+cell_offset(id+vec2(1.0,0.0));
		vec2 uc = uv+cell_offset(id+vec2(0.0,1.0));
		color = textureGrad(base_color_map,ua,dx,dy).rgb*weights.x
			+textureGrad(base_color_map,ub,dx,dy).rgb*weights.y
			+textureGrad(base_color_map,uc,dx,dy).rgb*weights.z;
		orm = textureGrad(orm_map,ua,dx,dy).rgb*weights.x
			+textureGrad(orm_map,ub,dx,dy).rgb*weights.y
			+textureGrad(orm_map,uc,dx,dy).rgb*weights.z;
		n = normalize(decode_tangent_normal(textureGrad(normal_map,ua,dx,dy).rg)*weights.x
			+decode_tangent_normal(textureGrad(normal_map,ub,dx,dy).rg)*weights.y
			+decode_tangent_normal(textureGrad(normal_map,uc,dx,dy).rg)*weights.z);
	} else {
		uv = trace_depth(uv,dx,dy,view_tangent,length(VERTEX));
		color = textureGrad(base_color_map,uv,dx,dy).rgb;
		orm = textureGrad(orm_map,uv,dx,dy).rgb;
		n = decode_tangent_normal(textureGrad(normal_map,uv,dx,dy).rg);
	}
	// Explicit coarse contrast control only; preserve the tile's chroma
	// with a bounded additive luminance adjustment before macro/weathering.
	if (base_albedo_contrast < 1.0) {
		float lum = dot(color,vec3(0.2126,0.7152,0.0722));
		float delta = clamp((base_albedo_mean-lum)*(1.0-base_albedo_contrast),-0.18,0.18);
		color = clamp(color+vec3(delta),vec3(0.0),vec3(1.0));
	}
	float output_normal_depth = normal_strength;
	if (mineral_strength > 0.0) {
		// Two nonperiodic world-space scales. A slower mineral cluster field
		// varies grain density; use the product derivative for coherent slopes.
		float grain_fade = mineral_fade(footprint,mineral_grain_m);
		float cluster_fade = mineral_fade(footprint,mineral_cluster_m);
		float amount = mineral_strength*(1.0-orm.b);
		if (amount > 0.0001 && cluster_fade > 0.0001) {
			vec4 cluster = mineral_field(p/mineral_cluster_m+vec3(47,19,83));
			float density = 0.3+0.7*cluster.x;
			float grain = 0.0;
			vec3 gradient = vec3(0.0);
			// Amplitudes expressed relative to scale: slopes are dimensionless.
			// About 0.12 mm grain and 0.30 mm cluster at default sizes.
			gradient += 0.015*cluster.yzw*cluster_fade;
			if (grain_fade > 0.0001) {
				vec4 sample_field = mineral_field(p/mineral_grain_m+vec3(13,71,29));
				grain = (sample_field.x-0.5)*density*grain_fade;
				gradient += 0.03*grain_fade*(density*sample_field.yzw
					+0.7*(sample_field.x-0.5)*(mineral_grain_m/mineral_cluster_m)*cluster.yzw);
			}
			float cluster_signal = (cluster.x-0.5)*cluster_fade;
			// Roughness and restrained mineral tint share the same structure.
			orm.g = clamp(orm.g+amount*(0.08*cluster_signal+0.06*grain),0.0,1.0);
			color *= 1.0+amount*(0.035*cluster_signal+0.025*grain);
			vec3 grad_view = (VIEW_MATRIX*vec4(gradient,0.0)).xyz;
			// Godot normal-map +Y follows BINORMAL, while texture V points
			// opposite it (see view_tangent above). Project height slopes.
			vec2 slope = -vec2(dot(grad_view,TANGENT),dot(grad_view,BINORMAL))*amount;
			slope *= min(1.0,0.12/max(length(slope),0.000001));
			// Bake the existing strength into the base normal before adding
			// the independent mineral slope, so reducing coarse relief does
			// not also suppress the new microstructure.
			vec3 base = normalize(mix(vec3(0,0,1),n,normal_strength));
			n = normalize(vec3(base.xy/max(base.z,0.05)+slope,1.0));
			output_normal_depth = 1.0;
		}
	}
	// Bounded, world-continuous material variation, not light or baked AO.
	// Large-scale weathering, medium-scale patches, smaller substrate variation.
	if (realism_macro_strength > 0.0) {
		float broad = signed_band(p,footprint,5.5,vec3(19,43,11));
		float medium = signed_band(p,footprint,1.7,vec3(67,11,29));
		float fine = signed_band(p,footprint,0.48,vec3(13,71,41));
		float shade = 0.55*broad+0.32*medium+0.13*fine;
		color *= 1.0+0.26*realism_macro_strength*shade;
		orm.g = clamp(orm.g+0.10*realism_macro_strength*(0.6*broad-0.4*medium),0.0,1.0);
	}
	if (context_strength > 0.0 && (contact > 0.0 || drip > 0.0)) {
		vec3 world_normal = normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
		float side = 1.0-smoothstep(0.25,0.85,abs(world_normal.y));
		float h = p.y-ground_y;
		float patch = 0.5+0.5*signed_band(p,footprint,0.8,vec3(37,13,51));
		float base = smoothstep(-0.15,-0.02,h)*(1.0-smoothstep(contact_height_m*0.15,contact_height_m*(0.65+0.55*patch),h));
		vec2 mask = vec2(1.0);
		if (use_context_mask) {
			mask = texture(drip_mask,UV2).rg;
		}
		float deposit = clamp(context_strength*(contact*side*base*mask.r*(0.4+0.6*patch)
			+drip*side*mask.g*(0.35+0.65*patch)),0.0,1.0)*(1.0-orm.b);
		// Mild diffuse mineral/soil deposit; no fake cast shadows or AO.
		color = mix(color,color*vec3(0.76,0.70,0.62),deposit);
		orm.g = mix(orm.g,max(orm.g,0.86),deposit*0.4);
	}
	float wet = 0.0;
	if (weathering_strength > 0.0 && (weathering_anchor_count > 0 || weathering_splash > 0.0)) {
		vec3 world_normal = normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
		wet = anchored_moisture(p,world_normal,ground_y,footprint)*(1.0-orm.b);
		// Moisture is a material state, not illumination. Bounded darkening
		// and mild smoothening; never alter AO, metallic or the base maps.
		color *= 1.0-0.28*wet;
		orm.g = mix(orm.g,orm.g*0.82,wet);
	}
	if (vertex_color) {
		color *= clamp(COLOR.rgb,vec3(0.0),vec3(1.0));
	}
	if (dust_strength > 0.0 && (dust_upward > 0.0 || dust_splash > 0.0)) {
		vec3 world_normal = normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
		float dry = dry_deposit(p,world_normal,footprint,orm.g)*(1.0-orm.b)*(1.0-wet);
		// A thin pale, matte mineral layer, not a shadow or wet film.
		// Keep most substrate colour and all existing AO/normal/metal data.
		color = mix(color,vec3(0.34,0.30,0.24),0.24*dry);
		orm.g = mix(orm.g,max(orm.g,0.94),0.35*dry);
	}
	ALBEDO = clamp(color*tint.rgb,vec3(0.0),vec3(1.0));
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	AO = ao_enabled ? orm.r : 1.0;
	NORMAL_MAP = n*0.5+0.5;
	NORMAL_MAP_DEPTH = output_normal_depth;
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
