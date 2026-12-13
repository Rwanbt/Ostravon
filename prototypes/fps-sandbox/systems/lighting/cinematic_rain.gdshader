shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

// Analytic world-space droplets. The camera only recentres the periodic box;
// it does not drag the droplets with it. No simulation buffers or readback.
uniform vec3 rain_origin;
uniform vec3 rain_extent=vec3(28.0,16.0,28.0);
uniform vec2 rain_wind;
uniform vec2 rain_travel;
uniform float rain_fall=0.0;
uniform float rain_speed=7.0;
uniform float rain_opacity=0.55;
uniform bool rain_shelter=true;
uniform vec3 rain_light=vec3(0.76,0.82,0.88);
varying float drop_alpha;

float rain_hash(float x){return fract(sin(x*12.9898+78.233)*43758.5453);}

void vertex(){
	float id=float(INSTANCE_ID)+1.0;
	vec3 seed=vec3(rain_hash(id),rain_hash(id+913.0),rain_hash(id+1717.0));
	float random=rain_hash(id+3727.0);
	vec3 velocity=vec3(rain_wind.x,-rain_speed*mix(0.78,1.22,random),rain_wind.y);
	vec3 center=rain_origin+mod(seed*rain_extent+vec3(rain_travel.x,-rain_fall*mix(0.78,1.22,random),rain_travel.y)-rain_origin,rain_extent);
	vec3 view_center=(VIEW_MATRIX*vec4(center,1.0)).xyz;
	float distance_to_camera=length(view_center);
	vec3 axis=normalize((VIEW_MATRIX*vec4(velocity,0.0)).xyz);
	vec2 transverse=vec2(-axis.y,axis.x);
	transverse/=max(length(transverse),0.0001);
	// Filter subpixel streaks rather than letting them blink between pixels.
	float physical_width=mix(0.005,0.013,random);
	float pixel_width=2.0*max(-view_center.z,0.1)/max(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]),1.0);
	float width=max(physical_width,pixel_width*1.25);
	float coverage=min(physical_width/width,1.0);
	float length_m=mix(0.11,0.26,random)*rain_speed/7.0;
	VERTEX=view_center+axis*VERTEX.y*length_m+vec3(transverse,0.0)*VERTEX.x*width;
	float edge=min(min(center.x-rain_origin.x,rain_origin.x+rain_extent.x-center.x),min(center.z-rain_origin.z,rain_origin.z+rain_extent.z-center.z));
	edge=min(edge,min(center.y-rain_origin.y,rain_origin.y+rain_extent.y-center.y));
	float shelter=0.0;
	if (rain_shelter && center.y<4.18){
		vec2 upstream=center.xz-velocity.xz*(4.18-center.y)/(-velocity.y);
		float roof_edge=min(5.0-abs(upstream.x),2.2-abs(upstream.y+0.3));
		shelter=smoothstep(-0.035,0.035,roof_edge);
	}
	drop_alpha=rain_opacity*coverage*mix(0.55,1.0,random)*smoothstep(0.65,2.0,distance_to_camera)*smoothstep(0.0,2.0,edge)*(1.0-shelter);
	if (view_center.z>0.0){drop_alpha=0.0;}
}
void fragment(){
	float core=1.0-smoothstep(0.04,0.5,abs(UV.x-0.5));
	float ends=smoothstep(0.0,0.19,UV.y)*(1.0-smoothstep(0.68,1.0,UV.y));
	ALBEDO=rain_light;
	ALPHA=drop_alpha*core*ends;
}
