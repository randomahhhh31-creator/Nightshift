// Each texel holds one building's world centre XZ, roof height and half width.
// The same static acceleration grid is used by the road and all body panels.
uniform sampler2D blocks : filter_nearest,repeat_disable;
uniform vec2 grid_origin;
uniform bool tracing=true;
uniform float night=0.;
const vec3 sun_dir=vec3(.244,.157,-.957);
const vec2 spacing=vec2(44.,43.);
float box_ray(vec3 p,vec3 inv,vec3 radius){
 vec3 a=(-radius-p)*inv;
 vec3 b=(radius-p)*inv;
 vec3 lo=min(a,b),hi=max(a,b);
 float near_t=max(max(lo.x,lo.y),lo.z);
 float far_t=min(min(hi.x,hi.y),hi.z);
 return far_t>max(near_t,.001) ? max(near_t,0.) : 10000.;
}
vec3 reciprocal(vec3 v){
 return mix(vec3(-1.),vec3(1.),step(vec3(0.),v))/max(abs(v),vec3(.00001));
}
float city_ray(vec3 p,vec3 dir){
 if(!tracing)return 10000.;
 vec3 inv=reciprocal(dir);
 vec2 at=(p.xz-grid_origin)/spacing;
 vec2 cell=floor(at);
 vec2 step_dir=sign(dir.xz);
 vec2 stride=abs(inv.xz)*spacing;
 vec2 edge=(cell-at+step(vec2(0.),dir.xz))*spacing*inv.xz;
 for(int i=0;i<15;i++){
  if(any(lessThan(cell,vec2(0.)))||any(greaterThanEqual(cell,vec2(38.,37.))))break;
  vec4 b=texelFetch(blocks,ivec2(cell),0);
  if(b.w>0.){
   float t=box_ray(p-vec3(b.x,(b.z-18.)*.5,b.y),inv,vec3(b.w,(b.z+18.)*.5,b.w*.9));
   if(t<600.)return t;
  }
  if(min(edge.x,edge.y)>560.)break;
  if(edge.x<edge.y){cell.x+=step_dir.x;edge.x+=stride.x;}
  else{cell.y+=step_dir.y;edge.y+=stride.y;}
 }
 return 10000.;
}
vec3 reflected_city(vec3 p,vec3 dir){
 float t=city_ray(p,dir);
 float up=smoothstep(-.05,.55,dir.y);
 vec3 sky=mix(vec3(1.,.56,.35),vec3(.27,.27,.56),up)*mix(vec3(1.),vec3(.17,.27,.58),night);
 sky=mix(vec3(.08,.066,.11),sky,smoothstep(-.06,.03,dir.y));
 float glint=max(dot(dir,sun_dir),0.);
 sky+=vec3(1.,.67,.36)*(pow(glint,55.)*.55+pow(glint,600.)*2.)*(1.-night);
 if(t>=600.)return sky;
 vec3 hit=p+t*dir;
 vec2 panes=vec2(hit.x+hit.z,hit.y)*vec2(.375,.315);
 float lamp=fract(sin(dot(floor(panes),vec2(21.486,34.57)))*3141.);
 vec3 wall=mix(vec3(.12,.10,.21),sky,.38*smoothstep(25.,430.,t));
 if(lamp>.71&&fract(panes.x)>.25&&fract(panes.y)>.32&&fract(panes.y)<.83)
  wall+=mix(vec3(.38,.55,.94),vec3(1.,.7,.39),smoothstep(.78,.93,lamp));
 return wall;
}
vec3 face_normal(vec3 p,vec3 eye){
 vec3 n=normalize(cross(dFdx(p),dFdy(p)));
 return dot(n,eye)<0.?-n:n;
}
