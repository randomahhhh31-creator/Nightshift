shader_type spatial;
render_mode cull_disabled;
// Everything built by tools/build_base.gd. One material, one draw call per site.
#include "res://world/sky.gdshaderinc"
uniform sampler2DArray surfaces : source_color, repeat_enable, filter_nearest_mipmap;
varying vec3 at;
varying vec3 flat_normal;
varying float joints; // 1 on the dark bed under the apron slabs
void vertex(){
	at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	flat_normal=normalize(mat3(MODEL_MATRIX)*NORMAL);
	// Slabs, lines and the ground lie a few centimetres apart, too little for the depth buffer from a
	// distance, so they flickered through each other. Each layer moves along the line of sight, which
	// leaves it in place on the screen and only settles the order. The step grows with the square of
	// the distance, exactly like the depth buffer's own steps.
	joints=NORMAL.y>.99&&VERTEX.y<.04?1.:0.;
	if(NORMAL.y>.99&&VERTEX.y<.5){
		vec3 eye=transpose(mat3(MODEL_MATRIX))*(CAMERA_POSITION_WORLD-MODEL_MATRIX[3].xyz);
		float away=-(MODELVIEW_MATRIX*vec4(VERTEX,1.)).z;
		VERTEX+=(eye-VERTEX)*clamp(away*min(VERTEX.y,.12)*1.3e-5,-.05,.05);
	}
}
void fragment(){
	int layer=int(floor(COLOR.a*16.));
	vec3 n=abs(flat_normal);
	vec2 uv=n.y>.6?at.xz:(n.x>n.z?at.zy:at.xy);
	if(!FRONT_FACING)NORMAL=NORMAL;
	vec3 tint=COLOR.rgb;
	// Joints are 12 cm wide. Once thinner than a pixel they would only sparkle, so they fade into the slabs.
	if(joints>.5){
		layer=1;
		tint=mix(tint*.5,vec3(.41,.404,.385),smoothstep(60.,350.,length(VERTEX)));
	}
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
