// Bounded architectural moisture. World-space anchors on a vertical facade.
// No additional samplers, AO, metallic or normal modifications.
uniform int weathering_anchor_count = 0;
uniform vec4 weathering_anchor_positions[8]; // xyz world position, w full width (m)
uniform vec4 weathering_anchor_directions[8]; // xz outward, length, strength
uniform float weathering_strength : hint_range(0.0,1.0) = 0.0;
uniform float weathering_splash : hint_range(0.0,1.0) = 0.0;
uniform float weathering_splash_height : hint_range(0.1,0.8) = 0.32;

float anchored_moisture(vec3 p, vec3 world_normal, float ground, float footprint) {
	float side = 1.0-smoothstep(0.25,0.80,abs(world_normal.y));
	float wet = 0.0;
	for (int i=0; i<8; i++) {
		if (i>=weathering_anchor_count) {
			break;
		}
		vec4 a = weathering_anchor_positions[i];
		vec4 d = weathering_anchor_directions[i];
		vec3 offset = p-a.xyz;
		float down = -offset.y;
		float distance = abs(dot(offset.xz,d.xy));
		float facing = smoothstep(0.65,0.95,dot(world_normal.xz,d.xy));
		if (down<0.0 || down>d.z || distance>=0.10 || facing<=0.0) {
			continue;
		}
		float t = down/d.z;
		float phase = a.x*1.73+a.y*2.19+a.z*3.11;
		float bend = a.w*(0.12*sin(11.0*t+phase)+0.06*sin(23.0*t+phase*1.7))*smoothstep(0.0,0.15,t);
		float lateral = dot(offset.xz,vec2(d.y,-d.x));
		float half_width = a.w*0.5*(1.0-0.42*t)*(0.85+0.15*sin(17.0*t+phase));
		float spread = 1.0-smoothstep(half_width*0.25,half_width,abs(lateral-bend));
		float envelope = smoothstep(0.0,0.05,t)*(1.0-smoothstep(0.65,1.0,t));
		float irregular = 0.72+0.28*sin(13.0*t+phase)*sin(31.0*t-phase);
		float fade = 1.0-smoothstep(0.15,0.65,footprint/a.w);
		wet = max(wet,d.w*facing*(1.0-smoothstep(0.035,0.10,distance))*spread*envelope*irregular*fade);
	}
	float h = p.y-ground;
	if (weathering_splash>0.0 && h>=0.0 && h<weathering_splash_height) {
		float patch = 0.5+0.25*sin(p.x*7.9+p.z*4.3)+0.25*sin(p.x*17.3-p.z*11.7);
		float cap = weathering_splash_height*(0.5+0.5*patch);
		float splash = weathering_splash*(1.0-smoothstep(cap*0.15,cap,h))*(0.55+0.45*patch);
		wet = max(wet,splash);
	}
	return clamp(wet*side*weathering_strength,0.0,1.0);
}
