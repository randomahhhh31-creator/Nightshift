shader_type spatial;
render_mode unshaded,depth_draw_never;
void fragment(){
 vec2 p=abs(UV*2.-1.);
 ALBEDO=vec3(.022,.01,.06);
 ALPHA=.83*(1.-smoothstep(.6,1.,max(p.x,p.y)));
}
