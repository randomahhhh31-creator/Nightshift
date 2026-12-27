shader_type canvas_item;
uniform vec3 forward;
uniform vec3 right;
uniform vec3 up;
uniform vec3 eye;
uniform float zoom;
float hash(vec2 p){
 vec3 a=fract(p.xyx*vec3(.1031,.1030,.0973));
 a+=dot(a,a.yzx+33.33);
 return fract((a.x+a.y)*a.z);
}
float noise(vec2 p){
 vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
float fb(vec2 p){
 mat2 r=mat2(vec2(1.76,1.08),vec2(-1.08,1.76));
 float f=0.,v=.52;
 for(int k=0;k<5;k++){ f+=v*noise(p);p=r*p+3.61;v*=.49; }
 return f;
}
void fragment(){
 vec3 ray=normalize(forward+zoom*(right*(UV.x-.5)*3.55556+up*(.5-UV.y)*2.));
 float h=ray.y;
 vec3 sun=normalize(vec3(-.39,.138,-1.));
 float light=distance(ray,sun);
 vec3 horizon=vec3(1.,.665,.502);
 vec3 sky=mix(horizon,vec3(.448,.29,.60),smoothstep(-.045,.345,h));
 sky=mix(sky,vec3(.026,.044,.23),smoothstep(.25,.7,h));
 float dust=fb(ray.xy*4.+ray.z*2.);
 sky+=vec3(.24,.073,.193)*smoothstep(.37,.85,dust);
 vec2 stars=ray.xy*491.+ray.z*278.;
 sky+=smoothstep(.994,1.,hash(floor(stars)))*smoothstep(.25,.64,h)*.78*(1.-smoothstep(.02,.47,length(fract(stars)-.5)));
 // A tilted, banded gas giant, lit from the left. Intersect the
 // equatorial plane separately to occlude the far side of the rings.
 vec3 center=normalize(vec3(.30,.355,-1.));
 vec3 axis=normalize(vec3(-.34,.92,.25));
 float radius=.293;
 float projection=dot(ray,center);
 float disc=projection*projection-1.+radius*radius;
 float depth=99.;
 if(projection>0.){
  float limb=abs(disc);
  sky+=vec3(.61,.28,.19)*exp(-limb*76.)*.58;
  if(disc>0.){
   depth=projection-sqrt(disc);
   vec3 normal=(depth*ray-center)/radius;
   float latitude=dot(axis,normal);
   float lat=latitude+.041*fb(normal.xy*8.+normal.z*3.)+.008*sin(35.*normal.x+latitude*17.);
   float band=fb(vec2(lat*31.,normal.x*2.+TIME*.005));
   vec3 tone=mix(vec3(.39,.27,.61),vec3(.98,.64,.49),smoothstep(.13,.85,band));
   tone+=vec3(.21,.16,.10)*sin(49.*lat+band)*.43;
   vec3 l=normalize(vec3(-1.,.32,-.16));
   float lit=smoothstep(-.24,.81,dot(normal,l));
   float rim=pow(1.-max(dot(-ray,normal),0.),2.);
   sky=mix(vec3(.18,.13,.38),tone,lit)+vec3(.89,.59,.38)*rim*(.32+lit);
   sky=mix(sky,horizon,.39*exp(-max(h,0.)*6.));
  }
  float t=dot(center,axis)/dot(ray,axis);
  if(t>0. && t<depth){
   vec3 p=t*ray-center;
   float r=length(p)/radius;
   float mask=smoothstep(1.23,1.26,r)*(1.-smoothstep(2.17,2.2,r));
   float gap=smoothstep(.01,.026,abs(r-1.81))*smoothstep(.001,.009,abs(r-2.04));
   float rings=.35+.48*noise(vec2(r*59.,4.))+.11*cos(r*390.);
   float glow=1.-.66*smoothstep(.28,.49,p.x);
   sky=mix(sky,vec3(1.22,.895,.65)*glow,mask*rings*gap);
   sky+=vec3(.62,.35,.21)*exp(-abs(r-2.215)*300.);
  }
 }
 sky+=vec3(1.,.49,.18)*exp(-4.8*light)+vec3(.9,.61,.42)*exp(-21.*light);
 sky+=vec3(1.3,1.1,.88)*(1.-smoothstep(.047,.049,light));
 if(h>.018){
  vec2 coords=ray.xz/(h+.04)*vec2(.48,1.55);
  float wisps=fb(coords+TIME*.009);
  sky=mix(sky,vec3(1.,.78,.67),.33*smoothstep(.54,.83,wisps)*(1.-smoothstep(.13,.69,h)));
 }
 if(h<.02){
  vec2 q=(eye.xz+ray.xz*(eye.y+88.)/max(.012,-h)+vec2(TIME*1.9,0.))*.008;
  float v=fb(q);
  float a=fb(q+vec2(.11,.06));
  vec3 sea=mix(vec3(.37,.29,.59),vec3(1.16,.81,.70),smoothstep(.16,.8,v+(v-a)*1.7));
  sea+=vec3(.43,.23,.09)*exp(-light*2.7);
  sky=mix(sky,sea,smoothstep(-.012,.24,-h));
 }
 COLOR=vec4(sky,1.);
}
