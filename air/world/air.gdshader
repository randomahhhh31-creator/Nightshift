shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;
// The sky, haze, valley mist and clouds, drawn over the finished scene in one pass.
#include "res://world/sky.gdshaderinc"
uniform sampler2D scene : hint_screen_texture, filter_linear;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform sampler3D cloud_volume_texture : repeat_enable,filter_linear;
uniform int steps=56;
uniform float first=85.; // Length of the nearest step
uniform float growth=1.055;
uniform int looks=2; // Light samples toward the sun
uniform bool volume=true; // Fine 3D detail near the camera
uniform float haze=27000.;
uniform float grain=1.;
uniform vec3 sun_color : source_color=vec3(1.,.86,.66);
uniform vec3 zenith : source_color=vec3(.2,.35,.5);
uniform vec3 horizon : source_color=vec3(.7,.75,.75);
uniform vec3 glow : source_color=vec3(.98,.85,.66);
uniform vec3 shade : source_color=vec3(.4,.47,.54);
uniform vec4 mist=vec4(.0002,150.,80.,0.); // density, floor height, falloff height
uniform float cirrus=.5;
uniform float flash=0.; // Lightning inside the clouds
uniform float saturation=.86;
#include "res://vendor/dither.gdshaderinc"
void vertex(){POSITION=vec4(VERTEX.xy,1.,1.);}
float veil_noise(vec2 q){
	float a=sky_noise(q/vec2(61000.,17000.)+.2);
	float b=sky_noise(q/vec2(19000.,4300.)+a*.12);
	return smoothstep(.5,.95,a*.55+b*.6);
}
void fragment(){
	vec2 uv=SCREEN_UV;
	float d=texture(depth,uv).r;
	vec4 pt=INV_PROJECTION_MATRIX*vec4(vec3(uv,d)*2.-1.,1.);
	vec3 v=pt.xyz/pt.w;
	vec3 ray=normalize(mat3(INV_VIEW_MATRIX)*v);
	vec3 cam=CAMERA_POSITION_WORLD;
	vec3 sun=sky_sun.xyz;
	float mu=clamp(dot(sun,ray),0.,1.);
	vec3 fog=mix(horizon,glow,pow(mu,5.)*.85+.15*mu);
	vec3 sky=mix(fog,zenith,smoothstep(-.04,.62,ray.y));
	bool open=d<.000001;
	float dist=open?90000.:length(v);
	if(open){
		sky+=sun_color*(.36*pow(mu,52.)+1.1*smoothstep(.9992,.9997,mu));
		if(ray.y>.015&&cirrus>0.){
			float reach=(9400.-cam.y)/ray.y;
			float wisp=veil_noise(cam.xz+ray.xz*reach+sky_clock*9.)*smoothstep(.015,.16,ray.y);
			sky=mix(sky,mix(horizon,sun_color,.35+.65*pow(mu,3.))*1.04,wisp*cirrus);
		}
	}
	vec3 col=texture(scene,uv).rgb;
	col=mix(col,sky,open?1.:(1.-exp(-max(0.,dist-250.)/(haze*.72)))*.84+.16*smoothstep(haze*.64,haze*1.1,dist));
	// Mist lies in the low ground. Exact integral of an exponential layer along the ray.
	float slant=ray.y/mist.z;
	float path=abs(slant)<.00001?dist:(1.-exp(-min(dist,30000.)*slant))/slant;
	float low=mist.x*exp(-max(cam.y-mist.y,-60.)/mist.z)*path;
	col=mix(col,mix(horizon,glow,.25+.5*mu),1.-exp(-max(0.,low)));
	// March only between the lowest base and the highest top.
	float bottom=sky_shape.w-780.;
	float low_top=sky_shape.w+(sky_shape.y>0.?5300.:3300.)*sky_size.y;
	float top=low_top;
	if(sky_upper.x>0.)top=max(top,sky_upper.y+1150.);
	if(sky_shape.z>0.)top=max(top,9150.);
	// Clear air between the two layers, crossed in one step.
	float high_bottom=sky_upper.x>0.?sky_upper.y-350.:(sky_shape.z>0.?8450.:top);
	float t0=0.;
	float t1=min(dist,42000.);
	if(abs(ray.y)>.0004){
		float a=(bottom-cam.y)/ray.y;
		float b=(top-cam.y)/ray.y;
		t0=max(t0,min(a,b));
		t1=min(t1,max(a,b));
	}else if(cam.y<bottom||cam.y>top)t1=-1.;
	float jitter=fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))));
	float trans=1.;
	vec3 clouds=vec3(0.);
	float ds=first+t0*(growth-1.);
	float t=t0;
	float phase=.62+.55*pow(mu,3.)+1.5*pow(mu,24.);
	for(int i=0;i<steps;i++){
		if(t>=t1||trans<.02)break;
		float len=min(ds,t1-t);
		float r=t+(.3+.4*jitter)*len;
		float far=smoothstep(70.,300.,len);
		vec3 p=cam+ray*r;
		vec3 c=sky_bank(p,far);
		if(c.x>.001){
			float a=c.x;
			if(volume&&r<3600.){
				float worn=texture(cloud_volume_texture,p/1150.+vec3(sky_clock*.0016,0.,0.)).r*.65+texture(cloud_volume_texture,p/310.).r*.35;
				a=clamp(a-(1.-a)*worn*.9*(1.-smoothstep(1800.,3600.,r)),0.,1.);
			}
			if(a>.001){
				float alpha=1.-exp(-a*len*.0052*sky_size.z);
				float tau=0.;
				if(looks>0)tau+=sky_bank(p+sun*130.,far).x*.9;
				if(looks>1)tau+=sky_bank(p+sun*420.,far).x*1.5;
				if(looks>2)tau+=sky_bank(p+sun*950.,far).x*1.7;
				if(looks==0)tau=(1.-c.y)*1.9;
				else if(looks==1)tau+=(1.-c.y)*1.1;
				float lit=exp(-tau)*(1.-.35*exp(-a*5.));
				vec3 body=shade*mix(.52,1.12,smoothstep(0.,.8,c.y));
				vec3 tone=body*(1.+flash*5.*smoothstep(.75,.2,c.y))+sun_color*lit*phase*.62;
				tone=mix(tone,fog,smoothstep(5000.,32000.,r)*.93);
				clouds+=trans*alpha*tone;
				trans*=1.-alpha;
			}
		}
		// Clear air far from any cloud is crossed in longer steps.
		t+=len+max(0.,-c.z-.16)*800.;
		ds*=growth;
		float h=cam.y+ray.y*t;
		if(h>low_top&&h<high_bottom){
			t+=abs(ray.y)<.0004?t1:(ray.y>0.?high_bottom-h:h-low_top)/abs(ray.y);
			ds=max(ds,first+t*(growth-1.)*.5);
		}
	}
	col=col*trans+clouds;
	float grey=dot(col,vec3(.3,.59,.11));
	col=mix(vec3(grey),col,saturation);
	// Soft shoulder, then a little contrast around the middle, in display space.
	col=max(col,vec3(0.));
	col*=1.12; // Exposure
	col=mix(col,1.-exp(-(col-.55)*1.6)*.45,step(.55,col)*smoothstep(.55,.8,col));
	vec3 g=sqrt(clamp(col,0.,1.));
	g=mix(g,g*g*(3.-2.*g),.14);
	col=g*g;
	col*=1.-.24*dot(uv-.5,uv-.5);
	vec3 retro=dither(vec4(col,1.),FRAGCOORD.xy,5).rgb;
	ALBEDO=mix(col,retro,grain);
}
