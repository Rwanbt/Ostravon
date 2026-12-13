// World-space, finite-lifetime capillary wave packets. Two offset cell grids
// avoid visible regular spacing; the radius stays inside its generating cell.
uniform bool puddle_ripples_enabled = false;
uniform float puddle_ripple_strength : hint_range(0.0,1.0) = 0.65;
uniform float puddle_ripple_phase = 0.0;
uniform float puddle_ripple_rate : hint_range(0.0,1.0) = 0.0;

float ripple_hash(vec2 p) {
	vec3 h=fract(p.xyx*vec3(0.1031,0.1030,0.0973));
	h+=dot(h,h.yzx+33.33);
	return fract((h.x+h.y)*h.z);
}

vec2 ripple_packet(vec2 p,float cell_size,float phase,float rate) {
	vec2 cell=floor(p/cell_size);
	float clock=phase+2.0*ripple_hash(cell+vec2(17.0,37.0));
	float age=mod(clock,2.0);
	float cycle=mod(floor(clock*0.5),32.0);
	vec2 seed=cell+vec2(7.31,13.71)*cycle;
	vec2 center=(cell+mix(vec2(0.40),vec2(0.60),vec2(ripple_hash(seed+9.0),ripple_hash(seed+61.0))))*cell_size;
	vec2 offset=p-center;
	float distance_m=length(offset);
	float radius=age*0.20;
	float band=distance_m-radius;
	float spatial_envelope=1.0-smoothstep(0.012,0.075,abs(band));
	float lifetime=smoothstep(0.0,0.10,age)*(1.0-smoothstep(0.58,1.0,age));
	float event_weight=smoothstep(0.0,0.12,rate-ripple_hash(seed+vec2(89.0,11.0))*0.88);
	float wave=cos(band*TAU/0.075)*spatial_envelope*lifetime*event_weight;
	return offset/max(distance_m,0.001)*wave;
}

vec3 ripple_water_normal(vec2 p,float footprint) {
	float detail=1.0-smoothstep(0.015,0.075,footprint);
	vec2 slope=vec2(0.0);
	if (puddle_ripples_enabled && puddle_ripple_strength>0.0 && puddle_ripple_rate>0.0 && detail>0.0) {
		slope=(ripple_packet(p,0.80,puddle_ripple_phase,puddle_ripple_rate)
			+0.65*ripple_packet(p+vec2(17.37,9.13),0.94,puddle_ripple_phase+0.71,puddle_ripple_rate))
			*0.18*puddle_ripple_strength*detail;
	}
	return normalize(vec3(slope.x,1.0,slope.y));
}
