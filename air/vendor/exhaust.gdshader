shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled;
// Exhaust plume with standing shock diamonds.
uniform float power=.2;
uniform sampler2D grain : repeat_enable,filter_linear;
void fragment(){
	float along=1.-UV.y*2.; // Side faces of a Godot cylinder use the upper half of the texture.
	along=clamp(1.-UV.y*2.,0.,1.);
	float back=1.-along;
	float n=texture(grain,vec2(UV.x*2.,back*.6-TIME*3.1)).r;
	float rim=pow(abs(dot(NORMAL,VIEW)),1.6);
	float diamonds=.55+.45*cos(back*34.);
	float body=pow(along,1.35)*rim*(.45+n);
	vec3 cool=vec3(1.,.36,.1);
	vec3 hot=vec3(1.,.72,.42);
	vec3 col=mix(cool,hot,clamp(diamonds*along*1.3,0.,1.));
	col=mix(col,vec3(.42,.5,1.),smoothstep(.0,.16,back)*(1.-smoothstep(.16,.4,back))*.45*smoothstep(.4,.9,power));
	ALBEDO=col*body*(.35+1.9*power)*mix(1.,.6+.8*diamonds,smoothstep(.4,.9,power));
}
