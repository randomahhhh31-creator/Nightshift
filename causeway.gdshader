shader_type spatial;
render_mode unshaded,cull_disabled;
varying vec3 world;
uniform float circuit;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 float x=abs(UV.x),s=UV.y;
 float grain=fract(sin(dot(floor(world.xz*41.),vec2(7.13,63.8)))*16341.);
 vec3 jade=mix(vec3(.086,.09,.194),vec3(.237,.19,.318),.48+.16*cos(x*2.3)+.27*grain);
 jade+=vec3(.13,.047,.004)*(.5+.5*cos(s*.012));
 jade*=.89+.11*smoothstep(.0,.018,abs(fract(s/8.)-.5));
 float trim=exp(-abs(x-7.08)*15.)+exp(-abs(x-7.53)*29.);
 float dash=(1.-smoothstep(.064,.102,abs(x-2.61)))*smoothstep(.52,.55,fract(s/11.));
 jade+=vec3(.87,.52,.21)*trim+vec3(.55,.43,.4)*dash;
 jade+=vec3(.31,.14,.07)*exp(-abs(x-8.2)*.94)*(.55+.45*cos(s*.523599));
 if(mod(s+1.,circuit)<2.)jade+=vec3(.65)*mod(floor(UV.x/.55)+floor(mod(s+1.,circuit)/.55),2.);
 ALBEDO=mix(jade,vec3(.97,.64,.54),smoothstep(60.,580.,distance(world,CAMERA_POSITION_WORLD))*.92);
}
