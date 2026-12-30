extends MeshInstance3D
# The sky. bank() is the game's own copy of sky_bank() in sky.gdshaderinc: heat seekers, sight
# lines and turbulence use it, so keep the two in step. Weather is one small number that the host
# sends, plus the match clock. No cloud data ever crosses the network.
const TUNE=preload("res://tuning/weather.tres")
var SKIES=TUNE.skies
const LEVELS=["LOW","MEDIUM","HIGH","ULTRA"]
# steps, first step, growth, light samples, 3D detail
const COST=[[22,190.,1.15,0,false],[34,130.,1.09,1,false],[54,85.,1.057,2,true],[84,58.,1.034,3,true]]
var field
var mat=ShaderMaterial.new()
var sky=clampi(TUNE.default_sky,0,TUNE.skies.size()-1)
var shown=-1
var sun
var env
var shape=[.555,.35,.45,1250.]
var upper=[.4,5200.]
var bolt_at=-10.
var bolts
func _ready():
	mesh=QuadMesh.new()
	mesh.size=Vector2(2,2)
	extra_cull_margin=16384.
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat.shader=preload("res://world/air.gdshader")
	mat.set_shader_parameter("cloud_volume_texture",preload("res://vendor/BaseNoiseDetailTexture.tres"))
	var n=FastNoiseLite.new()
	n.seed=2573
	n.frequency=.014
	n.fractal_octaves=4
	field=n.get_seamless_image(512,512,false,false,.13)
	# Red holds the detailed field, green a smooth one for what must not jitter: cloud heights and sizes.
	var soft=FastNoiseLite.new()
	soft.seed=911
	soft.frequency=.011
	soft.fractal_type=FastNoiseLite.FRACTAL_NONE
	var calm=soft.get_seamless_image(512,512,false,false,.13)
	field.convert(Image.FORMAT_RG8)
	for y in 512:
		for x in 512: field.set_pixel(x,y,Color(field.get_pixel(x,y).r,calm.get_pixel(x,y).r,0))
	RenderingServer.global_shader_parameter_set("sky_field",ImageTexture.create_from_image(field))
	mat.render_priority=90
	material_override=mat
static func toward(angles):
	var up=deg_to_rad(angles[0])
	var turn=deg_to_rad(angles[1])
	return Vector3(sin(turn)*cos(up),sin(up),cos(turn)*cos(up))
