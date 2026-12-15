// Static ecological suitability, not growth or a biological simulation.
// Local coordinates keep colonies attached to moving vegetation.
uniform float bio_colonization=0.0;
// Opt-in: preserve the historical path for other scenes and backends.
uniform bool organic_detail_lod=false;
float organic_distance_weight(float distance_m) {
	return organic_detail_lod ? 1.0-smoothstep(24.0,48.0,distance_m) : 1.0;
}
vec3 bio_cover(vec3 p,vec3 world_normal,float wood,float seed,float footprint,float distance_weight) {
	vec3 q=p+vec3(seed*13.0,seed*7.0,seed*19.0);
	float macro=cold_noise(q*3.1);
	float patch=cold_noise(q*17.0+vec3(3.0,8.0,1.0));
	float edge_weight=(1.0-smoothstep(0.008,0.04,footprint))*distance_weight;
	float grain_weight=(1.0-smoothstep(0.004,0.025,footprint))*distance_weight;
	float edge_detail=0.5;
	float grain=0.5;
	if (!organic_detail_lod || edge_weight>0.0) { edge_detail=mix(0.5,cold_noise(q*45.0+vec3(7.0,2.0,4.0)),edge_weight); }
	if (!organic_detail_lod || grain_weight>0.0) { grain=mix(0.5,cold_noise(q*92.0),grain_weight); }
	float exposure=clamp(0.47+0.38*world_normal.y-0.18*world_normal.z,0.0,1.0);
	float low=1.0-smoothstep(0.04,0.32,p.y);
	float suitability=mix(exposure,0.45*exposure+0.55*low,wood);
	float moss=smoothstep(0.57,0.64,macro*0.42+patch*0.28+suitability*0.32+0.12*(edge_detail-0.5))*bio_colonization;
	float lichen=smoothstep(0.62,0.67,macro*0.22+patch*0.66+edge_detail*0.12)*(1.0-moss)*bio_colonization;
	return vec3(moss,lichen,grain);
}
vec3 bio_albedo(vec3 substrate,vec3 cover,float moisture) {
	vec3 moss=mix(vec3(0.035,0.070,0.013),vec3(0.115,0.19,0.035),cover.z);
	moss*=mix(vec3(1.0),vec3(0.63,0.77,0.56),moisture);
	vec3 lichen=mix(vec3(0.23,0.27,0.18),vec3(0.47,0.49,0.32),cover.z)*mix(1.0,0.73,moisture);
	return mix(mix(substrate,lichen,cover.y*0.85),moss,cover.x*0.95);
}
float bio_roughness(float substrate,vec3 cover,float moisture) {
	return mix(mix(substrate,mix(0.94,0.78,moisture),cover.y),mix(0.97,0.72,moisture),cover.x);
}

// Bounded view-space relief gradient in the tangent frame; no extra mesh.
vec2 bio_normal_offset(vec3 n,vec3 t,vec3 b,vec3 dx,vec3 dy,float hx,float hy) {
	vec3 r1=cross(dy,n),r2=cross(n,dx);
	float det=dot(dx,r1);
	if (abs(det)<1e-12) { return vec2(0.0); }
	vec3 g=(r1*hx+r2*hy)/det;
	vec2 local=vec2(dot(g,t),dot(g,b));
	return -local*min(1.0,0.38/max(length(local),0.00001));
}
