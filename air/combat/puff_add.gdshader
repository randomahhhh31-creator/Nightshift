shader_type spatial;
render_mode unshaded,blend_add,fog_disabled,cull_disabled,depth_draw_never,skip_vertex_transform,shadows_disabled;
#include "res://combat/puff.gdshaderinc"
void fragment(){
	float fade=(1.-age)*(1.-age);
	ALBEDO=COLOR.rgb*mask(UV)*fade*COLOR.a*(1.-haze)*(kind==2.?2.4:1.5);
}
