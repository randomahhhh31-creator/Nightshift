shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,blend_add;
varying vec3 disc_position;
uniform float near_field;
float hash(vec2 p){
 vec3 v=fract(p.xyx*vec3(.1031,.103,.0973));
 v+=dot(v,v.yzx+33.33);
 return fract((v.x+v.y)*v.z);
}
float noise(vec2 p){
 vec2 b=floor(p),f=smoothstep(vec2(0.),vec2(1.),fract(p));
 return mix(mix(hash(b),hash(b+vec2(1.,0.)),f.x),mix(hash(b+vec2(0.,1.)),hash(b+vec2(1.)),f.x),f.y);
}
void vertex(){disc_position=VERTEX;}
void fragment(){
 float r=length(disc_position.xz)/100.;
 float a=atan(disc_position.z,disc_position.x);
 float clock=TIME*.35;
 float rot=a-clock*pow(max(.8,r),-1.42)-r*1.95;
 vec2 orbit=vec2(cos(rot),sin(rot));
 float spiral=r+.028*noise(orbit*6.+r*4.)+.012*sin(rot*7.+r*4.);
 float f=noise(vec2(spiral*55.,orbit.y*3.))*.4+noise(vec2(spiral*19.,orbit.x*6.))*.4+noise(vec2(spiral*170.,clock))*.2;
 float filaments=.56+.44*sin(spiral*134.+orbit.x*4.);
 float envelope=smoothstep(1.08,1.3,r)*(1.-smoothstep(1.5,4.75,r));
 float density=envelope*(.24+1.54*f*f+.34*filaments);
 vec3 to_eye=normalize(CAMERA_POSITION_WORLD-MODEL_MATRIX[3].xyz);
 float beam=dot(normalize(vec3(-disc_position.z,0.,disc_position.x)),to_eye);
 vec3 ember=mix(vec3(1.,.18,.075),vec3(1.,.72,.28),smoothstep(.2,1.14,density+.25*beam));
 vec3 heat=mix(ember,vec3(1.,.96,.77),1.-smoothstep(1.2,1.84,r));
 float glow=exp(-abs(r-1.35)*5.);
 ALBEDO=heat*(1.+.5*glow);
 ALPHA=clamp((density*(.75+.24*beam)+glow*.34)*(1.+near_field*.24),0.,1.);
}


