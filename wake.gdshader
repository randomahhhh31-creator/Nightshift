shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
void fragment(){
	float x=abs(UV.x);
	ALBEDO=vec3(1.);
	ALPHA=COLOR.a*(.37*exp(-x*x*28.)+.08*exp(-x*x*4.));
}
