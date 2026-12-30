shader_type spatial;
render_mode cull_disabled;
// Trees, bushes and rocks. Each instance shows only between the two distances of `ring`, so the close
// and the distant level of the same trees take over from each other without ever being drawn together.
#include "res://world/sky.gdshaderinc"
uniform vec2 ring=vec2(0.,1.e9);
varying vec3 at;
void vertex(){
	float away=distance(MODEL_MATRIX[3].xyz,CAMERA_POSITION_WORLD);
	if(away<ring.x||away>=ring.y)VERTEX=vec3(0.);
	at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	ALBEDO=COLOR.rgb*1.75*mix(.62,1.,sky_shadow(at)); // As much lift as the ground under it gets
	ROUGHNESS=.95;
	SPECULAR=.08;
}
