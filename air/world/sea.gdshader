shader_type spatial;
#include "res://world/sky.gdshaderinc"
#include "res://world/water.gdshaderinc"
varying vec3 at;
void vertex(){at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec3 n;
	float r;
	vec3 col=water(at.xz,length(VERTEX),100.,n,r);
	NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
	ALBEDO=col*mix(.5,1.,sky_shadow(at));
	ROUGHNESS=r;
	SPECULAR=.6;
	METALLIC=.1;
}
