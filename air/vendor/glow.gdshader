shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled;
// A soft round glow at a burning nozzle. It always faces the camera.
uniform float power=1.;
void vertex(){
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0]*length(MODEL_MATRIX[0]),INV_VIEW_MATRIX[1]*length(MODEL_MATRIX[1]),INV_VIEW_MATRIX[2]*length(MODEL_MATRIX[2]),MODEL_MATRIX[3]);
}
void fragment(){
	float d=length(UV-.5)*2.;
	float soft=pow(max(0.,1.-d),2.2);
	ALBEDO=mix(vec3(1.,.34,.08),vec3(1.,.82,.66),soft)*soft*power;
}
