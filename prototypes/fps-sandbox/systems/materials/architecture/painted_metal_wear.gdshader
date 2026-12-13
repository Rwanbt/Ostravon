shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://systems/lighting/cinematic_cold.gdshaderinc"
#include "res://systems/materials/architecture/climate_wetness.gdshaderinc"
#include "res://systems/materials/surface_variation_common.gdshaderinc"
#include "res://systems/materials/architecture/industrial_surface_finish.gdshaderinc"

// Local metres, centred chamfered box. No texture reads beyond the base PBR maps.
uniform vec3 half_extents = vec3(0.5);
uniform float wear_strength : hint_range(0.0,1.0) = 0.0;
uniform float edge_width_m : hint_range(0.001,0.05) = 0.012;
uniform vec4 substrate_color : source_color = vec4(0.65,0.68,0.72,1.0);
uniform float substrate_roughness : hint_range(0.18,0.8) = 0.38;
uniform float base_roughness = 1.0;
uniform float base_metallic = 1.0;
uniform float base_specular = 0.5;
uniform int zone_count = 0;
uniform vec4 zone_positions[4]; // xyz local centre, radius
uniform vec4 zone_directions[4]; // xyz outward normal, strength
varying vec3 wear_position;
varying vec3 wear_normal;
varying vec3 finish_tangent;
varying vec3 finish_binormal;

void vertex() {
	wear_position = VERTEX;
	wear_normal = NORMAL;
	finish_tangent = TANGENT;
	finish_binormal = BINORMAL;
}

vec2 paint_wear(vec3 p, vec3 n, float footprint) {
	vec3 d = half_extents-abs(p);
	if (min(d.x,min(d.y,d.z)) < -0.0001) {
		return vec2(0.0);
	}
	// The second-nearest exterior plane identifies actual box edges.
	// This includes chamfers without treating broad faces as exposed edges.
	float edge_distance = d.x+d.y+d.z-min(d.x,min(d.y,d.z))-max(d.x,max(d.y,d.z));
	float edge = 0.0;
	if (edge_distance<edge_width_m) {
		float shape = 1.0-smoothstep(edge_width_m*0.25,edge_width_m,edge_distance);
		float grain = variation_noise(p/0.009+vec3(19,31,53));
		float cluster = variation_noise(p/0.037+vec3(67,13,41));
		float threshold = 0.58+0.12*(1.0-wear_strength);
		edge = shape*smoothstep(threshold,threshold+0.14,grain)*smoothstep(0.42,0.65,cluster)
			*(1.0-smoothstep(0.15,0.65,footprint/0.009));
	}
	float scratch = 0.0;
	for (int i=0;i<4;i++) {
		if (i>=zone_count) {
			break;
		}
		vec4 a = zone_positions[i];
		vec4 b = zone_directions[i];
		vec3 offset = p-a.xyz;
		float facing = smoothstep(0.65,0.95,dot(n,b.xyz));
		float distance = abs(dot(offset,b.xyz));
		if (facing<=0.0 || distance>=0.02 || length(offset)>=a.w) {
			continue;
		}
		vec3 u = normalize(cross(b.xyz,abs(b.y)<0.9 ? vec3(0,1,0) : vec3(1,0,0)));
		vec3 v = cross(b.xyz,u);
		vec2 q = vec2(dot(offset,u),dot(offset,v));
		float zone = (1.0-smoothstep(a.w*0.55,a.w,length(q)))*facing
			*(1.0-smoothstep(0.005,0.02,distance))*b.w;
		for (int j=0;j<3;j++) {
			float angle = 0.33+0.69*float(j)+0.41*float(i);
			vec2 axis = vec2(cos(angle),sin(angle));
			vec2 r = q-vec2((float(j)-1.0)*a.w*0.23,(1.0-float(j))*a.w*0.12);
			float along = abs(dot(r,axis));
			float across = abs(dot(r,vec2(-axis.y,axis.x)));
			float half_length = a.w*(0.30+0.07*float(j));
			float half_width = 0.00035+0.00015*float(j);
			float line = (1.0-smoothstep(half_length*0.65,half_length,along))
				*(1.0-smoothstep(half_width*0.35,half_width,across));
			line *= 1.0-smoothstep(0.15,0.65,footprint/(2.0*half_width));
			scratch = max(scratch,zone*line);
		}
	}
	float enabled = smoothstep(0.0,0.25,wear_strength);
	return clamp(vec2(edge*enabled,scratch*enabled*wear_strength),vec2(0),vec2(1));
}

void fragment() {
	vec2 uv = UV*tile_scale;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	vec3 color = textureGrad(base_color_map,uv,dx,dy).rgb*tint.rgb;
	vec3 orm = textureGrad(orm_map,uv,dx,dy).rgb;
	vec3 normal = decode_tangent_normal(textureGrad(normal_map,uv,dx,dy).rg);
	float rough = clamp(orm.g*base_roughness,0.0,1.0);
	float metal = clamp(orm.b*base_metallic,0.0,1.0);
	float output_normal_depth = normal_strength;
	if (finish_strength>0.0) {
		float footprint = max(length(dFdx(wear_position)),length(dFdy(wear_position)));
		float amount = 1.0-metal;
		float grain_fade = finish_fade(footprint,finish_grain_m);
		vec4 grain_field = vec4(0.5,0.0,0.0,0.0);
		if (grain_fade>0.0001) {
			grain_field = finish_field(wear_position/finish_grain_m+vec3(13,71,29));
		}
		vec4 signals = finish_signals(wear_position,normalize(wear_normal),half_extents,footprint,grain_field);
		color *= mix(1.0,signals.x,amount);
		rough = clamp(rough+amount*signals.y,0.0,1.0);
		if (grain_fade>0.0001 && amount>0.0001) {
			// A shallow correlated orange-peel/cluster slope, not screen grain.
			// Apply the original normal strength before adding the new slope.
			vec3 gradient = grain_field.yzw*0.025*finish_strength*grain_fade*amount;
			vec2 slope = -vec2(dot(gradient,normalize(finish_tangent)),dot(gradient,normalize(finish_binormal)));
			slope *= min(1.0,0.065/max(length(slope),0.000001));
			vec3 base = normalize(mix(vec3(0,0,1),normal,normal_strength));
			normal = normalize(vec3(base.xy/max(base.z,0.05)+slope,1.0));
			output_normal_depth = 1.0;
		}
	}
	if (wear_strength>0.0) {
		float footprint = max(length(dFdx(wear_position)),length(dFdy(wear_position)));
		vec2 masks = paint_wear(wear_position,normalize(wear_normal),footprint);
		float exposed = max(masks.x,masks.y);
		// Area coverage transition: intact dielectric paint and exposed
		// conductive aluminum, not a painted white highlight or fake AO.
		color = mix(color,substrate_color.rgb,exposed);
		metal = mix(metal,1.0,exposed);
		float substrate_r = clamp(substrate_roughness+0.10*masks.y,0.18,0.9);
		rough = mix(rough,substrate_r,exposed);
		// Removed coating does not retain its embossed micro-normal.
		// Keep the real chamfer's mesh normal; blend tangent map toward flat.
		normal = normalize(mix(normal,vec3(0,0,1),exposed));
	}
	ALBEDO = clamp(color,vec3(0),vec3(1));
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = base_specular;
	AO = ao_enabled ? orm.r : 1.0;
	NORMAL_MAP = normal*0.5+0.5;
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
