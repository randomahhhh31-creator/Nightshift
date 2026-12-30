shader_type spatial;
// Blurred propeller disc by Nightshift.
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;
uniform float rate=0.;
void fragment(){
	vec2 p=UV*2.-1.;
	float r=length(p);
	float a=atan(p.y,p.x);
	float blades=.5+.5*sin(a*3.+TIME*37.);
	float edge=(1.-smoothstep(.96,1.,r))*smoothstep(.12,.3,r);
	float tip=smoothstep(.86,.9,r);
	ALBEDO=mix(vec3(.34,.35,.34),vec3(.85,.7,.24),tip*.35);
	ALPHA=edge*rate*(.2+.22*blades*blades+tip*.05);
}
