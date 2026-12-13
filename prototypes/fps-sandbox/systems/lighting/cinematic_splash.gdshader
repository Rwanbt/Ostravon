shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform sampler2D impact_heights : filter_nearest, repeat_disable;
uniform int impact_grid=24;
uniform float impact_rate=0.0;
uniform float impact_wetness=0.0;
uniform float impact_strength=0.7;
uniform vec2 impact_wind;
uniform float impact_speed=7.0;
uniform bool impact_shelter=true;
uniform float impact_snow=0.0;
uniform float impact_phase=0.0;
uniform vec3 impact_center;
uniform vec3 impact_light=vec3(0.76,0.82,0.88);
varying float drop_alpha;
float impact_hash(vec2 p){
	vec3 h=fract(p.xyx*vec3(0.1031,0.1030,0.0973));
	h+=dot(h,h.yzx+33.33);
	return fract((h.x+h.y)*h.z);
}
float impact_height(vec2 p){
	ivec2 cell=ivec2(floor(p))+ivec2(50);
	vec2 f=fract(p);
	float a=texelFetch(impact_heights,cell,0).r;
	float b=texelFetch(impact_heights,cell+ivec2(1,0),0).r;
	float c=texelFetch(impact_heights,cell+ivec2(1,1),0).r;
	float d=texelFetch(impact_heights,cell+ivec2(0,1),0).r;
	return f.x+f.y<=1.0 ? a*(1.0-f.x-f.y)+b*f.x+d*f.y : c*(f.x+f.y-1.0)+b*(1.0-f.y)+d*(1.0-f.x);
}
void vertex(){
	vec2 quad=VERTEX.xy;
	int event_id=INSTANCE_ID/3;
	float particle=float(INSTANCE_ID%3);
	float spacing=16.0/float(impact_grid);
	vec2 cell=floor(impact_center.xz/spacing)-vec2(float(impact_grid/2))+vec2(float(event_id%impact_grid),float(event_id/impact_grid));
	float clock=impact_phase*2.0+impact_hash(cell+vec2(13,71));
	float age=fract(clock)*0.5;
	vec2 seed=cell+vec2(3.71,7.19)*mod(floor(clock),64.0);
	vec2 p=(cell+vec2(impact_hash(seed+9.0),impact_hash(seed+61.0)))*spacing;
	drop_alpha=0.0;
	VERTEX=vec3(0.0,0.0,1.0);
	// Wet surfaces yield larger and more visible ejecta; dry hits are tiny.
	float response=mix(0.16,1.0,smoothstep(0.05,0.75,impact_wetness));
	if(age<0.24 && impact_hash(seed+19.0)<impact_rate && max(abs(p.x),abs(p.y))<49.0){
		float y=impact_height(p);
		// Authored slab and walkway top faces. The drain gap is excluded.
		// Other objects are not collision receivers.
		bool slab=abs(p.x)<7.5 && abs(p.y-2.0)<9.0;
		bool walkway=abs(p.x)<4.8 && p.y> -0.45 && p.y<1.85;
		bool drain=walkway && abs(p.x)<4.35 && p.y>1.46 && p.y<1.70;
		if(slab){y=max(y,-0.01);}
		if(walkway && !drain){y=max(y,0.145); }
		vec2 upstream=p-impact_wind*(4.18-y)/impact_speed;
		bool blocked=impact_shelter && abs(upstream.x)<5.0 && abs(upstream.y+0.3)<2.2;
		if(!drain && !blocked){
			float r=impact_hash(seed+particle*19.0+101.0);
			float angle=TAU*(impact_hash(seed+57.0)+particle/3.0);
			float v=mix(0.75,1.25,r)*mix(0.65,1.0,response);
			float lift=v*age-4.905*age*age;
			if(lift>0.0){
				vec2 horizontal=vec2(cos(angle),sin(angle))*mix(0.20,0.65,r)*age;
				vec3 center=vec3(p.x+horizontal.x,y+0.009+lift,p.y+horizontal.y);
				vec3 view=(VIEW_MATRIX*vec4(center,1.0)).xyz;
				float distance_m=length(view);
				float size_m=mix(0.006,0.014,r)*mix(0.7,1.0,response);
				float pixel=2.0*max(-view.z,0.1)/max(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]),1.0);
				float width=max(size_m,pixel*1.25);
				float coverage=min(size_m*size_m/(width*width),1.0);
				vec3 velocity=vec3(cos(angle)*mix(0.20,0.65,r),v-9.81*age,sin(angle)*mix(0.20,0.65,r));
				vec2 axis=(VIEW_MATRIX*vec4(velocity,0.0)).xy;
				axis/=max(length(axis),0.001);
				vec2 across=vec2(-axis.y,axis.x);
				VERTEX=view+vec3(across*quad.x*width*0.8+axis*quad.y*width*1.6,0.0);
				float edge=8.0-max(abs(p.x-impact_center.x),abs(p.y-impact_center.z));
				drop_alpha=coverage*impact_strength*response*(1.0-impact_snow)*smoothstep(0.0,0.025,age)*(1.0-smoothstep(0.14,0.24,age))*smoothstep(0.4,1.0,distance_m)*smoothstep(0.0,1.5,edge);
				if(view.z>=0.0){drop_alpha=0.0;}
			}
		}
	}
}
void fragment(){
	ALBEDO=impact_light*1.15;
	ALPHA=drop_alpha*(1.0-smoothstep(0.18,0.5,length(UV-0.5)));
}
