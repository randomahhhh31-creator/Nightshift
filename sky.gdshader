shader_type canvas_item;
uniform vec3 forward;
uniform vec3 right;
uniform vec3 up;
uniform float zoom;
uniform int layout_id;
float hash(vec2 p){return fract(sin(dot(p,vec2(41.3,75.8)))*18473.23);}
float noise(vec2 p){
 vec2 a=floor(p),b=smoothstep(vec2(0.),vec2(1.),fract(p));
 return mix(mix(hash(a),hash(a+vec2(1,0)),b.x),mix(hash(a+vec2(0,1)),hash(a+1.),b.x),b.y);
}
void fragment(){
 vec3 dir=normalize(forward+zoom*(right*(UV.x-.5)*3.5556+up*(.5-UV.y)*2.));
 float h=dir.y;
 vec3 sun=normalize(vec3(.255,.164,-1.));
 float d=distance(dir,sun);
 vec3 sky=mix(vec3(1.,.552,.308),vec3(.72,.335,.53),smoothstep(.0,.24,h));
 sky=mix(sky,vec3(.166,.165,.436),smoothstep(.135,.58,h));
 vec2 uv=dir.xz/max(.02,h);
 float clouds=noise(uv*1.6)*.63+noise(uv*4.)*.23+noise(uv*9.)*.14;
 sky+=smoothstep(.46,.86,clouds)*vec3(.27,.21,.166)*smoothstep(0.,.18,h);
 sky+=vec3(.6,.33,.095)*exp(-5.*d)+vec3(.46,.52,.43)*(1.-smoothstep(.071,.073,d));
 if(h<0.) sky=mix(vec3(.205,.163,.32),vec3(.88,.393,.32),exp(h*7.));
 if(layout_id==1)sky=mix(sky,vec3(.24,.58,.82)+.28*sky,.59);
 if(layout_id==2)sky=mix(sky,vec3(.95,.57,.23)*(.55+sky.r),.45);
 if(layout_id==4)sky=vec3(.06,.25,.43)+sky*vec3(.45,.72,.64);
 if(layout_id==3)sky=sky*vec3(.19,.32,.65)+vec3(.025,.042,.1);
 COLOR=vec4(sky,1.);
}




