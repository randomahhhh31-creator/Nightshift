uniform float clock=0.;
uniform vec3 fog_color : source_color=vec3(.6,.62,.6);
uniform float fog_far=16000.;
uniform sampler2D sheet0 : filter_linear_mipmap;
uniform sampler2D sheet1 : filter_linear_mipmap;
uniform sampler2D sheet2 : filter_linear_mipmap;
uniform sampler2D sheet3 : filter_linear_mipmap;
varying flat float kind;
varying flat float age;
varying flat float haze;
void vertex(){
	vec3 velocity=MODEL_MATRIX[0].xyz;
	float born=MODEL_MATRIX[1].x;
	float life=MODEL_MATRIX[1].y;
	float rise=MODEL_MATRIX[1].z;
	vec2 size=MODEL_MATRIX[2].xy;
	float code=MODEL_MATRIX[2].z;
	kind=floor(code);
	float t=clock-born;
	age=life>0.?t/life:2.;
	float drag=kind==2.?.7:2.1;
	vec3 at=MODEL_MATRIX[3].xyz+velocity*(1.-exp(-drag*t))/drag+vec3(0.,rise*t*(kind==2.?t*.5:1.),0.);
	float s=mix(size.x,size.y,1.-(1.-age)*(1.-age));
	vec3 right=INV_VIEW_MATRIX[0].xyz;
	vec3 up=INV_VIEW_MATRIX[1].xyz;
	vec2 corner=VERTEX.xy;
	if(kind==2.){
		// Streak along the direction of travel as seen on screen.
		vec3 way=normalize(velocity+vec3(.001));
		vec3 look=normalize(CAMERA_POSITION_WORLD-at);
		up=way;
		right=normalize(cross(way,look));
		corner.y*=9.;
	}else{
		float a=fract(code)*7.+t*.35;
		corner=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*corner;
	}
	vec3 world=at+(right*corner.x+up*corner.y)*s;
	if(age<0.||age>1.)world=vec3(0.,-90000.,0.);
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(world,1.);
	haze=smoothstep(fog_far*.15,fog_far*1.2,distance(CAMERA_POSITION_WORLD,at));
}
float mask(vec2 uv){
	if(kind<.5)return texture(sheet0,uv).r;
	if(kind<1.5)return texture(sheet1,uv).r;
	if(kind<2.5)return smoothstep(.5,.0,abs(uv.x-.5))*smoothstep(.5,.2,abs(uv.y-.5));
	return texture(sheet3,uv).r;
}
