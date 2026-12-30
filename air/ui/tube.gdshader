shader_type canvas_item;
// A light touch of picture tube over the 3D view only. The instruments stay sharp.
uniform float strength : hint_range(0.,1.)=.35;
uniform float lines=360.;
void fragment(){
	vec2 uv=UV;
	vec2 off=(uv-.5)*dot(uv-.5,uv-.5)*.0045*strength;
	vec3 c=vec3(texture(TEXTURE,uv-off).r,texture(TEXTURE,uv).g,texture(TEXTURE,uv+off).b);
	float line=.5+.5*cos(uv.y*lines*6.28318);
	c*=1.-strength*.13*line;
	COLOR=vec4(c*(1.+strength*.05),1.);
}
