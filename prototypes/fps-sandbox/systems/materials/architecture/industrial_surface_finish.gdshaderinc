// Opt-in continuous metric powder-coat finish. Same three caller maps.
// Broad changes describe material pigment/finish, not shadow or camouflage.
uniform float finish_strength : hint_range(0.0,1.0) = 0.0;
uniform float finish_macro_m : hint_range(0.12,2.0) = 0.45;
uniform float finish_grain_m : hint_range(0.003,0.018) = 0.008;
uniform float finish_scuff : hint_range(0.0,1.0) = 0.0;
uniform float finish_scuff_height : hint_range(0.05,0.8) = 0.25;

float finish_fade(float footprint,float scale) {
	return 1.0-smoothstep(0.12,0.65,footprint/scale);
}

// Analytic cubic value noise derivative, no finite difference samples.
vec4 finish_field(vec3 q) {
	vec3 i=floor(q);
	vec3 t=fract(q);
	vec3 f=t*t*(3.0-2.0*t);
	vec3 df=6.0*t*(1.0-t);
	float a=variation_hash(i);
	float b=variation_hash(i+vec3(1,0,0));
	float c=variation_hash(i+vec3(0,1,0));
	float d=variation_hash(i+vec3(1,1,0));
	float e=variation_hash(i+vec3(0,0,1));
	float g=variation_hash(i+vec3(1,0,1));
	float h=variation_hash(i+vec3(0,1,1));
	float j=variation_hash(i+vec3(1,1,1));
	float ab=mix(a,b,f.x);
	float cd=mix(c,d,f.x);
	float eg=mix(e,g,f.x);
	float hj=mix(h,j,f.x);
	float lo=mix(ab,cd,f.y);
	float hi=mix(eg,hj,f.y);
	return vec4(mix(lo,hi,f.z),mix(mix(b-a,d-c,f.y),mix(g-e,j-h,f.y),f.z)*df.x,
		mix(cd-ab,hj-eg,f.z)*df.y,(hi-lo)*df.z);
}

vec4 finish_signals(vec3 p,vec3 n,vec3 half_size,float footprint,vec4 grain_field) {
	float broad=(2.0*variation_noise(p/finish_macro_m+vec3(17,43,11))-1.0)*finish_fade(footprint,finish_macro_m);
	float medium=(2.0*variation_noise(p/(finish_macro_m*0.36)+vec3(67,11,29))-1.0)*finish_fade(footprint,finish_macro_m*0.36);
	float macro_signal=0.72*broad+0.28*medium;
	float grain=(grain_field.x-0.5)*finish_fade(footprint,finish_grain_m);
	float height=p.y+half_size.y;
	float cap=min(finish_scuff_height,half_size.y);
	float scuff=0.0;
	if (finish_scuff>0.0 && height>=0.0 && height<cap) {
		float patch=variation_noise(p/vec3(0.12,0.045,0.12)+vec3(71,13,39));
		scuff=finish_scuff*(1.0-smoothstep(0.25,0.85,abs(n.y)))
			*(1.0-smoothstep(cap*0.15,cap,height))*smoothstep(0.42,0.78,patch)*finish_fade(footprint,0.045);
	}
	return vec4(1.0+finish_strength*(0.30*macro_signal+0.055*grain+0.16*scuff),
		finish_strength*(0.12*macro_signal+0.10*grain-0.12*scuff),scuff*finish_strength,grain*finish_strength);
}
