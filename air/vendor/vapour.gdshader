shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
// Condensation around a jet near the speed of sound, and the faint shock cone beyond it.
uniform float strength=0.;
uniform float ragged=1.; // 1 torn mist, 0 a thin smooth shock
uniform vec3 tone : source_color=vec3(.93,.95,.97);
uniform sampler2D grain : repeat_enable,filter_linear;
void fragment(){
	float back=clamp(UV.y*2.,0.,1.); // 0 at the narrow front, 1 at the wide open end
	float n=texture(grain,vec2(UV.x*3.,back*.8-TIME*2.7)).r;
	float m=texture(grain,vec2(UV.x*7.+.5,back*2.3-TIME*6.1)).r;
	float mist=smoothstep(.30,.72,n*.65+m*.45);
	float shape=smoothstep(.0,.35,back)*(1.-smoothstep(.55,1.,back));
	float edge=1.-abs(dot(NORMAL,VIEW));
	ALBEDO=tone;
	ALPHA=clamp(strength*shape*mix(.25+.75*pow(edge,2.),mist*(.45+.55*edge),ragged),0.,.8);
}
