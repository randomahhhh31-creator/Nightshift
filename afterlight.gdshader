shader_type spatial;
render_mode unshaded,cull_disabled,blend_add,depth_draw_never;
void fragment(){
 float distance_to_core=abs(UV.x*2.-1.);
 float core=exp(-distance_to_core*8.);
 float glow=pow(1.-distance_to_core,2.);
 ALBEDO=vec3(1.,.025,.011)+vec3(.15,.22,.09)*core;
 ALPHA=COLOR.a*(.52*glow+.95*core)*pow(1.-UV.y,1.18);
}


