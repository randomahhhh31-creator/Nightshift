shader_type spatial;
render_mode unshaded,cull_back;
varying vec3 p;
uniform float near_field;
void vertex(){p=VERTEX;}
void fragment(){
 vec3 center=MODEL_MATRIX[3].xyz;
 vec3 n=normalize(p);
 vec3 eye=normalize(CAMERA_POSITION_WORLD-center-p);
 float rim=1.-max(0.,dot(eye,n));
 float flare=pow(rim,10.)+.24*pow(rim,4.);
 ALBEDO=vec3(.002,.001,.009)+vec3(.97,.46,.16)*flare*(.65+near_field*.35);
}
