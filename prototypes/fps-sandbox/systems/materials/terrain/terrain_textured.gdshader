shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://systems/lighting/cinematic_cold.gdshaderinc"
#include "res://systems/materials/terrain/puddle_ripples.gdshaderinc"
#include "res://systems/materials/terrain/snow_relief.gdshaderinc"

uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 soil_tint : source_color = vec4(1.0);
uniform vec4 rock_tint : source_color = vec4(1.0);
uniform vec4 sand_tint : source_color = vec4(1.0);
uniform vec4 grass_tint : source_color = vec4(1.0);
uniform vec4 tile_scales = vec4(0.25, 0.42, 0.67, 0.40);
uniform vec4 normal_strengths = vec4(1.0);
uniform vec4 roughness_factors = vec4(1.0);
uniform vec4 metallic_factors = vec4(1.0);
uniform vec2 slope_range = vec2(0.06, 0.32);
uniform vec2 sand_range = vec2(-0.65, 0.55);
uniform vec2 grass_range = vec2(-0.2, 1.15);
// Optional exact-zero layer rejection. No weight threshold or re-normalization.
uniform bool terrain_sparse_layers=false;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
// Opt-in shallow-water approximation; no extra texture reads or geometry.
uniform bool puddles_enabled = false;
uniform bool puddle_shelter = true;
uniform float puddle_retention : hint_range(0.0, 1.0) = 0.65;
uniform float puddle_roughness : hint_range(0.035, 0.25) = 0.075;
uniform float macro_strength : hint_range(0.0, 1.0) = 0.14;
// Optional natural breakup of existing automatic transition bands.
// Painted coverage is unchanged; no new material texture fetches.
uniform float patch_strength : hint_range(0.0, 1.0) = 0.0;
// Optional multi-scale albedo breakup, including homogeneous/painted surfaces.
// Material identity, paint, normal gradients and all PBR data remain unchanged.
uniform float breakup_strength : hint_range(0.0, 1.0) = 0.0;
uniform float breakup_scale_m : hint_range(2.0, 64.0) = 8.0;
varying vec3 terrain_world_position;
varying vec3 terrain_world_normal;
varying vec3 terrain_substrate_position;
varying vec3 terrain_relief_normal;
varying float terrain_snow_geometry;
varying vec4 terrain_paint;

float terrain_hash(vec2 p) {
	vec3 h = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float terrain_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(terrain_hash(cell), terrain_hash(cell + vec2(1.0, 0.0)), f.x),
		mix(terrain_hash(cell + vec2(0.0, 1.0)), terrain_hash(cell + vec2(1.0)), f.x), f.y);
}

#include "res://systems/materials/terrain/terrain_litter.gdshaderinc"

float breakup_band(vec2 q, float pixel_footprint) {
	float signal = 2.0 * smoothstep(0.12, 0.88, terrain_noise(q)) - 1.0;
	return signal * (1.0 - smoothstep(0.15, 0.65, pixel_footprint));
}

float breakup_gain(vec2 p, float footprint) {
	float frequency = 1.0 / clamp(breakup_scale_m, 2.0, 64.0);
	vec2 q = p * frequency;
	float broad = breakup_band(q + vec2(19.0, 43.0), footprint * frequency);
	// Rotate only the noise domain (orthonormal basis), never the texture UVs.
	vec2 secondary = vec2(dot(q, vec2(0.8, -0.6)), dot(q, vec2(0.6, 0.8)));
	float medium = breakup_band(secondary * 2.7 + vec2(67.0, 11.0), footprint * frequency * 2.7);
	return 1.0 + 0.42 * clamp(breakup_strength, 0.0, 1.0) * (0.7 * broad + 0.3 * medium);
}

