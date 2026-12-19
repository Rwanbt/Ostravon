shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform sampler2D cloud_field : repeat_enable, filter_linear;
uniform float cloud_period_m = 1600.0;
uniform float cloud_altitude_m = 210.0;
uniform vec3 cloud_sun_direction = vec3(0.0, 1.0, 0.0);
uniform vec2 cloud_phase = vec2(0.0);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.43;
uniform bool cloud_volume_shape = false;
uniform sampler3D cloud_volume : repeat_enable, filter_linear;
uniform float cloud_base_m = 160.0;
uniform float cloud_thickness_m = 100.0;
uniform bool cloud_cached_projection=false;
uniform sampler2D cloud_projection : repeat_enable, filter_linear;
uniform vec3 cloud_projection_sun=vec3(0.0);
uniform bool cloud_soft_projection=false;
// Independent experimental interpolation path. Default is fragment projection.
uniform bool cloud_cached_vertex_uv=false;
uniform bool cloud_sculpted_volume = false;
#include "res://systems/lighting/cinematic_cloud_density.gdshaderinc"
varying vec3 world_position;
varying vec2 cached_uv;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (cloud_cached_vertex_uv && cloud_cached_projection && cloud_volume_shape) {
		vec3 baked_sun=dot(cloud_projection_sun,cloud_projection_sun)>0.1 ? cloud_projection_sun : cloud_sun_direction;
		cached_uv=(world_position.xz+baked_sun.xz*(cloud_base_m-world_position.y)/max(baked_sun.y,0.05))/cloud_period_m+cloud_phase;
	}
}

void fragment() {
	if (cloud_volume_shape) {
		// tau=ln(2) corresponds to 50% transmission. A shadow-map silhouette
		// is still binary; this is not fractional volumetric transmittance.
		if (cloud_cached_projection && world_position.y < cloud_base_m) {
			vec3 baked_sun=dot(cloud_projection_sun,cloud_projection_sun)>0.1 ? cloud_projection_sun : cloud_sun_direction;
			vec2 uv=cloud_cached_vertex_uv ? cached_uv : (world_position.xz+baked_sun.xz*(cloud_base_m-world_position.y)/max(baked_sun.y,0.05))/cloud_period_m+cloud_phase;
			float opacity=textureLod(cloud_projection,uv,0.0).r;
			if (cloud_soft_projection) {
				// World-anchored ordered coverage, independent of screen position
				// and proxy tile elevation. Native filtering blends the mask.
				vec2 cell=floor((uv-cloud_phase)*cloud_period_m*2.0);
				float threshold=fract(52.9829189*fract(dot(cell,vec2(0.06711056,0.00583715))));
				ALPHA=opacity>threshold ? 1.0 : 0.0;
			} else {
				ALPHA=opacity>=0.5 ? 1.0 : 0.0;
			}
		} else {
			ALPHA = cloud_solar_optical_depth(world_position,cloud_sun_direction,0.69314718) >= 0.69314718 ? 1.0 : 0.0;
		}
	} else {
		// Intersect the actual cloud plane from this proxy, preserving the sun ray.
		vec2 projected = world_position.xz + cloud_sun_direction.xz *
			(cloud_altitude_m - world_position.y) / max(cloud_sun_direction.y, 0.05);
		float density = textureLod(cloud_field, projected / cloud_period_m + cloud_phase, 0.0).r;
		float threshold = 1.0 - cloud_coverage + 0.06;
		ALPHA = cloud_sun_direction.y > 0.05 && world_position.y < cloud_altitude_m &&
			density >= threshold ? 1.0 : 0.0;
	}
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = vec3(1.0);
}
