shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;
uniform sampler2D scene : hint_screen_texture, filter_linear;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform sampler2D field : repeat_enable, filter_linear;
uniform float quality=1.;
uniform float haze=16000.;
uniform float grain=1.;
uniform float clock_s;
uniform sampler3D cloud_volume_texture : repeat_enable,filter_linear;
const float wind_uplift=2.;
#include "res://vendor/cloud.gdshaderinc"
#include "res://vendor/dither.gdshaderinc"
void vertex(){POSITION=vec4(VERTEX.xy,1.,1.);}
float noise2(vec2 p){return textureLod(field,p,0.).r;}
float bank(vec3 p){
	vec2 a=(p.xz+vec2(clock_s*7.,clock_s*2.))/39000.;
	float m=noise2(a);
	float n=noise2(a*3.17+p.y*.000028);
	float z=(p.y-1830.-(m-.5)*1100.)/990.;
	float upper=1.-abs(p.y-4650.)/470.;
	float shape=max(1.-z*z,upper);
	float f=m*.68+n*.32+shape*.32-.797;
	if(f<-.096)return 0.;
	float detail=noise2(a*10.6+p.y*.00018);
	f+=(detail-.5)*.17;
	if(quality>.6)f+=(get_cloud_volume(vec4(p,clock_s),vec4(0.),vec4(-clock_s*7.,0.,0.,1650.))-.5)*.13;
	return smoothstep(-.025,.145,f);
}
bool outOfBoundsLight(vec3 p){return p.y>5200. || p.y<300.;}
#include "res://vendor/light.gdshaderinc"
void fragment(){
	vec2 uv=SCREEN_UV;
	float d=texture(depth,uv).r;
	vec3 ndc=vec3(uv,d)*2.-1.;
	vec4 pt=INV_PROJECTION_MATRIX*vec4(ndc,1.);
	vec3 v=pt.xyz/pt.w;
	vec3 ray=normalize(mat3(INV_VIEW_MATRIX)*v);
	vec3 sun=normalize(vec3(-.62,.43,-.78));
	float mu=clamp(dot(sun,ray),0.,1.);
	vec3 fog=mix(vec3(.63,.685,.68),vec3(.98,.82,.63),pow(mu,5.));
	vec3 sky=mix(fog,vec3(.125,.27,.405),smoothstep(-.05,.65,ray.y));
	sky+=vec3(1.,.76,.45)*(.39*pow(mu,52.)+.92*smoothstep(.9993,.9997,mu));
	float dist=d<.000001?48000.:length(v);
	vec3 col=texture(scene,uv).rgb;
	col=mix(col,sky,smoothstep(360.,haze,dist)*.8+.20*smoothstep(haze*.64,haze,dist));
	float jitter=fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))));
	float trans=1.;
	vec3 clouds=vec3(0.);
	float start=0.;
	float ds=mix(160.,85.,quality);
	for(int i=0;i<56;i++){
		if(start>=min(dist,22500.)||trans<.018)break;
		float step_len=min(ds,dist-start);
		float r=start+(.32+.36*jitter)*step_len;
		vec3 p=CAMERA_POSITION_WORLD+ray*r;
		if(p.y>300. && p.y<5200.){
			float a=bank(p);
			if(a>.001){
				float alpha=1.-exp(-a*step_len*.0046);
				float light=clamp(.42+(p.y-1500.)*.00039+.26*(1.-a),.0,1.);
				if(quality>.55)light=clamp(light*.62+.70*light_path(p,sun*175.,trans,.1)-.09,0.,1.);
				vec3 c=mix(vec3(.29,.354,.41),vec3(.99,.94,.84),light);
				c+=vec3(.45,.32,.2)*pow(mu,8.)*(1.-a);
				clouds+=trans*alpha*mix(c,fog,smoothstep(3800.,21600.,r));
				trans*=1.-alpha;
			}
		}
		start+=ds;
		ds*=mix(1.156,1.064,quality)+.005*ease_out_quad(0.,1.,float(i)/56.);
	}
	col=col*trans+clouds;
	col*=1.-.28*dot(uv-.5,uv-.5);
	vec3 retro=dither(vec4(col,1.),FRAGCOORD.xy,5).rgb;
	ALBEDO=mix(col,retro,grain);
}
