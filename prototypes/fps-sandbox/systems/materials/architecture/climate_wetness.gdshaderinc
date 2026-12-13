// Optional dynamic water film. Default zero leaves original material outputs intact.
// This review mask represents the authored canopy, not general rain collision.
uniform float climate_wetness : hint_range(0.0,1.0) = 0.0;
uniform bool climate_shelter = false;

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
	return clamp(climate_wetness*(exposure+splash)*mix(1.0,0.12,sheltered),0.0,1.0);
}

// x = diffuse attenuation, y = effective roughness, z = normal depth factor.
// Preserve metallic/AO and texture detail; this is a single-layer approximation.
vec3 climate_film_response(float film,float roughness,float metallic) {
	float dielectric=1.0-clamp(metallic,0.0,1.0);
	return vec3(1.0-0.32*film*dielectric,
		mix(roughness,min(roughness,mix(0.22,0.30,metallic)),film),
		1.0-0.24*film*dielectric);
}
