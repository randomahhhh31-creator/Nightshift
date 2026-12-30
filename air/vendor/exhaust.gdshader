shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled;
// Exhaust plume in two shells: a hot inner jet with standing shock diamonds, and a ragged outer flame.
uniform float power=.2;
uniform float core=1.; // 1 the inner jet, 0 the outer flame
uniform sampler2D grain : repeat_enable,filter_linear;
void vertex(){
	// The outer flame ripples and tears, more toward its end.
	if(core<.5){
		float back=1.-clamp(1.-UV.y*2.,0.,1.);
		float n=textureLod(grain,vec2(UV.x*3.,back*.9-TIME*4.3),0.).r-.5;
		VERTEX.xz*=1.+n*1.1*back*smoothstep(.45,.9,power);
	}
}
void fragment(){
	float along=clamp(1.-UV.y*2.,0.,1.); // Side faces of a Godot cylinder use the upper half of the texture.
	float back=1.-along;
	float lit=smoothstep(.42,.9,power);
	float n=texture(grain,vec2(UV.x*2.,back*.6-TIME*3.1)).r;
	float fast=texture(grain,vec2(UV.x*5.+.3,back*1.7-TIME*7.9)).r;
	float flicker=.9+.1*sin(TIME*61.)*sin(TIME*23.);
	float rim=abs(dot(NORMAL,VIEW));
	vec3 col;
	float body;
	if(core>.5){
		float diamonds=pow(.5+.5*cos(back*38.-1.2),3.)*(1.-smoothstep(.45,.9,back))*lit;
		body=pow(along,1.15)*pow(rim,1.3)*(.6+n*.8);
		col=mix(vec3(1.,.42,.14),vec3(1.,.8,.62),smoothstep(.25,.9,along));
		col=mix(col,vec3(.5,.55,1.),(1.-smoothstep(.02,.22,back))*.75*lit);
		col+=vec3(1.,.86,.8)*diamonds*1.6;
		body*=1.+diamonds*1.3;
	}else{
		body=pow(along,1.9)*pow(rim,2.4)*smoothstep(.12,.75,n*.6+fast*.55)*1.25*lit;
		col=mix(vec3(.75,.16,.04),vec3(1.,.5,.18),along);
	}
	ALBEDO=col*body*(.25+1.45*power)*flicker;
}
