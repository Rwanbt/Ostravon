shader_type sky;
// Single-pass optical cloud deck for reduced renderers. No half-res buffers,
// volumetric integration or 3D noise. Shares the native shadow footprint.
uniform sampler2D cloud_field : repeat_enable, filter_linear;
uniform float cloud_period_m=1600.0;
uniform vec2 cloud_phase;
uniform float cloud_base_m=120.0;
uniform float cloud_thickness_m=70.0;
uniform float cloud_coverage=0.5;
uniform float cloud_strength=1.0;
uniform float sky_energy=1.0;
uniform vec3 cloud_sun_direction;
uniform vec3 cloud_camera_origin;
void sky(){
	vec3 ray=normalize(EYEDIR);
	vec3 sun=normalize(cloud_sun_direction+vec3(0.0,0.00001,0.0));
	float daylight=smoothstep(-0.15,0.30,sun.y);
	float alignment=max(dot(ray,sun),0.0);
	vec3 horizon=mix(vec3(0.36,0.41,0.49),vec3(0.65,0.73,0.80),daylight);
	vec3 zenith=mix(vec3(0.045,0.075,0.14),vec3(0.10,0.26,0.50),daylight);
	vec3 atmosphere=mix(horizon,zenith,pow(max(ray.y,0.0),0.42));
	atmosphere+=vec3(0.95,0.78,0.59)*pow(alignment,24.0)*0.22*daylight;
	atmosphere=mix(vec3(0.15,0.17,0.18),atmosphere,smoothstep(-0.20,0.0,ray.y));
	float opacity=0.0;
	vec3 cloud=vec3(0.0);
	if(ray.y>0.015 && cloud_coverage>0.0){
		vec3 origin=AT_CUBEMAP_PASS ? vec3(0.0) : cloud_camera_origin;
		float distance_m=max(cloud_base_m+cloud_thickness_m*0.5-origin.y,1.0)/max(ray.y,0.015);
		vec2 uv=(origin.xz+ray.xz*distance_m)/max(cloud_period_m,1.0)+cloud_phase;
		float density=textureLod(cloud_field,uv,0.0).r;
		float edge=textureLod(cloud_field,uv+sun.xz*0.012,0.0).r;
		float body=smoothstep(1.0-cloud_coverage,1.12-cloud_coverage,density);
		float detail=textureLod(cloud_field,uv*5.0+vec2(0.13,0.37),0.0).r;
		opacity=clamp(body*cloud_strength,0.0,1.0)*smoothstep(0.015,0.10,ray.y);
		float light=clamp(0.68+(density-edge)*2.8+detail*0.18-body*0.30,0.25,1.0);
		cloud=mix(vec3(0.18,0.24,0.34),vec3(0.92,0.94,0.98)*light,daylight);
		cloud=mix(atmosphere,cloud,exp(-distance_m*0.00018));
	}
	float disk=smoothstep(0.999965,0.999989,alignment)*daylight;
	COLOR=max(mix(atmosphere+vec3(3.0,2.6,2.0)*disk,cloud,opacity)*sky_energy,vec3(0.0));
}
