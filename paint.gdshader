shader_type spatial;
render_mode cull_disabled,unshaded;
#include "res://trace.gdshaderinc"
uniform float brake=0.;
uniform float covered=0.;
uniform float lamp=0.;
varying vec3 world;
uniform vec3 dents[12];
uniform vec4 strikes[12];
varying float crushed;
uniform int dent_count;
varying float scuff;
varying vec3 panel;
void vertex(){
 vec3 original=VERTEX;
 panel=original;
 vec3 crease=vec3(0.);
 scuff=0.; crushed=0.;
 for(int i=0;i<12;i++){
  if(i>=dent_count)break;
  vec2 hit=dents[i].xy;
  float depth=dents[i].z;
  vec2 offset=original.xz-hit;
  vec2 normal=strikes[i].xy;
  vec2 tangent=vec2(-normal.y,normal.x);
  float across=dot(offset,tangent);
  float along=dot(offset,normal);
  float drag=strikes[i].z;
  float reach=.43+1.48*depth;
  float radius=length(vec2(across/(reach+drag*.55),along/reach));
  float influence=1.-smoothstep(.08,1.,radius);
  float amount=influence*depth*(1.-.84*smoothstep(.67,1.35,original.y));
  float fold=sin(along*17.+across*4.+original.y*8.);
  crease.xz-=normal*amount*(.91+.09*fold);
  crease.xz+=tangent*amount*(.14*drag*strikes[i].w+.08*sin(across*13.));
  crease.y+=amount*(.36*fold+.25*smoothstep(.25,.65,original.y)-.09);
  float streak=drag*(1.-smoothstep(.14,.55,abs(along)))*(1.-smoothstep(.3,1.66,abs(across)))*(1.-smoothstep(.07,.24,abs(original.y-.49)));
  scuff=max(scuff,max(streak,amount*1.8));
  crushed=max(crushed,amount);
 }
 VERTEX+=clamp(crease,vec3(-.68,-.13,-.68),vec3(.68,.39,.68));
 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 vec3 eye=normalize(CAMERA_POSITION_WORLD-world);
 vec3 n=face_normal(world,eye);
 vec3 ray=reflect(-eye,n);
 vec3 tint=COLOR.rgb;
 float rim=pow(1.-clamp(dot(n,eye),0.,1.),3.);
 float sun=(1.-night)*(1.-covered);
 sun*=smoothstep(220.,550.,city_ray(world,sun_dir));
 vec3 env=reflected_city(world,ray);
 env=mix(env,vec3(.18,.23,.32)+vec3(.53,.67,.85)*lamp*clamp(ray.y,0.,1.),covered);
 float lit=max(0.,dot(n,sun_dir));
 float sky=clamp(.5+.5*n.y,0.,1.);
 vec3 fill=mix(vec3(.46,.45,.58),vec3(.98,.92,1.04),sky);
 fill*=1.-.30*night-.25*covered;
 vec3 base=tint*(fill+vec3(.88,.63,.34)*sun*lit+lamp*vec3(.19,.25,.31));
 float finish=.14+.45*rim;
 // Window tint is encoded in the original mesh palette.
 if(distance(tint,vec3(.15,.141,.259))<.025 || distance(tint,vec3(.37,.325,.44))<.025 ||
    distance(tint,vec3(.235,.2,.31))<.025)finish=.6+.26*rim;
 
 if(max(tint.r,max(tint.g,tint.b))<.15)finish=.045+.12*rim;
 base=mix(base,env,finish)+tint*(.16+rim*.11);
 base+=vec3(1.,.78,.59)*sun*pow(max(0.,dot(ray,sun_dir)),96.)*.68;
 if(tint.r>.93&&tint.g<.2&&tint.b>.21)base=vec3(1.,.075,.13)+brake*vec3(.3,.39,.16);
 if(tint.g>.95&&tint.r>.97&&tint.b<.86&&tint.b>.70)base=vec3(1.,.98,.89);
 float scrape=smoothstep(.45,.68,fract(sin(dot(floor(panel*vec3(6.,149.,6.)),vec3(11.,55.,37.)))*345.));
 if(tint.r>.93&&tint.g<.2&&tint.b>.21)base*=1.-.96*smoothstep(.12,.24,crushed);
 ALBEDO=mix(base,vec3(.16,.14,.16)+.26*scrape,clamp(scuff,0.,.87));
}