# Where the sun is, or zero under a sky that hides it.
func sunlight(): return toward(SKIES[sky].sun) if SKIES[sky].power>.5 else Vector3.ZERO
func update(g):
	var s=SKIES[sky]
	if shown!=sky and sun:
		shown=sky
		shape=[s.cover,s.tower,s.veil,s.base+TUNE.altitude_offset]
		RenderingServer.global_shader_parameter_set("sky_size",Vector3(TUNE.cloud_size*s.size,TUNE.cloud_thickness*lerpf(s.size,1.,.1),TUNE.cloud_density))
		var to=toward(s.sun)
		sun.basis=Basis.looking_at(-to)
		sun.light_color=Color(s.light)
		sun.light_energy=s.power*2.2*TUNE.sun_brightness
		env.ambient_light_color=Color(s.ambient)
		env.ambient_light_energy=s.fill*3.6*TUNE.ambient_brightness
		RenderingServer.global_shader_parameter_set("sky_shape",Vector4(shape[0],shape[1],shape[2],shape[3]))
		upper=[s.upper,s.upper_base+TUNE.altitude_offset]
		RenderingServer.global_shader_parameter_set("sky_upper",Vector4(upper[0],upper[1],0,0))
		RenderingServer.global_shader_parameter_set("sky_sun",Vector4(to.x,to.y,to.z,.7 if s.power>.5 else .25))
		for k in ["zenith","horizon","glow","shade"]: mat.set_shader_parameter(k,Color(s[k]))
		mat.set_shader_parameter("sun_color",Color(s.light)*clampf(s.power,.45,1.1))
		mat.set_shader_parameter("mist",Vector4(s.mist.x*TUNE.mist_density,s.mist.y,s.mist.z,0.))
		mat.set_shader_parameter("cirrus",s.cirrus)
		mat.set_shader_parameter("saturation",s.sat)
		g.terrain.lamps(s.lamps)
	var c=COST[clampi(g.clouds,0,3)]
	mat.set_shader_parameter("steps",c[0])
	mat.set_shader_parameter("first",c[1])
	mat.set_shader_parameter("growth",c[2])
	mat.set_shader_parameter("looks",c[3])
	mat.set_shader_parameter("volume",c[4])
	mat.set_shader_parameter("haze",TUNE.haze_distance*s.haze)
	mat.set_shader_parameter("grain",g.retro)
	RenderingServer.global_shader_parameter_set("sky_clock",g.scenario)
	# Lightning follows the match clock, so everyone sees the same strikes.
	var spark=0.
	if s.tower>=1.:
		var slot=floorf(g.scenario/7.3)
		var since=g.scenario-slot*7.3-fposmod(slot*2.71,5.)
		if since>=0. and since<.45: spark=(1.-since/.45)*(1. if fmod(since,.13)<.08 else .3)
		if since>=0. and since<.45 and bolt_at!=slot:
			bolt_at=slot
			g.audio.thunder(fposmod(slot*1.7,1.))
			var rng=RandomNumberGenerator.new()
			rng.seed=int(slot)*31+7
			var strikes=[]
			for i in 3:
				var at=Vector3(rng.randf_range(-22000,22000),0,rng.randf_range(-22000,22000))
				at.y=g.terrain.ground(at.x,at.z)
				strikes.append([Vector3(at.x+rng.randf_range(-700,700),maxf(shape[3]+350.,at.y+900.),at.z+rng.randf_range(-700,700)),at])
			if not bolts:
				bolts=preload("res://world/bolts.gd").new()
				g.view.add_child(bolts)
			bolts.strike(int(slot),strikes)
	if bolts: bolts.visible=spark>.25 and s.tower>=1.
	env.ambient_light_energy=s.fill*3.6*TUNE.ambient_brightness*(1.+spark*1.6)
	mat.set_shader_parameter("flash",spark)
func smooth_noise(p): return field.get_pixel(posmod(int(p.x*512),512),posmod(int(p.y*512),512)).g
func sample_noise(p):
	return field.get_pixel(posmod(int(p.x*512),512),posmod(int(p.y*512),512)).r
func puff(uv,y):
	var i=floorf(y)
	var f=y-i
	return lerpf(smooth_noise(uv+i*Vector2(.37,.61)),smooth_noise(uv+(i+1.)*Vector2(.37,.61)),f*f*(3.-2.*f))*.5-.25
func blob(uv): return .5+(smooth_noise(uv)-.5)*.62
func wild(): return maxf(shape[1],smoothstep(.56,.68,shape[0]))
func upper_bank(p,t):
	var h=p.y-upper[1]
	if upper[0]<=0. or h<-350. or h>1150.: return 0.
	var a=(Vector2(p.x,p.z)+Vector2(12,-4)*t)/26000.
	a+=(Vector2(smooth_noise(a*1.9+Vector2.ONE*.31),smooth_noise(a*1.9+Vector2.ONE*.83))-Vector2.ONE*.5)*.025
	var patch=smooth_noise(a*.43+Vector2.ONE*.57)-.5
	var m=blob(a*3.6+Vector2.ONE*.67)
	var cells=blob(a*11.+Vector2.ONE*.21)
	var k=m*.45+cells*.55+patch*1.1-1.02+upper[0]*.75
	if k<=0.: return 0.
	var z=(h-(smooth_noise(a*.9+Vector2.ONE*.13)-.5)*lerpf(120.,500.,wild()))/lerpf(230.,720.,smoothstep(-.1,.4,k))
	if z<=0. or z>=1.: return 0.
	var billow=puff(a*9.,p.y/500.)
	var edge=k*2.6+.04-z*z*z*z*.6+billow*.55
	return smoothstep(0.,.3,edge)*smoothstep(0.,.12,z)*.8
