// One description of the cloud field, shared by the sky, the ground shadows and (in weather.gd)
// the game itself. Every quality setting uses the same shapes.
global uniform sampler2D sky_field : repeat_enable, filter_linear;
global uniform vec4 sky_shape; // cover, tower, veil, base height
global uniform vec4 sky_sun; // direction to the sun, shadow strength
global uniform float sky_clock;
global uniform vec3 sky_size; // cloud size, thickness, density
float sky_noise(vec2 p){return textureLod(sky_field,p,0.).r;}
float sky_smooth(vec2 p){return textureLod(sky_field,p,0.).g;}
// x density 0 to 1, y height within the cloud, z how far below the cloud threshold.
// Two layers. Low cumulus, pushed out of shape and gathered into clusters that run together into big
// masses with clear sky between them, and above them patches of small rounded altocumulus.
global uniform vec4 sky_upper; // amount, height of the middle layer
// Lumps in all three directions: two slices of the flat field, blended by height.
float sky_puff(vec2 uv,float y){
	float i=floor(y);
	float f=fract(y);
	return mix(sky_smooth(uv+i*vec2(.37,.61)),sky_smooth(uv+(i+1.)*vec2(.37,.61)),f*f*(3.-2.*f))*.5-.25;
}
// Rounded noise for outlines. The detailed field has ripples far narrower than a cloud is tall, which stood up as needles.
float sky_blob(vec2 uv){return .5+(sky_smooth(uv)-.5)*.62;}
// Fair weather lies level, at one height. Storms and dense skies are ragged, with tall and low parts.
float sky_wild(){return max(sky_shape.y,smoothstep(.56,.68,sky_shape.x));}
// far is 0 where the march takes short steps and 1 where its steps are wider than the small lumps, which
// would then only show as grain, so they are left out.
vec2 sky_upper_bank(vec3 p,float far){
	float h=p.y-sky_upper.y;
	if(sky_upper.x<=0.||h<-350.||h>1150.)return vec2(0.);
	vec2 a=(p.xz+vec2(sky_clock*12.,-sky_clock*4.))/26000.;
	a+=(vec2(sky_smooth(a*1.9+.31),sky_smooth(a*1.9+.83))-.5)*.025;
	float patch=sky_smooth(a*.43+.57)-.5;
	float m=sky_blob(a*3.6+.67);
	float cells=sky_blob(a*11.+.21);
	float k=m*.45+cells*.55+patch*1.1-1.02+sky_upper.x*.75;
	if(k<=0.)return vec2(0.);
	float z=(h-(sky_smooth(a*.9+.13)-.5)*mix(120.,500.,sky_wild()))/mix(230.,720.,smoothstep(-.1,.4,k));
	if(z<=0.||z>=1.)return vec2(0.);
	float billow=sky_puff(a*9.,p.y/500.)*(1.-.8*far);
	float edge=k*2.6+.04-z*z*z*z*.6+billow*.55;
	return vec2(smoothstep(0.,.3+.25*far,edge)*smoothstep(0.,.12,z)*.8,z);
}
vec3 sky_bank(vec3 p,float far){
	vec2 upper=sky_upper_bank(p,far);
	float veil=upper.x;
	float high=upper.x>0.?upper.y:.6;
	float v=1.-abs(p.y-8800.)/330.;
	float low_top=sky_shape.w+(sky_shape.y>0.?5300.:3300.)*sky_size.y;
	vec2 a=(p.xz+vec2(sky_clock*7.,sky_clock*2.))/(39000.*sky_size.x);
	if(sky_shape.z>0.&&v>0.)veil=max(veil,smoothstep(.0,.22,v*.22+sky_noise(a*2.1+.61)*.6+sky_noise(a*3.17+.11)*.4-1.02+sky_shape.z*.5)*.55);
	if(p.y<sky_shape.w-780.||p.y>low_top)return vec3(veil,high,0.);
	float vary=1.-smoothstep(.55,.85,sky_shape.x);
	a+=(vec2(sky_smooth(a*1.7+.3),sky_smooth(a*1.7+.83))-.5)*.025;
	float m=sky_blob(a*2.4+.19);
	float n=sky_blob(a*5.3+.47);
	float region=sky_smooth(a*.21+.71)-.5;
	float cluster=sky_smooth(a*.58+.07)-.5;
	float k=mix(m,n,clamp(.38+region*.7*vary,.2,.6))+(sky_noise(a*.47+.29)-.5)*.3*vary+cluster*.3*vary-(1.-sky_shape.x);
	if(k<-.06)return vec3(veil,high,veil>0.?0.:k);
	float tw=sky_shape.y>0.?sky_shape.y*smoothstep(.56,.70,sky_noise(a*.83+.37)):0.;
	float tall=mix(1.,mix(.55,1.2,smoothstep(.3,.7,sky_smooth(a*.55+.53)))+smoothstep(.08,.34,cluster)*.45,vary*mix(.25,1.,sky_wild()));
	float thick=(mix(420.,1250.,smoothstep(-.05,.45,k))*tall+tw*2700.)*sky_size.y;
	float base=sky_shape.w+(sky_smooth(a*.27+.19)-.5)*mix(160.,900.,sky_wild())*vary;
	float z=(p.y-base-(m-.5)*160.)/thick;
	if(z<=0.||z>=1.)return vec3(veil,high,0.);
	float billow=sky_puff(a*11.,p.y/(560.*sky_size.x))*(1.-.8*far);
	float lumps=sky_puff(a*5.,p.y/(1100.*sky_size.x))*(1.-.5*far);
	float edge=k*2.2+.16-z*z*z*z*1.1*(1.-tw*.6)+billow*(.7+.45*z)*(1.-.5*far)+lumps*(.55+.3*z);
	// Fine edge detail is for the eye only. weather.gd leaves it out.
	if(far<.5&&edge>-.1&&edge<.3)edge+=sky_puff(a*28.,p.y/(230.*sky_size.x))*.3;
	float low=smoothstep(0.,.27+.25*far,edge)*smoothstep(0.,.07,z);
	return vec3(max(veil,low),low>=veil?z:high,0.);
}
// Sunlight reaching the ground. One look at the layer above, no marching.
float sky_shadow(vec3 p){
	if(p.y>sky_shape.w)return 1.;
	vec3 q=p+sky_sun.xyz*((sky_shape.w+260.-p.y)/max(.2,sky_sun.y));
	return 1.-sky_sun.w*sky_bank(q,0.).x;
}
