// Optional dynamic water film. Default zero leaves original material outputs intact.
// This review mask represents the authored canopy, not general rain collision.
uniform float climate_wetness : hint_range(0.0,1.0) = 0.0;
uniform bool climate_shelter = false;
uniform bool climate_runoff_enabled = false;
uniform float climate_runoff_strength : hint_range(0.0,1.0) = 0.65;
uniform float climate_runoff_phase = 0.0;

// Gravity-aligned, world-space rivulets. This models optical wet streaks,
// not a water-mass simulation. Repeat length is compatible with the 8 m clock.
float climate_runoff_hash(float lane) {
	return fract(sin(lane*127.1+311.7)*43758.5453);
}

float climate_runoff_film(vec3 p,vec3 n,float film) {
	if (!climate_runoff_enabled || climate_runoff_strength<=0.0 || film<=0.06) { return film; }
	float slope=length(n.xz);
	float gravity=smoothstep(0.20,0.65,slope)*smoothstep(-0.18,0.0,n.y);
	if (gravity<=0.0) { return film; }
	vec3 tangent=vec3(n.z,0.0,-n.x)/max(slope,0.001);
	vec3 downhill=normalize(vec3(0.0,-1.0,0.0)+n*n.y);
	float across=dot(p,tangent);
	float along=dot(p,downhill)-climate_runoff_phase;
	float lane=floor(across/0.18);
	float seed=climate_runoff_hash(lane);
	float center=mix(0.23,0.77,seed)*0.18;
	center+=0.012*sin(dot(p,downhill)*3.1+TAU*seed);
	float width=mix(0.005,0.025,climate_runoff_hash(lane+73.0));
	float aa=max(fwidth(across),0.002);
	float stream=(1.0-smoothstep(width,width+aa,abs(mod(across,0.18)-center)))*width/max(width,aa);
	float phase=fract(along*0.5+seed);
	float pulse=smoothstep(0.02,0.14,phase)*(1.0-smoothstep(0.42,0.90,phase));
	float lane_weight=smoothstep(0.12,0.55,climate_runoff_hash(lane+151.0));
	float coverage=stream*lane_weight*mix(0.12,1.0,pulse)*gravity*climate_runoff_strength*smoothstep(0.06,0.30,film);
	return clamp(film+(1.0-film)*coverage*0.85,0.0,1.0);
}

float climate_local_film(vec3 p, vec3 n) {
	float upward = clamp(n.y,0.0,1.0);
	float side = 1.0-abs(n.y);
	float exposure = 0.12+0.88*upward+0.30*side;
	float splash = (1.0-smoothstep(0.08,0.55,p.y))*side*0.28;
	float sheltered = 0.0;
	if (climate_shelter) {
		float edge = min(5.0-abs(p.x),2.2-abs(p.z+0.3));
		sheltered = smoothstep(-0.15,0.25,edge)*(1.0-smoothstep(4.02,4.14,p.y));
	}
	float film=clamp(climate_wetness*(exposure+splash)*mix(1.0,0.12,sheltered),0.0,1.0);
	return climate_runoff_film(p,n,film);
}

// x = diffuse attenuation, y = effective roughness, z = normal depth factor.
// Preserve metallic/AO and texture detail; this is a single-layer approximation.
vec3 climate_film_response(float film,float roughness,float metallic) {
	float dielectric=1.0-clamp(metallic,0.0,1.0);
	return vec3(1.0-0.32*film*dielectric,
		mix(roughness,min(roughness,mix(0.22,0.30,metallic)),film),
		1.0-0.24*film*dielectric);
}
