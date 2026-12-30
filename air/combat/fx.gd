extends Node3D
# Smoke, fire, sparks and flashes. Two draw calls and a fixed number of particles, however busy
# the fight gets. A particle is written once when it appears. The shader moves and fades it.
const SMOKE=0
const FIRE=1
const SPARK=2
const GLOW=3
const SHEET=[preload("res://assets/smoke_02.png"),preload("res://assets/fire_01.png"),preload("res://assets/trace_01.png"),preload("res://assets/flare_01.png")]
var amount=1.
var clock=0.
var layers=[]
var cursor=[0,0]
func _ready():
	for i in 2:
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.mesh=QuadMesh.new()
		mm.instance_count=[360,300][i]
		for k in mm.instance_count: mm.set_instance_transform(k,Transform3D(Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO),Vector3(0,-9000,0)))
		var node=MultiMeshInstance3D.new()
		node.multimesh=mm
		node.custom_aabb=AABB(Vector3.ONE*-60000.,Vector3.ONE*120000.)
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://combat/puff_mix.gdshader") if i==0 else preload("res://combat/puff_add.gdshader")
		mat.set_shader_parameter("sheet0",SHEET[0])
		mat.set_shader_parameter("sheet1",SHEET[1])
		mat.set_shader_parameter("sheet2",SHEET[2])
		mat.set_shader_parameter("sheet3",SHEET[3])
		mat.render_priority=100+i
		node.material_override=mat
		add_child(node)
		layers.append([mm,mat])
func _process(dt):
	clock+=dt
	for l in layers: l[1].set_shader_parameter("clock",clock)
# Drag slows the particle toward still air. Sinking particles use a negative rise.
func puff(kind,at,velocity,life,from,to,color,rise=0.):
	var i=0 if kind==SMOKE else 1
	var mm=layers[i][0]
	var k=cursor[i]
	cursor[i]=(k+1)%mm.instance_count
	mm.set_instance_transform(k,Transform3D(Basis(velocity,Vector3(clock,life,rise),Vector3(from,to,kind+randf()*.9)),at))
	mm.set_instance_color(k,color)
func many(count): return maxi(1,roundi(count*lerpf(.35,1.,amount)))
func explode(at,size,velocity=Vector3.ZERO):
	puff(GLOW,at,velocity,.16,size*3.4,size*2.4,Color(1.,.86,.62,1.))
	for i in many(7):
		var d=Vector3(randf_range(-1,1),randf_range(-.4,1.),randf_range(-1,1))
		puff(FIRE,at+d*size*.3,velocity*.5+d*size*1.7,randf_range(.35,.75),size*.7,size*1.9,Color(1.,randf_range(.42,.66),.2,1.),2.)
	for i in many(7):
		var d=Vector3(randf_range(-1,1),randf_range(-.3,1.),randf_range(-1,1))
		var shade=randf_range(.07,.2)
		puff(SMOKE,at+d*size*.4,velocity*.35+d*size*.8,randf_range(1.8,3.6),size*.9,size*3.1,Color(shade,shade*.95,shade*.9,.85),3.)
	sparks(at,velocity,many(10),size*5.)
func sparks(at,velocity,count,force):
	for i in count:
		var d=Vector3(randf_range(-1,1),randf_range(-1,1),randf_range(-1,1)).normalized()
		puff(SPARK,at,velocity*.8+d*force*randf_range(.4,1.),randf_range(.25,.8),.5,.12,Color(1.,.72,.36,1.),-9.)
func hit(at,velocity):
	puff(GLOW,at,velocity,.09,5.,3.,Color(1.,.85,.6,1.))
	sparks(at,velocity,many(5),42.)
	puff(SMOKE,at,velocity*.7,.7,1.5,5.,Color(.2,.19,.18,.6))
# A cannon shell going off: a short hard flash, a small fireball and a dark puff that hangs in the air.
func shell(at,velocity,size):
	puff(GLOW,at,velocity,.08,6.*size,3.*size,Color(1.,.88,.62,1.))
	for i in many(2):
		var d=Vector3(randf_range(-1,1),randf_range(-1,1),randf_range(-1,1))
		puff(FIRE,at+d*size*.5,velocity*.8+d*size*5.,randf_range(.14,.26),1.3*size,3.4*size,Color(1.,randf_range(.5,.7),.24,1.),1.)
	var shade=randf_range(.08,.16)
	puff(SMOKE,at,velocity*.5,randf_range(.7,1.2),1.6*size,5.4*size,Color(shade,shade,shade,.72),1.)
	sparks(at,velocity,many(roundi(4.*size)),34.+16.*size)
func dust(at,size):
	for i in many(4):
		var d=Vector3(randf_range(-1,1),randf_range(.4,1.6),randf_range(-1,1))
		puff(SMOKE,at,d*size*1.4,randf_range(.8,1.9),size*.5,size*2.4,Color(.33,.29,.22,.7),-1.)
