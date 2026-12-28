shader_type spatial;
render_mode cull_disabled;
uniform bool snap_enabled;
uniform sampler2D albedo_texture : source_color,filter_nearest_mipmap;
varying float position_w;
varying vec2 original_uv;
void vertex(){
original_uv=UV;
POSITION=PROJECTION_MATRIX*MODELVIEW_MATRIX*vec4(VERTEX,1.);
if(snap_enabled && POSITION.w>1.){
vec2 vertex_snap_resolution=vec2(400.,225.);
			vec4 snapped_position = POSITION;
			snapped_position.xyz = POSITION.xyz / POSITION.w;

			vec2 actual_vertex_snap_resolution = vec2(vertex_snap_resolution);

			snapped_position.x =
				floor(actual_vertex_snap_resolution.x * snapped_position.x) /
				actual_vertex_snap_resolution.x;

			snapped_position.y =
				floor(actual_vertex_snap_resolution.y * snapped_position.y) /
				actual_vertex_snap_resolution.y;

			snapped_position.xyz *= POSITION.w;
POSITION.xyz=snapped_position.xyz;

}
			position_w = POSITION.w;
			UV *= abs(POSITION.w);
}
void fragment(){
vec2 uv=UV;
uv/=max(.001,abs(position_w));
ALBEDO=texture(albedo_texture,mix(original_uv,uv,.23)).rgb*1.25;
}
