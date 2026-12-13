// Optical snow, frost and condensation. Zero cover is an exact bypass.
uniform vec3 cold_cover=vec3(0.0);
uniform bool cold_shelter=true;
float cold_hash(vec3 p){
	p=fract(p*0.1031);
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
float cold_noise(vec3 p){
	vec3 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(mix(cold_hash(i),cold_hash(i+vec3(1,0,0)),f.x),mix(cold_hash(i+vec3(0,1,0)),cold_hash(i+vec3(1,1,0)),f.x),f.y),mix(mix(cold_hash(i+vec3(0,0,1)),cold_hash(i+vec3(1,0,1)),f.x),mix(cold_hash(i+vec3(0,1,1)),cold_hash(i+vec3(1,1,1)),f.x),f.y),f.z);
}
vec3 cold_masks(vec3 p,vec3 n){
	float shelter=0.0;
	if(cold_shelter && p.y<4.14){
		shelter=smoothstep(-0.15,0.25,min(5.0-abs(p.x),2.2-abs(p.z+0.3)));
	}
	float up=smoothstep(0.15,0.82,n.y);
	float macro=cold_noise(p*0.17+vec3(19.0,5.0,7.0));
	float patch=macro*0.50+cold_noise(p*1.6)*0.37+cold_noise(p*5.7)*0.13;
	float snow=smoothstep(0.0,0.12,cold_cover.x)*(1.0-smoothstep(cold_cover.x-0.18,cold_cover.x+0.10,patch))*up*(1.0-shelter);
	float grain=mix(cold_noise(p*38.0),0.5,smoothstep(0.012,0.045,length(fwidth(p))));
	float crystal=smoothstep(0.30,0.70,grain);
	float frost=cold_cover.y*mix(0.12,0.85,crystal)*mix(0.32,1.0,up)*(1.0-0.65*shelter)*mix(0.30,1.0,patch);
	float condensation=cold_cover.z*mix(0.45,0.95,grain)*(1.0-snow)*(1.0-frost);
	return vec3(snow,frost,condensation);
}
// x = snow, y = frost, z = condensation. Applied after wetness.
vec3 cold_albedo(vec3 base,vec3 m){
	base*=1.0-0.20*m.z;
	base=mix(base,vec3(0.49,0.55,0.59),m.y*0.72);
	return mix(base,vec3(0.72,0.77,0.81),m.x);
}
float cold_roughness(float base,vec3 m){return mix(mix(mix(base,min(base,0.23),m.z),0.62,m.y),0.87,m.x);}
