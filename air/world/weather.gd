extends MeshInstance3D
var field
var mat=ShaderMaterial.new()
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
	var tex=ImageTexture.create_from_image(field)
	mat.set_shader_parameter("field",tex)
	mat.render_priority=90
	material_override=mat
func update(g):
	mat.set_shader_parameter("quality",g.clouds)
	mat.set_shader_parameter("haze",g.distance)
	mat.set_shader_parameter("grain",g.retro)
	mat.set_shader_parameter("clock_s",g.scenario)
func sample_noise(p):
	return field.get_pixel(posmod(int(p.x*512),512),posmod(int(p.y*512),512)).r
func bank(p,t):
	var a=(Vector2(p.x,p.z)+Vector2(7,2)*t)/39000.
	var m=sample_noise(a)
	var n=sample_noise(a*3.17+Vector2.ONE*p.y*.000028)
	var z=(p.y-1830.-(m-.5)*1100.)/990.
	var shape=maxf(1.-z*z,1.-absf(p.y-4650.)/470.)
	return smoothstep(-.025,.145,m*.68+n*.32+shape*.32-.797+(sample_noise(a*10.6+Vector2.ONE*p.y*.00018)-.5)*.17)
