shader_type spatial;
render_mode cull_disabled;
// Everything built by tools/build_base.gd. One material, one draw call per site.
#include "res://world/sky.gdshaderinc"
uniform sampler2DArray surfaces : source_color, repeat_enable, filter_nearest_mipmap;
varying vec3 at;
varying vec3 flat_normal;
void vertex(){
	at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	flat_normal=normalize(mat3(MODEL_MATRIX)*NORMAL);
}
void fragment(){
	int layer=int(floor(COLOR.a*16.));
	vec3 n=abs(flat_normal);
	vec2 uv=n.y>.6?at.xz:(n.x>n.z?at.zy:at.xy);
	if(!FRONT_FACING)NORMAL=NORMAL;
	vec3 tint=COLOR.rgb;
	if(layer<6){
		float size=layer==2?.16:(layer==5?.055:.085);
		if(layer==2&&n.y<.6)uv=uv.yx;
		vec3 t=texture(surfaces,vec3(uv*size,float(layer))).rgb;
		// A second, much larger pass breaks up repetition on big slabs.
		float big=texture(surfaces,vec3(uv.yx*size*.09+.37,float(layer))).g;
		tint*=t*4.6*mix(.75,1.25,sqrt(big)*1.1);
		// Grime collects toward the ground on walls.
		tint*=mix(1.,.72,(1.-n.y)*(1.-smoothstep(149.,156.,at.y)));
	}
	ALBEDO=layer==7?vec3(0.):tint*mix(.62,1.,sky_shadow(at));
	EMISSION=layer==7?tint*1.7:vec3(0.);
	ROUGHNESS=layer==4?.55:.92;
	SPECULAR=layer==4?.4:.12;
}
