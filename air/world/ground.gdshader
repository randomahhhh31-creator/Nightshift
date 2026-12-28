shader_type spatial;
render_mode cull_disabled;
#include "res://world/sky.gdshaderinc"
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 at;
varying vec3 slope;
void vertex(){
	at=VERTEX;
	slope=NORMAL;
}
void fragment(){
	vec3 c=COLOR.rgb;
	float fine=sqrt(texture(rock,at.xz*.0034).g);
	float close=sqrt(texture(rock,at.xz*.031).g);
	float wide=sky_noise(at.xz/5200.);
	float mid=sky_noise(at.xz/1370.+.4);
	float steep=1.-slope.y;
	// Meadow, dry grass and dark heath in large soft patches. Bare rock where it is steep.
	vec3 grass=mix(vec3(.150,.165,.078),vec3(.310,.262,.135),smoothstep(.30,.72,wide*.55+mid*.35+fine*.12));
	grass=mix(grass,vec3(.080,.100,.058),smoothstep(.44,.74,mid*.7+fine*.36)*.8);
	vec3 stone=mix(vec3(.20,.185,.165),vec3(.40,.375,.335),fine);
	vec3 col=mix(grass,stone,smoothstep(.10,.34,steep+fine*.12-.05));
	col=mix(col,c,smoothstep(.35,.6,COLOR.a));
	col*=.62+.76*fine;
	col*=mix(1.,.72+.56*close,1.-smoothstep(200.,1600.,length(VERTEX)));
	ALBEDO=col*1.75*mix(.6,1.,sky_shadow(at));
	ROUGHNESS=1.;
	SPECULAR=.04;
}
