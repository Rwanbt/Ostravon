// Review-only direct-light treatment. Standard BRDF equations, not engine-internal code.
// Appended only to the local terrain variant; material maps and native shader remain intact.
uniform sampler2D cloud_field : filter_linear, repeat_enable;
uniform float cloud_period_m = 1600.0;
uniform vec2 cloud_phase = vec2(0.0);
uniform float cloud_altitude_m = 210.0;
uniform vec3 cloud_sun_direction = vec3(0.0,1.0,0.0);
uniform float cloud_coverage : hint_range(0.0,1.0) = 0.43;
uniform float cloud_shadow_strength : hint_range(0.0,1.0) = 0.0;
uniform bool cloud_cached_projection=false;
uniform sampler2D cloud_projection : repeat_enable, filter_linear;
uniform vec3 cloud_projection_sun=vec3(0.0);
uniform float cloud_base_m=160.0;

float cloud_direct_transmission(vec3 position) {
	if (cloud_shadow_strength <= 0.0 || cloud_sun_direction.y <= 0.05 || position.y >= cloud_altitude_m) {
		return 1.0;
	}
	if (cloud_cached_projection && position.y < cloud_base_m) {
		vec3 baked_sun=dot(cloud_projection_sun,cloud_projection_sun)>0.1 ? cloud_projection_sun : cloud_sun_direction;
		vec2 uv=(position.xz+baked_sun.xz*(cloud_base_m-position.y)/max(baked_sun.y,0.05))/cloud_period_m+cloud_phase;
		// Integrate a small finite solar footprint without a binary mask or grain.
		vec2 d=vec2(1.6/cloud_period_m,0.0);
		float opacity=textureLod(cloud_projection,uv,0.0).r*0.50;
		opacity+=0.125*(textureLod(cloud_projection,uv+d,0.0).r+textureLod(cloud_projection,uv-d,0.0).r+
			textureLod(cloud_projection,uv+d.yx,0.0).r+textureLod(cloud_projection,uv-d.yx,0.0).r);
		return 1.0-cloud_shadow_strength*opacity;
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
		float diffuse_weight = nl * fd * (1.0-METALLIC);
		#ifdef CLOUD_LEAF_BRDF
		// Blend reflected and transmitted diffuse response; both obey the
		// same native light attenuation and cloud optical shadow.
		DIFFUSE_LIGHT += radiance * mix(vec3(diffuse_weight),vec3(1.0-METALLIC),BACKLIGHT) / PI;
		#else
		DIFFUSE_LIGHT += radiance * (diffuse_weight / PI);
		#endif
		float a2 = r*r*r*r;
		float denom = nh*nh*(a2-1.0)+1.0;
		float distribution = a2 / max(PI*denom*denom,0.00001);
		float visibility = 0.5 / max(nl*sqrt(nv*nv*(1.0-a2)+a2)+nv*sqrt(nl*nl*(1.0-a2)+a2),0.001);
		vec3 f0 = mix(vec3(0.04),ALBEDO,METALLIC);
		#ifdef CLOUD_LEAF_BRDF
		f0=mix(vec3(botanical_f0),ALBEDO,METALLIC);
		#endif
		#ifdef CLOUD_ORM_BRDF
		f0=mix(vec3(0.16*orm_specular*orm_specular),ALBEDO,METALLIC);
		if (orm_aniso_amount>0.001) {
			vec3 tangent=orm_axis_view-NORMAL*dot(NORMAL,orm_axis_view);
			if (dot(tangent,tangent)>0.0001) {
				tangent=normalize(tangent);
				vec3 bitangent=cross(NORMAL,tangent);
				float aspect=sqrt(max(1.0-0.9*orm_aniso_amount,0.1));
				float ax=max(r*r/aspect,0.0064);
				float ay=max(r*r*aspect,0.0064);
				vec3 m=vec3(dot(h,tangent)/ax,dot(h,bitangent)/ay,nh);
				float q=dot(m,m);
				distribution=1.0/max(PI*ax*ay*q*q,0.00001);
				float vv=length(vec3(ax*dot(VIEW,tangent),ay*dot(VIEW,bitangent),nv));
				float ll=length(vec3(ax*dot(LIGHT,tangent),ay*dot(LIGHT,bitangent),nl));
				visibility=0.5/max(nl*vv+nv*ll,0.001);
			}
		}
		#endif
		vec3 fresnel = f0 + (vec3(1.0)-f0)*pow(1.0-lh,5.0);
		SPECULAR_LIGHT += radiance * (nl*distribution*visibility) * fresnel * SPECULAR_AMOUNT;
	}
	#ifdef CLOUD_LEAF_BRDF
	else if (dot(BACKLIGHT,BACKLIGHT)>0.0) {
		float direct=LIGHT_IS_DIRECTIONAL ? cloud_direct_transmission(terrain_world_position) : 1.0;
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * direct * BACKLIGHT * (1.0-METALLIC) / PI;
	}
	#endif
}
