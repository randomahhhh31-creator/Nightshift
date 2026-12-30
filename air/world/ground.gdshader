shader_type spatial;
render_mode cull_disabled;
#include "res://world/sky.gdshaderinc"
#include "res://world/water.gdshaderinc"
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap;
// Meadow, woodland floor, bare soil, sand, snow. Half grey leaves the painted colour alone.
uniform sampler2DArray soils : repeat_enable, filter_linear_mipmap;
varying vec3 at;
varying vec3 slope;
varying float above; // Height of the land itself, negative under water
void vertex(){
	// Water and land are one surface. Two surfaces a few metres apart flickered against each other far away.
	above=clamp(VERTEX.y,-14.,40.);
	if(VERTEX.y<0.){VERTEX.y=0.; NORMAL=vec3(0.,1.,0.);}
	at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	slope=NORMAL;
}
float chance(vec2 cell){return fract(sin(dot(cell,vec2(127.1,311.7)))*43758.5453);}
// A ground picture at two sizes, so that it neither repeats visibly from the air nor blurs up close.
vec3 soil(float layer,vec2 p,float away){
	vec3 wide=texture(soils,vec3(p/173.+.19,layer)).rgb;
	vec3 fine=texture(soils,vec3(p.yx/13.,layer)).rgb;
	return (wide*2.)*mix(vec3(1.),fine*2.,1.-smoothstep(90.,700.,away));
}
void fragment(){
	if(above<0.){
		vec3 n;
		float r;
		// Land under the sea was clamped to 14 m down, which is as deep as the colour needs.
		vec3 sea=water(at.xz,length(VERTEX),-above,n,r);
		NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
		ALBEDO=sea*mix(.5,1.,sky_shadow(at));
		ROUGHNESS=r;
		SPECULAR=.6;
		METALLIC=.1;
	}else{
	vec3 c=COLOR.rgb;
	float fine=sqrt(texture(rock,at.xz*.0034).g);
	float close=sqrt(texture(rock,at.xz*.031).g);
	float wide=sky_noise(at.xz/5200.);
	float mid=sky_noise(at.xz/1370.+.4);
	float steep=1.-slope.y;
	// Meadow, dry grass and dark heath in large soft patches. Bare rock where it is steep or high.
	vec3 grass=mix(vec3(.150,.165,.078),vec3(.310,.262,.135),smoothstep(.30,.72,wide*.55+mid*.35+fine*.12));
	grass=mix(grass,vec3(.080,.100,.058),smoothstep(.44,.74,mid*.7+fine*.36)*.8);
	vec3 stone=mix(vec3(.20,.185,.165),vec3(.44,.40,.345),fine);
	float away=length(VERTEX);
	// Woodland floor under the dark patches of heath, meadow elsewhere.
	grass*=mix(soil(0.,at.xz,away),soil(1.,at.xz,away),smoothstep(.46,.66,mid*.7+fine*.36));
	float bare=max(smoothstep(.10,.34,steep+fine*.12-.05),smoothstep(700.,1500.,at.y+mid*500.-250.)*.85);
	vec3 col=mix(grass,stone,bare);
	// Farmland on the flat low ground: plots in turned rows, ploughed, green or stubble, with tracks between.
	float farm=smoothstep(.43,.50,sky_noise(at.xz/9100.+.27))*(1.-smoothstep(330.,430.,at.y))*(1.-smoothstep(.012,.035,steep))*smoothstep(20.,50.,at.y);
	if(farm>0.){
		vec2 block=floor(at.xz/1800.);
		float turn=(chance(block)-.5)*1.3;
		vec2 p=mat2(vec2(cos(turn),sin(turn)),vec2(-sin(turn),cos(turn)))*at.xz;
		vec2 plot=vec2(430.,240.);
		vec2 cell=floor(p/plot);
		float kind=chance(cell+block*37.);
		vec3 crop=kind<.34?vec3(.155,.105,.062):(kind<.58?vec3(.215,.165,.085):(kind<.82?vec3(.095,.135,.048):vec3(.170,.205,.062)));
		float rows=sin((kind<.5?p.x:p.y)*TAU/14.);
		crop*=1.+.16*rows*(1.-smoothstep(150.,900.,away))+.08*(close-.5);
		vec2 edge=(.5-abs(fract(p/plot)-.5))*plot;
		float track=1.-smoothstep(3.,7.+away*.002,min(edge.x,edge.y));
		crop=mix(crop,vec3(.30,.235,.15),track*(1.-smoothstep(2500.,9000.,away)));
		col=mix(col,crop*soil(2.,at.xz,away),farm);
	}
	// Sand by the water and snow on the peaks.
	col=mix(col,c*soil(above<20.?3.:(at.y>1500.?4.:3.),at.xz,away),smoothstep(.35,.6,COLOR.a));
	col*=.62+.76*fine;
	col*=mix(1.,.72+.56*close,1.-smoothstep(200.,1600.,away));
	ALBEDO=col*2.15*mix(.6,1.,sky_shadow(at));
	ROUGHNESS=1.;
	SPECULAR=.04;
	}
}
