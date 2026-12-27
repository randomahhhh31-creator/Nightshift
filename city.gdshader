shader_type spatial;
render_mode cull_disabled,unshaded;
varying vec3 world;
uniform float night;
uniform vec2 tunnel;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 vec3 c=COLOR.rgb;
 vec3 n=normalize(cross(dFdx(world),dFdy(world)));
 float side=dot(n,vec3(.244,.157,-.957));
 c*=mix(vec3(.94,.87,1.),vec3(.5,.56,.84),night);
 c+=c*vec3(.64,.28,.09)*max(side,0.)*(1.-night);
 if(COLOR.a<.6){
 vec2 coords=vec2(world.x+world.z,world.y)*vec2(.375,.315);
 vec2 grid=floor(coords);
 vec2 xy=fract(coords);
 float group=fract(sin(dot(grid,vec2(21.486,34.57)))*3141.);
 if(xy.x>.25 && xy.y>.32 && xy.y<.83){
 c*=.65;
 if(group>.71)c=mix(vec3(.49,.65,.86),vec3(1.,.78,.43),smoothstep(.78,.93,group))*(.56+.44*group);
 }
 c+=vec3(.15,.05,.07)*smoothstep(0.,110.,world.y);
 }
 if(UV.y>1.){
  float h=UV.y-4.;
  float d=UV.x;
  if(d>tunnel.x && d<tunnel.y){
   float pool=pow(.5+.5*cos(d*.523599),2.);
   c*=.64+pool*.68;
   c+=vec3(.07,.105,.20)*pool*smoothstep(1.,6.,h);
   c+=vec3(.13,.43,.55)*exp(-3.8*abs(h-5.7));
   c+=vec3(.47,.19,.055)*exp(-3.2*abs(h-2.4));
   c*=1.-.32*step(.974,fract(d*.25));
  }else{
   c+=vec3(.22,.21,.16)*pow(.5+.5*cos(d*.174533),8.)*(.3+.7*night);
  }
 }
 float dist=distance(world,CAMERA_POSITION_WORLD);
 if(COLOR.b>.70 && COLOR.r>.85)c+=vec3(.42,.46,.49);
 ALBEDO=mix(c,mix(vec3(.84,.49,.56),vec3(.16,.17,.34),night),smoothstep(65.,640.,dist)*.86);
}




