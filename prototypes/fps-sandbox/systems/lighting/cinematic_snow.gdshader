shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
// Shared precipitation interface. Flakes drift rather than form long streaks.
uniform vec3 rain_origin;
uniform vec3 rain_extent=vec3(28.0,16.0,28.0);
uniform vec2 rain_wind;
uniform vec2 rain_travel;
uniform float rain_fall=0.0;
uniform float rain_speed=1.2;
uniform float rain_opacity=0.8;
uniform bool rain_shelter=true;
uniform vec3 rain_light=vec3(0.76,0.82,0.88);
varying float flake_alpha;
varying float flake_angle;
float snow_hash(float id){return fract(sin(id*12.9898+78.233)*43758.5453);}
void vertex(){
	float id=float(INSTANCE_ID)+1.0;
	vec3 seed=vec3(snow_hash(id+131.0),snow_hash(id+871.0),snow_hash(id+1697.0));
	float random=snow_hash(id+3777.0);
	float multiplier=0.75+0.25*floor(random*3.0);
	float phase=rain_fall*TAU/4.0+seed.x*TAU;
	vec2 flutter=vec2(sin(phase),cos(phase*2.0+seed.z*TAU))*0.16;
	vec2 drift=rain_travel+flutter;
	vec3 center=rain_origin+mod(seed*rain_extent+vec3(drift.x,-rain_fall*multiplier,drift.y)-rain_origin,rain_extent);
	vec3 view_center=(VIEW_MATRIX*vec4(center,1.0)).xyz;
	float distance_to_camera=length(view_center);
	float size_m=mix(0.012,0.040,random);
	float pixel_width=2.0*max(-view_center.z,0.1)/max(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]),1.0);
	float size_filtered=max(size_m,pixel_width*1.5);
	float coverage=min(size_m*size_m/(size_filtered*size_filtered),1.0);
	VERTEX=view_center+vec3(VERTEX.xy*size_filtered,0.0);
	vec3 edge3=min(center-rain_origin,rain_origin+rain_extent-center);
	float edge=min(edge3.x,min(edge3.y,edge3.z));
	float shelter=0.0;
	if(rain_shelter && center.y<4.18){
		// Mean upstream trajectory; small flutter is not a collision solver.
		vec2 upstream=center.xz-rain_wind*(4.18-center.y)/max(rain_speed*multiplier,0.1);
		float roof_edge=min(5.0-abs(upstream.x),2.2-abs(upstream.y+0.3));
		shelter=smoothstep(-0.15,0.15,roof_edge);
	}
	flake_alpha=rain_opacity*coverage*mix(0.55,1.0,random)*smoothstep(0.45,1.1,distance_to_camera)*smoothstep(0.0,1.5,edge)*(1.0-shelter);
	if(view_center.z>=0.0){flake_alpha=0.0;}
	flake_angle=phase+seed.y*TAU;
}
void fragment(){
	vec2 p=(UV-0.5)*2.0;
	float r=length(p);
	float theta=atan(p.y,p.x)+flake_angle;
	// Aggregates are not perfect six-pointed stars at gameplay distances.
	float outline=0.65+0.10*cos(theta*3.0)+0.06*sin(theta*5.0+flake_angle);
	float shape=1.0-smoothstep(outline-0.29,outline+0.13,r);
	ALBEDO=rain_light*1.25;
	ALPHA=flake_alpha*shape;
}
