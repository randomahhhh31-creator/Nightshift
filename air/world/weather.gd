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
var bolt_at=-10.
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
		RenderingServer.global_shader_parameter_set("sky_size",Vector3(TUNE.cloud_size,TUNE.cloud_thickness,TUNE.cloud_density))
		var to=toward(s.sun)
		sun.basis=Basis.looking_at(-to)
		sun.light_color=Color(s.light)
		sun.light_energy=s.power*2.2*TUNE.sun_brightness
		env.ambient_light_color=Color(s.ambient)
		env.ambient_light_energy=s.fill*3.6*TUNE.ambient_brightness
		RenderingServer.global_shader_parameter_set("sky_shape",Vector4(shape[0],shape[1],shape[2],shape[3]))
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
	mat.set_shader_parameter("flash",spark)
func sample_noise(p):
	return field.get_pixel(posmod(int(p.x*512),512),posmod(int(p.y*512),512)).r
func bank(p,t):
	var a=(Vector2(p.x,p.z)+Vector2(7,2)*t)/(39000.*TUNE.cloud_size)
	var m=sample_noise(a)
	var n=sample_noise(a*3.17+Vector2.ONE*.11)
	var k=m*.62+n*.38-(1.-shape[0])
	var veil=0.
	var v=1.-absf(p.y-4700.)/330.
	if shape[2]>0. and v>0.: veil=smoothstep(0.,.22,v*.22+sample_noise(a*2.1+Vector2.ONE*.61)*.6+n*.4-1.02+shape[2]*.5)*.55
	if k<-.06: return veil
	var tw=shape[1]*smoothstep(.56,.70,sample_noise(a*.83+Vector2.ONE*.37)) if shape[1]>0. else 0.
	var thick=(lerpf(420.,1250.,smoothstep(0.,.2,k))+tw*2700.)*TUNE.cloud_thickness
	var z=(p.y-shape[3]-(m-.5)*160.)/thick
	if z<=0. or z>=1.: return veil
	var billow=sample_noise(a*10.6+p.y*Vector2(.00046,-.00031))-.5
	var edge=k*3.2+.10-z*z*.62*(1.-tw*.6)+billow*(.46+.6*z)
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
