// One description of the cloud field, shared by the sky, the ground shadows and (in weather.gd)
// the game itself. Every quality setting uses the same shapes.
global uniform sampler2D sky_field : repeat_enable, filter_linear;
global uniform vec4 sky_shape; // cover, tower, veil, base height
global uniform vec4 sky_sun; // direction to the sun, shadow strength
global uniform float sky_clock;
global uniform vec3 sky_size; // cloud size, thickness, density
float sky_noise(vec2 p){return textureLod(sky_field,p,0.).r;}
// x density 0 to 1, y height within the cloud, z how far below the cloud threshold
vec3 sky_bank(vec3 p){
	vec2 a=(p.xz+vec2(sky_clock*7.,sky_clock*2.))/(39000.*sky_size.x);
	float m=sky_noise(a);
	float n=sky_noise(a*3.17+.11);
	float k=m*.62+n*.38-(1.-sky_shape.x);
	float veil=0.;
	float v=1.-abs(p.y-4700.)/330.;
	if(sky_shape.z>0.&&v>0.)veil=smoothstep(.0,.22,v*.22+sky_noise(a*2.1+.61)*.6+n*.4-1.02+sky_shape.z*.5)*.55;
	if(k<-.06)return vec3(veil,.6,veil>0.?0.:k);
	float tw=sky_shape.y>0.?sky_shape.y*smoothstep(.56,.70,sky_noise(a*.83+.37)):0.;
	float thick=(mix(420.,1250.,smoothstep(0.,.2,k))+tw*2700.)*sky_size.y;
	float z=(p.y-sky_shape.w-(m-.5)*160.)/thick;
	if(z<=0.||z>=1.)return vec3(veil,.6,0.);
	float billow=sky_noise(a*10.6+p.y*vec2(.00046,-.00031))-.5;
	float edge=k*3.2+.10-z*z*.62*(1.-tw*.6)+billow*(.46+.6*z);
	// Fine edge detail is for the eye only. weather.gd leaves it out.
	if(edge>-.1&&edge<.3)edge+=(sky_noise(a*37.+p.y*vec2(-.0011,.0017))-.5)*.26;
	return vec3(max(veil,smoothstep(0.,.27,edge)*smoothstep(0.,.07,z)),z,0.);
}
// Sunlight reaching the ground. One look at the layer above, no marching.
float sky_shadow(vec3 p){
	if(p.y>sky_shape.w)return 1.;
	vec3 q=p+sky_sun.xyz*((sky_shape.w+260.-p.y)/max(.2,sky_sun.y));
	return 1.-sky_sun.w*sky_bank(q).x;
}
