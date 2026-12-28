shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
// Glow around lights. Each quad faces the camera and never shrinks below a few pixels, so
// runway lights stay readable from far away.
uniform float strength=1.;
varying vec2 corner;
void vertex(){
	corner=UV*2.-1.;
	vec4 v=MODELVIEW_MATRIX*vec4(VERTEX,1.);
	float d=length(v.xyz);
	float r=max(UV2.x*2.2,d*.0017);
	float blink=UV2.y>0.?smoothstep(.55,.75,sin(TIME*3.4*UV2.y+VERTEX.x*.05)):1.;
	v.xy+=corner*r;
	v.z+=min(2.,d*.02);
	POSITION=PROJECTION_MATRIX*v;
	COLOR.rgb*=blink*strength*min(.8,UV2.x*900./d+.25)*(1.-smoothstep(9000.,14000.,d));
}
void fragment(){
	float r=length(corner);
	ALBEDO=COLOR.rgb*(pow(max(0.,1.-r),2.6)*.8+smoothstep(.32,.1,r));
}