// Keep weights identical to terrain_reference.gdshader and CPU fixture.
vec4 terrain_weights(vec3 world_position, vec3 world_normal, vec4 paint, float footprint) {
	float slope = 1.0 - clamp(normalize(world_normal).y, 0.0, 1.0);
	float rock = smoothstep(slope_range.x, slope_range.y, slope);
	float sand = (1.0 - smoothstep(sand_range.x, sand_range.y, world_position.y)) * (1.0 - rock);
	float grass = smoothstep(grass_range.x, grass_range.y, world_position.y) * (1.0 - rock - sand);
	vec4 automatic = vec4(1.0 - rock - sand - grass, rock, sand, grass);
	if (patch_strength > 0.0) {
		vec2 q = world_position.xz * 0.34;
		float amplitude = patch_strength * (1.0 - smoothstep(0.25, 0.85, footprint * 0.34));
		vec4 noise = vec4(terrain_noise(q), terrain_noise(q + vec2(31.0, 17.0)),
			terrain_noise(q + vec2(61.0, 37.0)), terrain_noise(q + vec2(97.0, 53.0)));
		automatic *= mix(vec4(1.0), mix(vec4(0.25), vec4(1.75), noise), amplitude);
		automatic /= max(dot(automatic, vec4(1.0)), 0.0001);
	}
	paint = clamp(paint, vec4(0.0), vec4(1.0));
	float coverage = dot(paint, vec4(1.0));
	return automatic * (1.0 - min(coverage, 1.0)) + paint / max(coverage, 1.0);
}

// Original maps use OpenGL +Y (v down, tangent Y up). Convert to height
// gradient along world X,+Z before blending; projection onto the actual
// slope then keeps the neutral map neutral and avoids a tangent seam.
vec2 planar_gradient(vec2 rg, float strength) {
	vec2 xy = rg * 2.0 - 1.0;
	float z = sqrt(max(1.0 - dot(xy, xy), 0.01));
	return vec2(-xy.x, xy.y) * strength / z;
}

void vertex() {
	terrain_substrate_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	terrain_world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	terrain_relief_normal = terrain_world_normal;
	terrain_snow_geometry = 0.0;
	if (snow_relief_enabled && snow_relief_depth>0.0 && cold_cover.x>0.0) {
		vec2 p=terrain_substrate_position.xz;
		float up=normalize(terrain_world_normal).y;
		if (snow_relief_region(p)>0.0 && up>0.45) {
			float height=snow_relief_height(p,up);
			terrain_snow_geometry=snow_relief_coverage(p,up);
			float dx=snow_relief_height(p+vec2(0.5,0.0),up)-snow_relief_height(p-vec2(0.5,0.0),up);
			float dz=snow_relief_height(p+vec2(0.0,0.5),up)-snow_relief_height(p-vec2(0.0,0.5),up);
			terrain_relief_normal=normalize(normalize(terrain_world_normal)-vec3(dx,0.0,dz));
			VERTEX+=inverse(mat3(MODEL_MATRIX))*vec3(0.0,height,0.0);
			NORMAL=normalize(transpose(mat3(MODEL_MATRIX))*terrain_relief_normal);
		}
	}
	terrain_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	terrain_paint = COLOR;
}

