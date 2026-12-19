// Branch-local periodic grain, with no world-space texture swimming.
// This models appearance, not growth rings or a measured wood species.
vec3 wood_pattern(vec2 uv,float dry) {
	float a=uv.x*6.28318530718;
	float bend=0.24*sin(uv.y*13.0+sin(a*3.0)*1.3)+0.13*sin(uv.y*29.0+a*2.0);
	float longitudinal=0.5+0.5*cos(a*7.0+bend);
	float cracks=pow(longitudinal,12.0)*mix(0.55,1.0,0.5+0.5*sin(uv.y*19.0+a*4.0));
	float fibres=0.5+0.5*cos(a*21.0+0.7*sin(uv.y*22.0+a*3.0));
	float scales=0.5+0.5*sin(uv.y*32.0+sin(a*5.0)*2.1);
	float height=0.00022*(1.0-cracks)+0.000055*fibres+0.00004*scales*(1.0-dry);
	float tone=0.92+0.20*fibres-0.42*cracks+0.09*scales*(1.0-dry);
	return vec3(height,tone,cracks);
}
