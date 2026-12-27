shader_type canvas_item;
uniform vec3 forward;
uniform vec3 right;
uniform vec3 up;
uniform vec3 eye;
uniform float zoom;
uniform int layout_id;
float hash(vec2 p){
 vec3 a=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
 a+=dot(a,a.yzx+33.33);
 return fract((a.x+a.y)*a.z);
}
float noise(vec2 p){
 vec2 i=floor(p),a=smoothstep(vec2(0.),vec2(1.),fract(p));
 return mix(mix(hash(i),hash(i+vec2(1,0)),a.x),mix(hash(i+vec2(0,1)),hash(i+1.),a.x),a.y);
}
float dust(vec2 p){
 float f=0.;
 for(int i=0;i<5;i++){f+=noise(p)*(.51/exp2(float(i)));p=mat2(vec2(1.5,-1.43),vec2(1.43,1.5))*p+12.;}
 return f;
}
float stars(vec2 p){
 float seed=hash(floor(p));
 vec2 d=fract(p)-.5;
 return smoothstep(.935,1.,seed)*exp(-dot(d,d)*125.);
}
vec3 cosmos(vec2 space,float arm_base){
 float neb=dust(space*4.+3.);
 float arm=exp(-abs(arm_base+.7*(neb-.53))*5.);
 vec3 col=vec3(.008,.012,.05)+vec3(.084,.075,.21)*neb;
 col+=mix(vec3(.08,.29,.59),vec3(.58,.093,.42),noise(space*2.))*arm*neb;
 return col+(stars(space*170.)*.71+stars(space*382.)*.45+stars(space*63.)*.8)*vec3(.85,.92,1.);
}
void fragment(){
 vec3 dir=normalize(forward+zoom*(right*(UV.x-.5)*3.55556+up*(.5-UV.y)*2.));
 vec3 center=vec3(148.,142.,-623.)-eye;
 vec3 axis=normalize(center);
 vec3 side=normalize(cross(axis,vec3(0,1,0)));
 vec3 vert=cross(side,axis);
 float proximity=1.-smoothstep(322.,740.,length(center));
 float facing=dot(dir,axis);
 vec2 q=vec2(dot(dir,side),dot(dir,vert))*length(center)/100.;
 q=mat2(vec2(.991,.134),vec2(-.134,.991))*q;
 float r=length(q);
 vec3 bent=normalize(dir-axis*max(0.,facing)*(.48+.19*proximity)/(r*r+.6));
 vec2 space=vec2(atan(bent.z,bent.x),asin(clamp(bent.y,-1.,1.)));
 float arm_base=bent.y+.36*bent.x+.2*sin(4.*bent.z);
 vec3 col=cosmos(space,arm_base);
 if(abs(space.x)>2.5) col=mix(col,cosmos(vec2(atan(-bent.z,-bent.x),space.y),arm_base),smoothstep(2.5,3.,abs(space.x)));
 vec3 bg=col;
 if(facing>.0){
  float a=atan(q.y,q.x);
  float haze=exp(-.67*abs(r-1.));
  col+=vec3(.41,.15,.065)*haze;
  float ring=abs(r-1.);
  float detail=.52+.8*dust(vec2(r*42.,a*1.8-TIME*.16));
  float arc=exp(-ring*6.)*detail+.5*exp(-abs(r-1.11)*30.);
  col+=vec3(1.,.57,.24)*arc+vec3(1.,.88,.66)*exp(-ring*73.)*2.;
  col*=smoothstep(.955,1.014,r);
  // Secondary image of the disc curved behind the event horizon.
  float thin=abs(r-1.046-.023*sin(a*3.+TIME*.21));
  float stream=dust(vec2(r*69.,a*1.7-TIME*.26));
  col+=vec3(1.,.65,.27)*exp(-thin*24.)*(stream+proximity*.28);
  col+=vec3(.37,.097,.08)*exp(-ring*1.65)*(1.+proximity);
 }
 COLOR=vec4(mix(bg,col,smoothstep(.02,.62,facing)),1.);
}