void fragment() {
	vec2 p = terrain_world_position.xz;
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	float footprint = max(length(dx), length(dy));
	vec4 weights = terrain_weights(terrain_substrate_position, terrain_world_normal, terrain_paint, footprint);
	// No fract() before sampling: continuous world UVs, explicit metric
	// derivatives per layer and hardware repeat/mip filtering across chunks.
	vec2 soil_uv = p * tile_scales.x;
	vec2 rock_uv = p * tile_scales.y;
	vec2 sand_uv = p * tile_scales.z;
	vec2 grass_uv = p * tile_scales.w;
	vec2 soil_dx = dx * tile_scales.x;
	vec2 rock_dx = dx * tile_scales.y;
	vec2 sand_dx = dx * tile_scales.z;
	vec2 grass_dx = dx * tile_scales.w;
	vec2 soil_dy = dy * tile_scales.x;
	vec2 rock_dy = dy * tile_scales.y;
	vec2 sand_dy = dy * tile_scales.z;
	vec2 grass_dy = dy * tile_scales.w;
	// At most 4 layers x 3 textureGrad fetches. All explicit gradients
	// are evaluated before branching, so mip selection stays unchanged.
	vec3 soil_color=vec3(0.0);
	vec3 soil_pbr=vec3(0.0);
	vec2 soil_gradient=vec2(0.0);
	if (!terrain_sparse_layers || weights.x!=0.0) {
		soil_color=textureGrad(soil_albedo,soil_uv,soil_dx,soil_dy).rgb*soil_tint.rgb*weights.x;
		soil_pbr=textureGrad(soil_orm,soil_uv,soil_dx,soil_dy).rgb;
		soil_gradient=planar_gradient(textureGrad(soil_normal,soil_uv,soil_dx,soil_dy).rg,normal_strengths.x)*weights.x;
	}
	vec3 rock_color=vec3(0.0);
	vec3 rock_pbr=vec3(0.0);
	vec2 rock_gradient=vec2(0.0);
	if (!terrain_sparse_layers || weights.y!=0.0) {
		rock_color=textureGrad(rock_albedo,rock_uv,rock_dx,rock_dy).rgb*rock_tint.rgb*weights.y;
		rock_pbr=textureGrad(rock_orm,rock_uv,rock_dx,rock_dy).rgb;
		rock_gradient=planar_gradient(textureGrad(rock_normal,rock_uv,rock_dx,rock_dy).rg,normal_strengths.y)*weights.y;
	}
	vec3 sand_color=vec3(0.0);
	vec3 sand_pbr=vec3(0.0);
	vec2 sand_gradient=vec2(0.0);
	if (!terrain_sparse_layers || weights.z!=0.0) {
		sand_color=textureGrad(sand_albedo,sand_uv,sand_dx,sand_dy).rgb*sand_tint.rgb*weights.z;
		sand_pbr=textureGrad(sand_orm,sand_uv,sand_dx,sand_dy).rgb;
		sand_gradient=planar_gradient(textureGrad(sand_normal,sand_uv,sand_dx,sand_dy).rg,normal_strengths.z)*weights.z;
	}
	vec3 grass_color=vec3(0.0);
	vec3 grass_pbr=vec3(0.0);
	vec2 grass_gradient=vec2(0.0);
	if (!terrain_sparse_layers || weights.w!=0.0) {
		grass_color=textureGrad(grass_albedo,grass_uv,grass_dx,grass_dy).rgb*grass_tint.rgb*weights.w;
		grass_pbr=textureGrad(grass_orm,grass_uv,grass_dx,grass_dy).rgb;
		grass_gradient=planar_gradient(textureGrad(grass_normal,grass_uv,grass_dx,grass_dy).rg,normal_strengths.w)*weights.w;
	}
	vec3 color=soil_color+rock_color+sand_color+grass_color;
	float occlusion = dot(weights, vec4(soil_pbr.r, rock_pbr.r, sand_pbr.r, grass_pbr.r));
	float roughness = dot(weights, vec4(soil_pbr.g, rock_pbr.g, sand_pbr.g, grass_pbr.g) * roughness_factors);
	float metal = dot(weights, vec4(soil_pbr.b, rock_pbr.b, sand_pbr.b, grass_pbr.b) * metallic_factors);
	vec2 gradient=soil_gradient+rock_gradient+sand_gradient+grass_gradient;
	vec3 base_normal = normalize(terrain_relief_normal);
	vec3 world_gradient = vec3(gradient.x, 0.0, gradient.y);
	world_gradient -= base_normal * dot(base_normal, world_gradient);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(base_normal - world_gradient), 0.0)).xyz);
	float macro_noise = mix(terrain_noise(p * 0.23), 0.5, smoothstep(0.25, 0.85, footprint * 0.23));
	float patch_noise = mix(terrain_noise(p * 1.7 + vec2(17.0, 9.0)), 0.5, smoothstep(0.25, 0.85, footprint * 1.7));
	color *= 1.0 + (macro_noise * 2.0 - 1.0) * clamp(macro_strength, 0.0, 1.0);
	if (breakup_strength > 0.0) {
		color *= breakup_gain(p, footprint);
	}
	float local_wet = clamp(wetness, 0.0, 1.0) * mix(0.35, 1.0,
		1.0 - smoothstep(-0.45, 0.9, terrain_substrate_position.y + (patch_noise - 0.5) * 0.4));
	ALBEDO = color * mix(1.0, 0.58, local_wet * (1.0 - metal));
	ROUGHNESS = mix(roughness, min(roughness, 0.28), local_wet);
	METALLIC = metal;
	AO = occlusion;
	vec3 litter_substrate=ALBEDO;
	if (litter_enabled) {
		vec2 field_uv=(p+vec2(256.0))/512.0;
		vec2 habitat=texture(litter_field,field_uv).rg;
		float inside=step(0.0,field_uv.x)*step(field_uv.x,1.0)*step(0.0,field_uv.y)*step(field_uv.y,1.0);
		float pad_guard=smoothstep(1.0,5.0,length(max(abs(p)-vec2(10.0,13.0),vec2(0.0))));
		vec3 leaf;
		float decay;
		vec4 litter=litter_fragment(p,footprint,habitat*inside*pad_guard,base_normal.y,length(VERTEX),leaf,decay);
		vec3 humus=mix(vec3(0.075,0.049,0.026),vec3(0.035,0.025,0.014),decay);
		vec3 twig=vec3(0.20,0.12,0.065);
		float organic=max(litter.x,max(litter.y,litter.z));
		float wet_tone=mix(1.0,0.59,local_wet);
		ALBEDO=mix(mix(mix(ALBEDO,humus*wet_tone,litter.x),leaf*wet_tone,litter.y),twig*wet_tone,litter.z);
		ROUGHNESS=mix(ROUGHNESS,mix(0.94,0.65,local_wet),organic);
		AO=mix(AO,0.77,litter.x);
		METALLIC*=1.0-organic;
		vec3 vx=dFdx(VERTEX),vy=dFdy(VERTEX);
		vec3 n=normalize(NORMAL),r1=cross(vy,n),r2=cross(n,vx);
		float det=dot(vx,r1);
		float hx=dFdx(litter.w),hy=dFdy(litter.w);
		if (abs(det)>1e-12 && (!organic_detail_lod || abs(hx)+abs(hy)>0.0)) {
			vec3 g=(r1*hx+r2*hy)/det;
			NORMAL=normalize(n-g*min(1.0,0.35/max(length(g),0.00001)));
		}
	}
	vec3 m=vec3(0.0);
	if (dot(cold_cover,cold_cover)>0.0) {
		m=cold_masks(terrain_substrate_position,normalize(terrain_world_normal));
		m.x=max(m.x,terrain_snow_geometry);
	}
	if (puddles_enabled && puddle_retention > 0.0 && wetness > 0.35) {
		// World-space micro-depressions are below the mesh resolution. Suppress
		// standing water on steep slopes and dense grass, rather than flooding hills.
		float slope = 1.0 - clamp(base_normal.y, 0.0, 1.0);
		float flatness = 1.0 - smoothstep(0.0015, 0.024, slope);
		float basin = terrain_noise(p * 0.56 + vec2(47.0, 13.0)) * 0.72
			+ terrain_noise(p * 1.75 + vec2(8.0, 29.0)) * 0.28;
		float fill = smoothstep(0.35, 1.0, wetness) * puddle_retention;
		float level = mix(0.08, 0.61, fill);
		float edge = max(fwidth(basin), 0.025);
		float water = (1.0 - smoothstep(level-edge, level+edge, basin))
			* flatness * (1.0 - weights.w * 0.9) * smoothstep(0.35, 0.55, wetness);
		// Canopy footprint matches the lab; no standing water under the roof.
		float shelter = smoothstep(-0.15, 0.25, min(5.0-abs(p.x),2.2-abs(p.y+0.3)));
		water *= puddle_shelter ? 1.0 - shelter : 1.0;
		water *= 1.0-m.x;
		if (litter_enabled) { ALBEDO=mix(ALBEDO,litter_substrate,water); }
		ALBEDO *= mix(1.0, 0.76, water);
		ROUGHNESS = mix(ROUGHNESS, puddle_roughness, water);
		NORMAL = normalize(mix(NORMAL, normalize((VIEW_MATRIX * vec4(ripple_water_normal(p,footprint),0.0)).xyz), water));
		METALLIC = mix(METALLIC, 0.0, water);
		SPECULAR = mix(0.5, 0.35, water);
	}
	if (dot(cold_cover,cold_cover)>0.0) {
		ALBEDO=cold_albedo(ALBEDO,m);
		ROUGHNESS=cold_roughness(ROUGHNESS,m);
		METALLIC*=1.0-max(m.x,m.y*0.7);
		NORMAL=normalize(mix(NORMAL,normalize((VIEW_MATRIX*vec4(base_normal,0.0)).xyz),m.x*0.7));
		if (terrain_snow_geometry>0.0) {
			float layer=smoothstep(0.0,0.5,terrain_snow_geometry)*m.x;
			vec2 snow_gradient=snow_surface_gradient(p,footprint);
			vec3 snow_normal=normalize(base_normal-vec3(snow_gradient.x,0.0,snow_gradient.y));
			NORMAL=normalize(mix(NORMAL,normalize((VIEW_MATRIX*vec4(snow_normal,0.0)).xyz),layer));
			AO=mix(AO,0.96,layer);
			ALBEDO*=mix(1.0,mix(0.94,1.02,terrain_noise(p*2.7)),layer);
		}
	}
}
