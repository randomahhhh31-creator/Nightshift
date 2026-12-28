shader_type spatial;
render_mode unshaded,fog_disabled,cull_disabled,depth_draw_never,skip_vertex_transform,shadows_disabled;
#include "res://combat/puff.gdshaderinc"
void fragment(){
	float fade=smoothstep(0.,.08,age)*(1.-age)*(1.-age*.35);
	float m=mask(UV);
	ALBEDO=mix(COLOR.rgb*(.72+.5*m),fog_color,haze*.8);
	ALPHA=clamp(m*1.7*fade*COLOR.a*(1.-haze*.7),0.,1.);
}
