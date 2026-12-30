shader_type spatial;
// Vertex snap and affine texture mapping adapted from ultimate-retro-shader-collection (MIT, see
// vendor licenses). Paint, panel lines and damage by Nightshift.
render_mode cull_disabled, specular_schlick_ggx;
uniform bool snap_enabled;
uniform sampler2D albedo_texture : source_color,filter_nearest_mipmap;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
uniform bool textured=true;
uniform vec3 paint : source_color=vec3(1.);
uniform vec3 accent : source_color=vec3(.5,.2,.1);
uniform float wear[8]; // 0 intact, 1 destroyed, by part
uniform float heat=0.; // Nozzle glow
uniform float wet=0.;
uniform vec3 nozzle=vec3(0.); // Up, sideways and opposite ways, radians
uniform vec3 hinge=vec3(0.,0.,1000.); // Of the right nozzle. The left one mirrors it.
varying float position_w;
varying vec2 original_uv;
varying vec3 local;
varying flat float hurt;
varying flat float hot;
void vertex(){
	original_uv=UV;
	local=VERTEX;
	int part=int(floor(COLOR.r*16.+.5));
	hurt=wear[clamp(part,0,7)];
	hot=part==6?1.:0.;
	// Thrust vectoring: the end of the engine turns about its hinge.
	if(part==6 && VERTEX.z>hinge.z && abs(abs(VERTEX.x)-hinge.x)<1.15){
		float side=VERTEX.x<0.?-1.:1.;
		vec3 q=VERTEX-vec3(hinge.x*side,hinge.yz);
		float up=(nozzle.x-nozzle.z*side)*smoothstep(0.,.25,q.z);
		float over=nozzle.y*smoothstep(0.,.25,q.z);
		q.yz=vec2(q.y*cos(up)+q.z*sin(up),q.z*cos(up)-q.y*sin(up));
		q.xz=vec2(q.x*cos(over)-q.z*sin(over),q.z*cos(over)+q.x*sin(over));
		VERTEX=q+vec3(hinge.x*side,hinge.yz);
	}
	// Buckled skin on badly hit parts.
	VERTEX+=NORMAL*(fract(sin(dot(VERTEX,vec3(12.98,78.23,37.71)))*43758.5)-.5)*.16*hurt*hurt;
	POSITION=PROJECTION_MATRIX*MODELVIEW_MATRIX*vec4(VERTEX,1.);
	if(snap_enabled && POSITION.w>1.){
		vec2 grid=vec2(400.,225.);
		POSITION.xy=floor(POSITION.xy/POSITION.w*grid)/grid*POSITION.w;
	}
	position_w=POSITION.w;
	UV*=abs(POSITION.w);
}
void fragment(){
	vec2 uv=mix(original_uv,UV/max(.001,abs(position_w)),.23);
	float tone=COLOR.g;
	bool glass=COLOR.b>.5;
	vec3 blend=abs(NORMAL);
	float n=texture(grain,local.xz*.09+local.y*.05).r;
	float m=texture(grain,local.zy*.31+local.x*.21).r;
	vec3 skin;
	if(textured){
		skin=texture(albedo_texture,uv).rgb*2.3*paint;
	}else{
		// Painted metal: two grey bands, stains running aft and panel joints.
		float band=smoothstep(.46,.5,texture(grain,local.xz*.021+.3).r);
		skin=paint*tone*mix(1.,.72,band)*(.78+.44*n);
		vec2 joint=abs(fract(local.xz*vec2(.62,.41)+.2)-.5);
		float line=smoothstep(.482,.496,max(joint.x,joint.y));
		skin*=1.-.38*line;
		skin=mix(skin,accent*(.7+.5*n),step(.985,fract(local.z*.09+.63))*step(.5,tone));
	}
	float rough=.62;
	float metal=.25;
	if(glass){skin=vec3(.05,.07,.08);rough=.12;metal=.6;}
	// Damage: scorched paint, then bare torn metal, then holes.
	float d=m*.62+n*.38;
	float burnt=smoothstep(.06,.6,hurt-d*.62)*.82;
	skin=mix(skin,vec3(.035,.03,.028)*(.6+n),burnt*step(.001,hurt));
	float torn=smoothstep(.5,.54,hurt*1.05-d*.8+.06)*step(.12,hurt);
	skin=mix(skin,vec3(.42,.38,.34)*n*1.6,torn*.8);
	if(hurt>.42 && m+n*.25<hurt*.62-.02)discard;
	ALBEDO=textured?skin:skin*1.7;
	ROUGHNESS=mix(rough,.3,wet);
	METALLIC=metal;
	SPECULAR=.4;
	// Sky light catching the edges keeps the shape readable against a dark or bright sky.
	float edge=pow(1.-abs(dot(NORMAL,VIEW)),2.6);
	vec3 rim=(skin*.20+vec3(.035,.042,.05)*edge*2.2)*(1.-burnt*.6);
	EMISSION=rim+vec3(1.,.24,.05)*hot*heat*smoothstep(.0,1.,n+.2)*1.4+vec3(1.,.3,.06)*torn*smoothstep(.62,.7,m)*.5*hurt;
}
