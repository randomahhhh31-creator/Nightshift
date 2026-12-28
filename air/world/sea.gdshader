shader_type spatial;
#include "res://world/sky.gdshaderinc"
varying vec3 at;
void vertex(){at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec2 u=at.xz;
	float far=1.-smoothstep(400.,5200.,length(VERTEX));
	float a=sky_noise(u/310.+sky_clock*.006);
	float b=sky_noise(u.yx/173.-sky_clock*.008);
	vec3 n=normalize(vec3((a-.5)*.9*far,1.,(b-.5)*.9*far));
	NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
	ALBEDO=mix(vec3(.018,.040,.048),vec3(.035,.066,.068),a)*mix(.5,1.,sky_shadow(at));
	ROUGHNESS=mix(.42,.2,far);
	SPECULAR=.6;
	METALLIC=.1;
}
