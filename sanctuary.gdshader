shader_type spatial;
render_mode unshaded,cull_disabled;
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 vec3 n=normalize(cross(dFdx(world),dFdy(world)));
 float lit=clamp(dot(n,normalize(vec3(-.69,.46,-.58))),0.,1.);
 vec3 c=COLOR.rgb*(vec3(.66,.55,.87)+vec3(.67,.38,.125)*lit);
 if(COLOR.g>.76 && COLOR.b>.74)c=COLOR.rgb*1.24+vec3(.22,.04,0.);
 if(COLOR.b>.8 && COLOR.r<.5){
  float v=world.y+TIME*22.;
  float x=world.z+world.x;
  float water=sin(x*5.+sin(v*.33)+v*.22)+.65*cos(x*27.+v*.54);
  c=mix(vec3(.34,.67,.93),vec3(1.1,.91,.97),.5+.25*water);
 }
 float d=length(CAMERA_POSITION_WORLD-world);
 float haze=1.-exp(-max(0.,d-48.)*.0026);
 haze=max(haze,smoothstep(51.,152.,-world.y));
 ALBEDO=mix(c,mix(vec3(1.,.655,.56),vec3(.62,.40,.67),smoothstep(-.04,.42,(world.y-CAMERA_POSITION_WORLD.y)/d)),haze);
}
