// Review-only direct-light treatment. Standard BRDF equations, not engine-internal code.
// Appended only to the local terrain variant; material maps and native shader remain intact.
uniform sampler2D cloud_field : filter_linear, repeat_enable;
uniform float cloud_period_m = 1600.0;
uniform vec2 cloud_phase = vec2(0.0);
uniform float cloud_altitude_m = 210.0;
uniform vec3 cloud_sun_direction = vec3(0.0,1.0,0.0);
uniform float cloud_coverage : hint_range(0.0,1.0) = 0.43;
uniform float cloud_shadow_strength : hint_range(0.0,1.0) = 0.0;

float cloud_direct_transmission(vec3 position) {
	if (cloud_shadow_strength <= 0.0 || cloud_sun_direction.y <= 0.05 || position.y >= cloud_altitude_m) {
		return 1.0;
	}
	float distance = (cloud_altitude_m - position.y) / cloud_sun_direction.y;
	vec2 uv = (position.xz + cloud_sun_direction.xz * distance) / cloud_period_m + cloud_phase;
	float field = textureLod(cloud_field, uv, 0.0).r;
	float density = smoothstep(1.0 - cloud_coverage, 1.0 - cloud_coverage + 0.12, field);
	return 1.0 - clamp(cloud_shadow_strength,0.0,1.0) * density;
}
void light() {
	float nl = max(dot(NORMAL,LIGHT),0.0);
	if (nl > 0.0) {
		float direct = LIGHT_IS_DIRECTIONAL ? cloud_direct_transmission(terrain_world_position) : 1.0;
		vec3 radiance = LIGHT_COLOR * ATTENUATION * direct;
		vec3 h = normalize(LIGHT + VIEW);
		float nv = max(dot(NORMAL,VIEW),0.001);
		float nh = max(dot(NORMAL,h),0.0);
		float lh = clamp(dot(LIGHT,h),0.0,1.0);
		float r = clamp(ROUGHNESS,0.08,1.0);
		// Rough diffuse response and standard GGX microfacet reflection.
		float fd90 = 0.5 + 2.0 * r * lh * lh;
		float fd = (1.0 + (fd90-1.0)*pow(1.0-nl,5.0)) * (1.0 + (fd90-1.0)*pow(1.0-nv,5.0));
		DIFFUSE_LIGHT += radiance * (nl * fd * (1.0-METALLIC) / PI);
		float a2 = r*r*r*r;
		float denom = nh*nh*(a2-1.0)+1.0;
		float distribution = a2 / max(PI*denom*denom,0.00001);
		float visibility = 0.5 / max(nl*sqrt(nv*nv*(1.0-a2)+a2)+nv*sqrt(nl*nl*(1.0-a2)+a2),0.001);
		vec3 f0 = mix(vec3(0.04),ALBEDO,METALLIC);
		vec3 fresnel = f0 + (vec3(1.0)-f0)*pow(1.0-lh,5.0);
		SPECULAR_LIGHT += radiance * (nl*distribution*visibility) * fresnel * SPECULAR_AMOUNT;
	}
}
