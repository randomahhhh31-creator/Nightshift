shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_always;
varying vec3 world;
uniform float circuit;
uniform float near_field;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 vec3 view=normalize(CAMERA_POSITION_WORLD-world);
 float x=UV.x;
 float d=UV.y;
 float edge=abs(x);
 float stripe=fract(x*.83+.015*sin(d*.41));
 float seam=abs(fract(d/12.)-.5);
 float tube=exp(-min(stripe,1.-stripe)*42.);
 float crest=exp(-seam*150.);
 vec3 hue=.52+.48*cos(x*.45+d*.00145+vec3(0.,2.1,4.2));
 vec3 band=mix(vec3(.16,.43,.83),hue,.7);
 vec3 base=vec3(.025,.045,.159)+band*(.23+.1*stripe);
 base+=band*(tube*.51+crest*.36);
 base+=vec3(.22,.53,.69)*exp(-abs(edge-7.57)*8.);
 base+=vec3(.21,.64,.85)*exp(-abs(edge-2.55)*27.)*smoothstep(.48,.52,fract(d/9.));
 base+=vec3(.78,.58,.34)*exp(-abs(edge-6.99)*22.);
 float glint=pow(max(0.,dot(reflect(-view,vec3(0,1,0)),normalize(vec3(148.,142.,-623.)-world))),45.);
 base+=glint*vec3(.47,.27,.19);
 if(mod(d+1.,circuit)<1.8)base+=vec3(.68)*mod(floor(x/.6)+floor(mod(d+1.,circuit)/.6),2.);
 float pulse=pow(max(0.,cos(d*.076+TIME*6.)),10.);
 base+=vec3(.63,.21,.08)*near_field*(pulse*.32+.63*tube+.18*crest);
 ALBEDO=base;
 ALPHA=clamp(.54+.29*tube+.23*crest+.23*(1.-abs(view.y)),.52,.95);
}


