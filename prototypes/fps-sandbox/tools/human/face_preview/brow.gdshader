shader_type spatial;
render_mode cull_disabled,depth_draw_never;
// Humanoit b802c2a portrait/brows.js:createBrows
uniform vec4 strand_color : source_color;
uniform float opacity;
void vertex(){
 vec3 across=mat3(MODELVIEW_MATRIX)*CUSTOM0.xyz;
 float z=max(0.00001,-(MODELVIEW_MATRIX*vec4(VERTEX,1.0)).z);
 float width_px=length(across.xy)*PROJECTION_MATRIX[1][1]*VIEWPORT_SIZE.y/z;
 float spread=clamp(0.92/max(0.001,width_px),1.0,12.0);
 VERTEX+=CUSTOM0.xyz*(spread-1.0);
 COLOR.a/=spread;
}
void fragment(){
 ALBEDO=strand_color.rgb*COLOR.r;
 ALPHA=min(1.0,COLOR.a*opacity*1.18);
 ROUGHNESS=0.84;
 SPECULAR=0.15;
}
