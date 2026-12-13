// Bounded visual displacement on the existing near terrain grid.
// This does not change collision or claim physical snow mass.
uniform bool snow_relief_enabled=false;
uniform float snow_relief_depth : hint_range(0.0,0.12)=0.08;

float snow_relief_region(vec2 p){
	float near_weight=1.0-smoothstep(38.0,49.0,max(abs(p.x),abs(p.y)));
	// Keep the entire industrial foundation and its immediate edge clear of
	// displaced terrain, irrespective of the artist's optical shelter switch.
	vec2 outside=max(abs(p-vec2(0.0,2.0))-vec2(7.5,9.0),vec2(0.0));
	return near_weight*smoothstep(0.5,2.5,length(outside));
}

float snow_relief_coverage(vec2 p,float upward){
	float patch=cold_noise(vec3(p*0.17,5.0))*0.65+cold_noise(vec3(p*0.47,11.0))*0.35;
	float coverage=smoothstep(0.0,0.12,cold_cover.x)*(1.0-smoothstep(cold_cover.x-0.18,cold_cover.x+0.10,patch));
	return coverage*smoothstep(0.45,0.88,upward)*snow_relief_region(p);
}

float snow_relief_height(vec2 p,float upward){
	return snow_relief_depth*snow_relief_coverage(p,upward)*mix(0.48,1.0,cold_noise(vec3(p*0.32,23.0)));
}

// Analytic gradient of a smooth value-noise lattice; a new snow layer must
// not inherit the repeating gravel/soil normal pattern of its substrate.
vec2 snow_noise_gradient(vec2 q){
	vec2 i=floor(q), t=fract(q);
	vec2 f=t*t*(3.0-2.0*t), df=6.0*t*(1.0-t);
	float a=cold_hash(vec3(i,31.0));
	float b=cold_hash(vec3(i+vec2(1,0),31.0));
	float c=cold_hash(vec3(i+vec2(0,1),31.0));
	float d=cold_hash(vec3(i+vec2(1),31.0));
	return vec2(mix(b-a,d-c,f.y)*df.x,mix(c-a,d-b,f.x)*df.y);
}
vec2 snow_surface_gradient(vec2 p,float footprint){
	float coarse=1.0-smoothstep(0.20,0.70,footprint*4.0);
	float fine=1.0-smoothstep(0.20,0.70,footprint*18.0);
	return snow_noise_gradient(p*4.0)*0.065*coarse+snow_noise_gradient(p*18.0+vec2(41.0,13.0))*0.045*fine;
}
