// Opt-in laboratory dressing. Coordinates are metric and stable in world space.
uniform bool litter_enabled=false;
uniform bool organic_detail_lod=false;
uniform sampler2D litter_field:filter_linear_mipmap,repeat_disable;
uniform float litter_senescence=0.0;

// A single jittered, rotated motif per cell. All silhouettes stay inside
// their cells; there are no discontinuities or neighbour texture fetches.
vec4 litter_fragment(vec2 p,float footprint,vec2 habitat,float up,float distance_m,out vec3 leaf_color,out float decay) {
	float suitability=clamp(habitat.r*0.88+habitat.g*0.40,0.0,1.0)*smoothstep(0.70,0.94,up);
	leaf_color=vec3(0.20,0.105,0.035);
	decay=0.5;
	if (organic_detail_lod && suitability<=0.0) { return vec4(0.0); }
	float broad=cold_noise(vec3(p*0.76,3.8));
	decay=cold_noise(vec3(p*1.9,17.4));
	float humus=suitability*smoothstep(0.18,0.72,broad)*0.66;
	float detail=(1.0-smoothstep(0.012,0.065,footprint))*(organic_detail_lod ? 1.0-smoothstep(18.0,36.0,distance_m) : 1.0);
	if (detail<=0.0 || suitability<=0.0) { return vec4(humus,0.0,0.0,0.0); }
	vec2 grid=p/0.18;
	vec2 cell=floor(grid);
	float seed=terrain_hash(cell+vec2(79.0,13.0));
	float density=suitability*mix(0.38,0.85,clamp(litter_senescence,0.0,1.0))*mix(0.60,1.0,broad);
	float occupied=step(seed,density);
	if (organic_detail_lod && occupied==0.0) { return vec4(humus,0.0,0.0,0.0); }
	float morph=terrain_hash(cell+vec2(29.0,57.0));
	float pigment=terrain_hash(cell+vec2(18.0,38.0));
	vec2 q=fract(grid)-0.5-0.065*vec2(sin(seed*31.0),cos(seed*57.0));
	float a=terrain_hash(cell+vec2(11.0,63.0))*6.2831853;
	q=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*q;
	float length_scale=mix(0.20,0.38,seed);
	float u=q.x/length_scale;
	float width=mix(0.070,0.185,morph);
	float centre=0.035*sin(u*3.1+seed*3.0);
	float v=q.y-centre;
	float ragged=0.11*sin(u*23.0+seed*4.0)+0.06*sin(u*41.0+pigment*9.0);
	float leaf_sdf=abs(v)/width+pow(abs(u),mix(1.05,2.4,morph))-1.0+ragged;
	// Some leaves have lost one tip or a section of their margin.
	leaf_sdf=max(leaf_sdf,mix(-1.0,u-0.62,step(0.80,morph)));
	float twig_sdf=max(abs(q.x)/mix(0.19,0.39,morph)-1.0,abs(q.y-0.021*sin(u*2.7))/mix(0.012,0.028,pigment)-1.0);
	float aa=clamp(footprint/0.18*6.0,0.035,0.40);
	float leaf=1.0-smoothstep(-aa,aa,leaf_sdf);
	float twig=1.0-smoothstep(-aa,aa,twig_sdf);

	float woody=step(0.81,morph);
	float leaf_mask=occupied*leaf*(1.0-woody)*detail;
	float twig_mask=occupied*twig*woody*detail;
	float midrib=1.0-smoothstep(0.004,0.019+aa*0.03,abs(v));
	float side_ribs=pow(0.5+0.5*cos((u*4.0-abs(v)/width*0.72)*6.2831853),9.0);
	float freckle=0.5+0.5*sin(u*19.0+v*87.0+pigment*23.0)*cos(u*33.0-v*61.0);
	float aged=clamp(0.50*decay+0.50*pigment,0.0,1.0);
	leaf_color=mix(vec3(0.35,0.20,0.060),vec3(0.082,0.040,0.016),aged);
	leaf_color*=0.80+0.16*freckle+0.22*midrib+0.08*side_ribs;
	float height=leaf_mask*(0.0015+0.0025*pow(clamp(abs(v)/width,0.0,1.0),2.0)+0.0006*midrib)+twig_mask*0.004;
	// x humus; y leaf; z twig; w optical relief (metres).
	return vec4(humus,leaf_mask,twig_mask,height);
}
