shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

uniform sampler2D strand_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 strand_color : source_color = vec4(0.2, 0.13, 0.09, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

uniform sampler2D displacement : filter_nearest;
uniform sampler2D normal_shift : filter_nearest;
uniform float blink;
void vertex(){
	ivec2 cell=ivec2(VERTEX_ID%256,VERTEX_ID/256);
	vec3 delta=texelFetch(displacement,cell,0).xyz;
	float amount=blink*0.68;
	float top=1.0-smoothstep(0.52,0.55,UV.y);
	float blade=clamp((mod(UV.y,0.276)-0.125)*-11.0,0.0,1.0);
	VERTEX+=delta*amount;
	VERTEX.y+=top*blink*(0.00058-blade*0.00335);
	VERTEX.z+=top*blink*0.001;
	NORMAL=normalize(NORMAL+texelFetch(normal_shift,cell,0).xyz*amount);
}
void fragment() {
	vec4 source = texture(strand_texture, UV);
	ALBEDO = strand_color.rgb * mix(0.72, 1.0, source.r);
	ALPHA = source.a * opacity;
	ROUGHNESS = 0.78;
}
