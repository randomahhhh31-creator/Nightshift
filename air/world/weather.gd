extends MeshInstance3D
# The sky. bank() is the game's own copy of sky_bank() in sky.gdshaderinc: heat seekers, sight
# lines and turbulence use it, so keep the two in step. Weather is one small number that the host
# sends, plus the match clock. No cloud data ever crosses the network.
const SKIES=[
	{"title":"BROKEN CLOUD","sun":[24.,-141.],"light":"ffd9a6","power":1.05,"ambient":"9fb2c0","fill":.52,"zenith":"42668a","horizon":"b9c4c2","glow":"f6d9a8","shade":"6f8191","cover":.535,"tower":.4,"veil":.45,"base":1700.,"mist":[.00016,140.,70.],"cirrus":.55,"haze":1.,"sat":.86,"lamps":.55},
	{"title":"LAST LIGHT","sun":[6.5,-128.],"light":"ff9a52","power":1.0,"ambient":"6f7f9c","fill":.42,"zenith":"2b3f63","horizon":"b08a7c","glow":"ff9c50","shade":"4c5470","cover":.52,"tower":.5,"veil":.5,"base":1350.,"mist":[.00035,140.,85.],"cirrus":.9,"haze":.9,"sat":.95,"lamps":1.},
	{"title":"OVERCAST","sun":[38.,-150.],"light":"cdd3d3","power":.42,"ambient":"9aa5a8","fill":.72,"zenith":"5a6a74","horizon":"98a3a3","glow":"b4b8b0","shade":"626d74","cover":.70,"tower":0.,"veil":.55,"base":980.,"mist":[.0005,150.,95.],"cirrus":.2,"haze":.72,"sat":.7,"lamps":.9},
	{"title":"SEA OF CLOUD","sun":[17.,-118.],"light":"ffdcb0","power":1.15,"ambient":"93a9bd","fill":.5,"zenith":"315a86","horizon":"c6c9c4","glow":"ffdca6","shade":"8294a6","cover":.67,"tower":0.,"veil":0.,"base":860.,"mist":[.0009,150.,110.],"cirrus":.7,"haze":1.,"sat":.88,"lamps":.8},
	{"title":"STORM FRONT","sun":[21.,-96.],"light":"d9c39c","power":.62,"ambient":"72808a","fill":.55,"zenith":"37454f","horizon":"7d8580","glow":"c9a870","shade":"535e66","cover":.585,"tower":1.,"veil":.6,"base":1050.,"mist":[.0004,150.,90.],"cirrus":.15,"haze":.78,"sat":.76,"lamps":1.}]
const LEVELS=["LOW","MEDIUM","HIGH","ULTRA"]
# steps, first step, growth, light samples, 3D detail
const COST=[[22,190.,1.15,0,false],[34,130.,1.09,1,false],[54,85.,1.057,2,true],[84,58.,1.034,3,true]]
var field
var mat=ShaderMaterial.new()
var sky=0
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
func update(g):
	var s=SKIES[sky]
	if shown!=sky and sun:
		shown=sky
		shape=[s.cover,s.tower,s.veil,s.base]
		var to=toward(s.sun)
		sun.basis=Basis.looking_at(-to)
		sun.light_color=Color(s.light)
		sun.light_energy=s.power*2.2
		env.ambient_light_color=Color(s.ambient)
		env.ambient_light_energy=s.fill*3.6
		RenderingServer.global_shader_parameter_set("sky_shape",Vector4(s.cover,s.tower,s.veil,s.base))
		RenderingServer.global_shader_parameter_set("sky_sun",Vector4(to.x,to.y,to.z,.7 if s.power>.5 else .25))
		for k in ["zenith","horizon","glow","shade"]: mat.set_shader_parameter(k,Color(s[k]))
		mat.set_shader_parameter("sun_color",Color(s.light)*clampf(s.power,.45,1.1))
		mat.set_shader_parameter("mist",Vector4(s.mist[0],s.mist[1],s.mist[2],0.))
		mat.set_shader_parameter("cirrus",s.cirrus)
		mat.set_shader_parameter("saturation",s.sat)
		g.terrain.lamps(s.lamps)
	var c=COST[clampi(g.clouds,0,3)]
	mat.set_shader_parameter("steps",c[0])
	mat.set_shader_parameter("first",c[1])
	mat.set_shader_parameter("growth",c[2])
	mat.set_shader_parameter("looks",c[3])
	mat.set_shader_parameter("volume",c[4])
	mat.set_shader_parameter("haze",16000.*s.haze)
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
	var a=(Vector2(p.x,p.z)+Vector2(7,2)*t)/39000.
	var m=sample_noise(a)
	var n=sample_noise(a*3.17+Vector2.ONE*.11)
	var k=m*.62+n*.38-(1.-shape[0])
	var veil=0.
	var v=1.-absf(p.y-4700.)/330.
	if shape[2]>0. and v>0.: veil=smoothstep(0.,.22,v*.22+sample_noise(a*2.1+Vector2.ONE*.61)*.6+n*.4-1.02+shape[2]*.5)*.55
	if k<-.06: return veil
	var tw=shape[1]*smoothstep(.56,.70,sample_noise(a*.83+Vector2.ONE*.37)) if shape[1]>0. else 0.
	var thick=lerpf(420.,1250.,smoothstep(0.,.2,k))+tw*2700.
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
	return 1.-exp(-sum/6.*length*.0052)
# Rough air inside cloud. Small, smooth and the same on every computer.
func shove(j,t):
	var wet=bank(j.position,t)
	j.set_meta("damp",wet)
	if wet<.02:
		j.gust=Vector3.ZERO
		return
	var x=j.position.x*.006+j.position.z*.004+t*.9
	j.gust=Vector3(sin(x*1.7)+.5*sin(x*4.1),1.3*sin(x*2.3+1.)+.6*sin(x*5.3),sin(x*1.9+2.))*wet*(1.7+2.*shape[1])
