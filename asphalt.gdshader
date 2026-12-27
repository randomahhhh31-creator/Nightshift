shader_type spatial;
render_mode cull_disabled,unshaded;
#include "res://trace.gdshaderinc"
uniform vec4 car_pos[13];
uniform vec4 car_back[13];
uniform vec4 paint[13];
uniform int vehicle_count;
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
uniform float circuit=3240.;
uniform vec2 tunnel=vec2(1660.,2010.);
void fragment(){
 float x=UV.x;
 float d=UV.y;
 float grain=fract(sin(dot(floor(UV*34.),vec2(37.,53.)))*319.45);
 vec3 color=mix(vec3(.18,.164,.22),vec3(.275,.25,.31),.4+.22*cos(x*1.2)+.17*sin(x*4.6)+grain*.19);
 color+=vec3(.074,.037,.005)*pow(.5+.5*sin(d*.19),2.);
 if(abs(x)>7.45) color=vec3(.14,.12,.18);
 if(abs(abs(x)-7.27)<.09 || (abs(abs(x)-2.55)<.085 && mod(d,10.)<4.8)) color=vec3(.855,.8,.754);
 if(abs(x)>7.68)color=mix(vec3(.88,.28,.125),vec3(.93,.865,.779),step(2.,mod(d,4.)));
 if(mod(d+1.,circuit)<1.8) color=mix(vec3(.14,.12,.19),vec3(.95),mod(floor(x/.6)+floor(mod(d+1.,circuit)/.6),2.));
 if(d>circuit-80. && abs(abs(x)-2.55)<1.35){
 float box=mod(circuit-d+(x>0.?5.7:0.),11.4);
 if(box<.12 || (box<1.25 && abs(abs(x)-2.55)>1.22))color=vec3(.8,.7,.48);
 }
 vec3 eye=normalize(CAMERA_POSITION_WORLD-world);
 vec3 n=face_normal(world,eye);
 vec3 ray=reflect(-eye,n);
 float roof=smoothstep(tunnel.x-3.,tunnel.x+4.,d)*(1.-smoothstep(tunnel.y-4.,tunnel.y+3.,d));
 float lamp=pow(.5+.5*cos(d*(roof>.5?.523599:.174533)),4.);
 float sun=(1.-night)*(1.-roof)*smoothstep(150.,500.,city_ray(world+n*.05,sun_dir));
 vec3 shade=color*mix(vec3(.65,.66,.89),vec3(.34,.40,.63),night);
 shade+=color*sun*vec3(.43,.27,.16);
 shade*=1.-roof*.42;
 // Dry, rough aggregate has broad diffuse highlights and no mirror image.
 shade*=.955+.09*grain;
 shade+=vec3(.041,.031,.025)*sun*pow(max(dot(ray,sun_dir),0.),5.);
 vec3 lights=lamp*vec3(.12,.14,.19)*(.22+.78*max(roof,night))*(.42+.58*smoothstep(0.,6.,abs(x)));

 float shadow=0.;
 for(int i=0;i<13;i++){
  if(i>=vehicle_count)break;
  vec3 delta=world-car_pos[i].xyz;
  if(dot(delta,delta)>8100.)continue;
  vec3 back=car_back[i].xyz;
  vec3 right=normalize(cross(vec3(0.,1.,0.),back));
  vec3 up=cross(back,right);
  mat3 local=transpose(mat3(right,up,back));
  vec3 p=local*delta;
  float len=car_pos[i].w;
  float w=car_back[i].w;
  float front=-p.z-len;
  float tail=p.z-len;
  float lateral=abs(p.x);
  if(front>0. && front<26.){
   float beam=1.-smoothstep(.25,1.12+front*.26,abs(lateral-.66));
   lights+=vec3(.24,.28,.33)*beam*(1.-smoothstep(2.,26.,front))*smoothstep(0.,2.,front)*(.21+.79*max(night,roof));
  }
  if(tail>0. && tail<6.){
   float red=exp(-tail*.85)*exp(-2.4*abs(lateral-.54));
   lights+=vec3(.37,.026,.015)*red*(.42+night*.35+paint[i].a*.87);
  }
  if(!tracing)continue;
  vec3 size=vec3(.965*w,.325,len);
  vec3 origin=p-vec3(0.,.48,0.);
  vec3 cabin=p-vec3(0.,.91,.18);
  vec3 top=vec3(.79*w,.31,len*.53);
  if(sun>0. && dot(p,p)<135.){
    vec3 light_inv=reciprocal(local*sun_dir);
    if(min(box_ray(origin,light_inv,size),box_ray(cabin,light_inv,top))<12.)shadow=1.;
  }
 }
 shade*=1.-.43*shadow*sun;
 ALBEDO=shade+lights*.78;
}