func bank(p,t):
	var veil=upper_bank(p,t)
	var v=1.-absf(p.y-8800.)/330.
	var low_top=shape[3]+(5300. if shape[1]>0. else 3300.)*TUNE.cloud_thickness*lerpf(SKIES[sky].size,1.,.1)
	var a=(Vector2(p.x,p.z)+Vector2(7,2)*t)/(39000.*TUNE.cloud_size*SKIES[sky].size)
	if shape[2]>0. and v>0.: veil=maxf(veil,smoothstep(0.,.22,v*.22+sample_noise(a*2.1+Vector2.ONE*.61)*.6+sample_noise(a*3.17+Vector2.ONE*.11)*.4-1.02+shape[2]*.5)*.55)
	if p.y<shape[3]-780. or p.y>low_top: return veil
	var vary=1.-smoothstep(.55,.85,shape[0])
	a+=(Vector2(smooth_noise(a*1.7+Vector2.ONE*.3),smooth_noise(a*1.7+Vector2.ONE*.83))-Vector2.ONE*.5)*.025
	var m=blob(a*2.4+Vector2.ONE*.19)
	var n=blob(a*5.3+Vector2.ONE*.47)
	var region=smooth_noise(a*.21+Vector2.ONE*.71)-.5
	var cluster=smooth_noise(a*.58+Vector2.ONE*.07)-.5
	var k=lerpf(m,n,clampf(.38+region*.7*vary,.2,.6))+(sample_noise(a*.47+Vector2.ONE*.29)-.5)*.3*vary+cluster*.3*vary-(1.-shape[0])
	if k<-.06: return veil
	var tw=shape[1]*smoothstep(.56,.70,sample_noise(a*.83+Vector2.ONE*.37)) if shape[1]>0. else 0.
	var tall=lerpf(1.,lerpf(.55,1.2,smoothstep(.3,.7,smooth_noise(a*.55+Vector2.ONE*.53)))+smoothstep(.08,.34,cluster)*.45,vary*lerpf(.25,1.,wild()))
	var thick=(lerpf(420.,1250.,smoothstep(-.05,.45,k))*tall+tw*2700.)*TUNE.cloud_thickness*lerpf(SKIES[sky].size,1.,.1)
	var base=shape[3]+(smooth_noise(a*.27+Vector2.ONE*.19)-.5)*lerpf(160.,900.,wild())*vary
	var z=(p.y-base-(m-.5)*160.)/thick
	if z<=0. or z>=1.: return veil
	var billow=puff(a*11.,p.y/(560.*TUNE.cloud_size*SKIES[sky].size))
	var lumps=puff(a*5.,p.y/(1100.*TUNE.cloud_size*SKIES[sky].size))
	var edge=k*2.2+.16-z*z*z*z*1.1*(1.-tw*.6)+billow*(.7+.45*z)+lumps*(.55+.3*z)
	return maxf(veil,smoothstep(0.,.27,edge)*smoothstep(0.,.07,z))
# Cloud between two points, 0 clear to 1 hidden. Six samples, for the AI and seekers.
func between(a,b,t):
	var length=a.distance_to(b)
	var sum=0.
	for i in 6: sum+=bank(a.lerp(b,(i+.5)/6.),t)
	return 1.-exp(-sum/6.*length*.0052*TUNE.cloud_density)
# Rough air inside cloud. Small, smooth and the same on every computer.
func shove(j,t):
	var wet=bank(j.position,t)
	j.set_meta("damp",wet)
	if wet<.02:
		j.gust=Vector3.ZERO
		return
	var x=j.position.x*.006+j.position.z*.004+t*.9
	j.gust=Vector3(sin(x*1.7)+.5*sin(x*4.1),1.3*sin(x*2.3+1.)+.6*sin(x*5.3),sin(x*1.9+2.))*wet*(1.7+2.*shape[1])
