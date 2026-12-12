shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://systems/materials/surface_variation_common.gdshaderinc"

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
	if (vertex_color) {
		color *= clamp(COLOR.rgb,vec3(0.0),vec3(1.0));
	}
	ALBEDO = clamp(color*tint.rgb,vec3(0.0),vec3(1.0));
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	AO = ao_enabled ? orm.r : 1.0;
	NORMAL_MAP = n*0.5+0.5;
	NORMAL_MAP_DEPTH = normal_strength;
}
