shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform float amount;
uniform float proximity;
void fragment(){
	vec2 ray=SCREEN_UV-vec2(.5,.435);
	// Keep the car, horizon, and racing line sharp. HUD draws afterwards.
	float edge=smoothstep(.216,.54,length(ray*vec2(1.,.74)));
	vec2 uv_step=ray*edge*amount*.0068;
	vec3 sum=texture(scene,SCREEN_UV).rgb*2.;
	for(int j=1;j<=4;j++){
		sum+=texture(scene,SCREEN_UV+uv_step*float(j)).rgb;
		sum+=texture(scene,SCREEN_UV-uv_step*float(j)).rgb;
	}
	vec3 result=sum*.1;
	// Brief highlights streak past in the outer field of view.
	float lane=floor(atan(ray.y,ray.x)*94.);
	float seed=fract(sin(lane*32.189)*319.9);
	float pulse=fract(length(ray)*1.9-TIME*(2.2+seed*1.4)+seed*19.);
	result+=vec3(.67,.85,1.)*smoothstep(.84,1.,seed)*pow(1.-abs(2.*pulse-1.),3.)*edge*amount*.17;
	if(proximity>.01){
		vec2 lens=ray*edge*proximity*.009;
		result.r=mix(result.r,texture(scene,SCREEN_UV+lens).r,.47);
		result.b=mix(result.b,texture(scene,SCREEN_UV-lens).b,.47);
		result+=vec3(.075,.016,.006)*edge*proximity;
	}
	COLOR=vec4(result,1.);
}




