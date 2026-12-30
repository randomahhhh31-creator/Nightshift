// The sea inside and around the map, after sky.gdshaderinc. The surface is flat, so the waves are all in
// the slope of the water, the colour and the foam: a long swell, wind waves and ripples, each fading out
// before it gets finer than the screen can show.
// Slope of one layer of the smooth noise field, drifting with the wind.
vec2 water_slope(vec2 u,float size,vec2 drift,out float height){
	vec2 p=(u-drift*sky_clock)/size;
	height=sky_smooth(p);
	return vec2(sky_smooth(p+vec2(.02,0.)),sky_smooth(p+vec2(0.,.02)))-height;
}
// depth is metres of water, used near the coast only. Returns the colour; normal is in world space.
vec3 water(vec2 u,float away,float depth,out vec3 normal,out float rough){
	float swell_on=1.-smoothstep(3000.,14000.,away);
	float waves_on=1.-smoothstep(1200.,6500.,away);
	float ripple_on=1.-smoothstep(150.,1200.,away);
	// Gusts make patches of rougher and calmer water, seen from far off.
	float gust=sky_smooth((u-vec2(7.,2.)*sky_clock)/2600.);
	float strength=mix(.55,1.35,smoothstep(.25,.75,gust));
	float h1;
	float h2;
	float h3;
	vec2 slope=water_slope(u,1300.,vec2(11.,3.),h1)*.9*swell_on;
	slope+=water_slope(u.yx+37.,300.,vec2(2.5,8.),h2)*1.25*waves_on*strength;
	slope+=water_slope(u+91.,95.,vec2(-5.,3.),h3)*.9*ripple_on*strength;
	// Long crests running before the wind, bent so that they never look ruled.
	vec2 wind=vec2(.94,.34);
	float along=dot(u,wind)*.043-sky_clock*.62+h1*9.+h2*2.5;
	slope+=wind*cos(along)*.11*waves_on;
	normal=normalize(vec3(-slope.x*2.4,1.,-slope.y*2.4));
	float crest=clamp((h2-.5)*1.3+(h3-.5)*.7*ripple_on+sin(along)*.22+.5,0.,1.);
	vec3 col=mix(vec3(.010,.034,.052),vec3(.030,.090,.098),mix(.5,crest,waves_on));
	col*=mix(1.12,.82,smoothstep(.25,.75,gust));
	// Whitecaps where the wind is strong, and surf along the beaches.
	float torn=sky_noise((u-vec2(6.,2.)*sky_clock)/230.);
	float caps=smoothstep(.73,.9,crest)*smoothstep(.56,.72,torn)*smoothstep(.45,.75,gust)*waves_on;
	float surf=smoothstep(3.2,.2,depth)*smoothstep(.35,.62,sin(depth*3.1+sky_clock*1.7+torn*9.)*.4+torn)*(1.-smoothstep(2500.,9000.,away));
	float shallow=smoothstep(12.,0.,depth);
	col=mix(col,vec3(.055,.16,.14),shallow*.75);
	float foam=clamp(max(caps,surf),0.,1.);
	rough=mix(mix(.34,.14,waves_on),.85,foam);
	return mix(col,vec3(.62,.66,.67),foam);
}
