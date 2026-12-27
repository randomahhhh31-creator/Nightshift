extends Node3D
const Batch=preload("res://batch.gd")
const T=Transform3D.IDENTITY
const BLACK=Color("10101c")
const METAL=Color("888396")
const GLASS=Color("262442")
const WHITE=Color("fffbd0")
const RED=Color("ff2341")
var engine
var lacquer=ShaderMaterial.new()
var coat
var wheels=[]
var trails=[]
var light_mesh=ImmediateMesh.new()
var light_path=[]
var trail_energy=0.
var damage_seen=0
func update_body(c):
	if damage_seen==c.damage_version: return
	damage_seen=c.damage_version
	var hits=PackedVector3Array(c.dents)
	hits.resize(12)
	var forces=c.strikes.duplicate()
	forces.resize(12)
	for i in range(c.strikes.size(),12): forces[i]=Vector4.ZERO
	lacquer.set_shader_parameter("strikes",forces)
	for hub in wheels:
		var slot=(0 if hub.position.z<0 else 2)+(1 if hub.position.x>0 else 0)
		hub.position.x=signf(hub.position.x)*width*(.946-.096*c.wheel_damage[slot])
		hub.position.z=signf(hub.position.z)*(length_z*.616-.16*c.wheel_damage[slot])
	lacquer.set_shader_parameter("dents",hits)
	lacquer.set_shader_parameter("dent_count",c.dents.size())
var lamp_height=.6
var lamp_width=.62
func make_lights(kind):
	lamp_height=[.753,.663,.703,.59][kind]
	lamp_width=[.68,.63,.59,.56][kind]
	var lines=MeshInstance3D.new()
	add_child(lines)
	lines.top_level=true
	lines.global_transform=Transform3D.IDENTITY
	lines.mesh=light_mesh
	lines.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink=ShaderMaterial.new()
	ink.shader=preload("res://afterlight.gdshader")
	ink.render_priority=4
	lines.material_override=ink

func streak(dt,v,brake,local_driver,event):
	trail_energy=move_toward(trail_energy,float(event),dt*(15. if event else 4.5))
	light_mesh.clear_surfaces()
	if not visible or trail_energy<.005 or v<9. or dt<=0.:
		light_path.clear()
		return
	var back=global_transform*Vector3(0,lamp_height,length_z+.1)
	if not light_path.is_empty() and back.distance_to(light_path[0][0])>8.: light_path.clear()
	var life=.052 if local_driver else .126
	for sample in light_path: sample[3]+=dt
	while light_path.size()>1 and light_path[-2][3]>life: light_path.pop_back()
	light_path.push_front([back,global_basis.x*lamp_width,global_basis.y,0.])
	if light_path.size()<2: return
	var alpha=trail_energy*smoothstep(9.,44.,v)*(1. if brake else .9)
	for side in [-1,1]:
		light_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for sample in light_path:
			var age=minf(sample[3]/life,1.)
			var mid=sample[0]+side*sample[1]
			var spread=(sample[2]*.245+sample[1]*.34*side)*(1.-age*.58)
			for sign_value in [-1,1]:
				light_mesh.surface_set_uv(Vector2(.5+.5*sign_value,age))
				light_mesh.surface_set_color(Color(1,1,1,alpha))
				light_mesh.surface_add_vertex(mid+spread*sign_value)
		light_mesh.surface_end()

var haze=[]
var width=1.
var length_z=2.
var b=Batch.new()
func box(x,y,z,w,h,l,col):
	b.box(T,Vector3(x,y,z),Vector3(w,h,l),col,false)
func ring(x,y,z,r,i):
	return Vector3(x,y+r*cos(TAU*i/20.),z+r*sin(TAU*i/20.))
func wheel(x,z,kind):
	var hub=Node3D.new()
	hub.position=Vector3(x,.355,z)
	add_child(hub)
	wheels.append(hub)
	var side=signf(x)
	var g=Batch.new()
	var alloy=Color("dbdcee") if kind!=1 else Color("ffd47d")
	for j in 20:
		var f=.13*side
		var a=ring(f,0,0,.355,j)
		var c=ring(f,0,0,.355,j+1)
		g.q(a,c,c-Vector3.RIGHT*f*2.,a-Vector3.RIGHT*f*2.,Color("12111b"))
		g.tri(a,c,Vector3(f,0,0),Color("171623"))
		g.q(ring(f*1.02,0,0,.267,j),ring(f*1.02,0,0,.267,j+1),ring(f*1.02,0,0,.22,j+1),ring(f*1.02,0,0,.22,j),alloy*.85)
		if j%(2 if kind==2 else 4)==0:
			g.q(ring(f*1.04,0,0,.25,j),ring(f*1.04,0,0,.25,j+1.1),ring(f*1.04,0,0,.05,j+2.),ring(f*1.04,0,0,.05,j-1.),alloy)
	g.build(hub)
func make(kind,paint):
	make_lights(kind)
	coat=paint
	b.panel_grid=true
	lacquer.shader=preload('res://paint.gdshader')
	width=[.94,1.,1.01,1.055][kind]
	length_z=[1.92,2.12,2.23,2.24][kind]
	var w=width
	var l=length_z
	var roof=[1.44,1.28,1.31,1.12][kind]
	var belt=[.88,.79,.81,.72][kind]
	var roof_front=[-.52,-.48,-.55,-.64][kind]
	var roof_back=[.85,.34,.48,.21][kind]
	var base_back=[1.49,1.32,1.54,1.18][kind]
	var axle=l*.616
	var light=paint.lerp(Color("fff1bb"),.3)
	# Body cross sections from nose to tail, with inset lower sills.
	var sections=[[-l,.82,.51],[-l+.28,.97,.638],[-axle,1.,.755],[-1.,.98,belt],[.46,.96,belt],[axle,1.,belt+.04],[l-.2,.975,belt+.06],[l,.88,belt]]
	for i in range(1,sections.size()):
		var strips=[]
		for j in [i-1,i]:
			var r=sections[j]
			var x=r[1]*w
			var y=r[2]
			strips.append([Vector3(x*.94,.135,r[0]),Vector3(x,.27,r[0]),Vector3(x,y-.135,r[0]),Vector3(x*.91,y-.012,r[0]),Vector3(x*.65,y+.015,r[0]),Vector3(0,y+.023,r[0])])
		var colors=[paint*.52,paint*.81,light,paint,paint]
		for side in [-1,1]:
			var mirror=Vector3(side,1,1)
			for k in 5:
				b.q(mirror*strips[0][k],mirror*strips[1][k],mirror*strips[1][k+1],mirror*strips[0][k+1],colors[k])
	box(0,.39,0,1.72*w,.46,l*1.985,paint*.78)
	box(0,.145,0,w*1.84,.09,2.*l+.015,BLACK)
	box(0,.47,l-.05,w*1.75,belt-.15,.12,paint)
	box(0,.44,-l+.025,w*1.64,.18,.08,paint)
	box(0,.301,-l-.02,1.29,.16,.034,BLACK)
	for side in [-1,1]:
		var x=w*side
		var a=Vector3(x*.83,belt+.01,-1.21)
		var c=Vector3(x*.643,roof,roof_front)
		var d=Vector3(x*.671,roof,roof_back)
		var e=Vector3(x*.835,belt+.06,base_back)
		b.q(a,c,d,e,GLASS)
		var mir=Vector3(-1,1,1)
		if side==1:
			b.q(a,c,c*mir,a*mir,Color("5e5370"))
			b.q(d,e,e*mir,d*mir,Color("3c334f"))
			b.q(c,d,d*mir,c*mir,light)
			for k in 6:
				var m=d.lerp(e,.18+k*.127)
				m.z+=.009
				b.beam(m,m*mir,.012 if kind!=3 else .047,BLACK)
		b.beam(c,d,.068,paint)
		b.beam(a,c,.055,paint)
		b.beam(d,e,.12,paint)
		b.beam(a,e,.052,paint)
		b.beam(d.lerp(c,.14),a.lerp(e,.55),.048,BLACK)
		box(x*.987,belt+.093,-.71,.228,.1,.19,paint)
		box(x*.99,belt+.09,-.61,.19,.07,.023,METAL)
		box(x*.98,.17,0,.09,.118,1.65,paint)
		box(x*.984,.59,.345,.034,.04,.22,BLACK)
		box(side*.59,.49,-l-.026,.43,.093,.023,WHITE)
		for z in [-axle,axle]:
			wheel(x*.946,z,kind)
			for k in range(-5,5):
				b.beam(ring(x*1.007,.354,z,.379,k),ring(x*1.007,.354,z,.379,k+1),.034,paint*.55)
		if kind==3:
			b.tri(Vector3(x*.991,.31,.76),Vector3(x*.991,.59,.78),Vector3(x*.991,.56,-.33),BLACK)
	# Rear light cluster, registration plate, twin exhausts and diffuser.
	box(0,belt-.127,l+.021,w*1.735,.196,.05,BLACK)
	box(0,.316,l+.039,1.72,.104,.038,paint*.63)
	box(0,.185,l+.052,1.54,.129,.08,BLACK)
	box(0,belt-.128,l+.056,.154,.048,.02,WHITE)
	box(0,.375,l+.075,.417,.16,.028,Color("1e1b30"))
	for i in 7: box((i-3)*.045,.37,l+.094,.022,.061 if i%3 else .042,.012,WHITE)
	for side in [-1,1]:
		for j in 2:
			box(side*(.54+j*.144),.18,l+.1,.118,.079,.095,METAL)
			box(side*(.54+j*.144),.18,l+.153,.092,.055,.018,BLACK)
		match kind:
			0: box(side*.678,belt-.127,l+.06,.225,.155,.024,RED)
			1:
				for j in 2:
					for i in 20:
						var p=Vector3(side*(.52+j*.21),belt-.122,l+.069)
						b.tri(p,p+Vector3(.08*cos(i*PI/10.),.08*sin(i*PI/10.),0),p+Vector3(.08*cos((i+1)*PI/10.),.08*sin((i+1)*PI/10.),0),RED)
			2:
				for j in 3: box(side*.59,belt-.075-j*.055,l+.06,.51,.029,.022,RED)
			3:
				box(side*.5,belt-.14,l+.06,.74,.073,.022,RED)
				box(side*.5,belt-.12,l+.073,.74,.024,.008,Color("ffb16e"))
		if kind!=2:
			box(side*.58,belt+.14,l-.19,.054,.26,.142,BLACK)
			box(side*w,belt+.295,l-.17,.052,.19,.36,paint)
	if kind!=2: box(0,belt+.26,l-.168,w*2.04,.07,.285,BLACK if kind==3 else paint)
	else: box(0,belt+.082,l-.13,w*1.83,.06,.27,paint)
	b.build(self,lacquer)
	b=null
	box_shadow()
func box_shadow():
	var shadow=MeshInstance3D.new()
	shadow.mesh=PlaneMesh.new()
	shadow.mesh.size=Vector2(3.,length_z*2.+1.)
	var sm=ShaderMaterial.new()
	sm.shader=preload("res://contact.gdshader")
	shadow.material_override=sm
	add_child(shadow)
	shadow.position.y=.046
func smoke_source(at):
	var p=CPUParticles3D.new()
	var card=QuadMesh.new()
	card.size=Vector2(1.,1.)
	var material=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale=true
	material.vertex_color_use_as_albedo=true
	var cloud=GradientTexture2D.new()
	cloud.fill=GradientTexture2D.FILL_RADIAL
	cloud.fill_from=Vector2(.5,.5)
	cloud.fill_to=Vector2(1.,.5)
	cloud.gradient=Gradient.new()
	cloud.gradient.colors=PackedColorArray([Color(.88,.9,1.,.4),Color(.8,.85,1.,0.)])
	material.albedo_texture=cloud
	card.material=material
	p.mesh=card
	p.amount=48
	p.lifetime=.61
	p.local_coords=false
	p.direction=Vector3.UP
	p.spread=69.
	p.gravity=Vector3(0,.55,0)
	p.initial_velocity_min=.4
	p.initial_velocity_max=1.6
	p.scale_amount_min=1.4
	p.scale_amount_max=2.8
	p.scale_amount_curve=Curve.new()
	p.scale_amount_curve.add_point(Vector2(0,.26))
	p.scale_amount_curve.add_point(Vector2(1.,1.))
	p.color_ramp=Gradient.new()
	p.color_ramp.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	p.position=at
	p.emitting=false
	add_child(p)
	haze.append(p)
func tire_marks():
	for wheel_node in wheels:
		if wheel_node.position.z>0.: smoke_source(Vector3(wheel_node.position.x,.15,wheel_node.position.z))
		var trail=CPUParticles3D.new()
		var mark=QuadMesh.new()
		mark.size=Vector2(.18,2.45)
		mark.orientation=PlaneMesh.FACE_Y
		var rubber=StandardMaterial3D.new()
		rubber.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		rubber.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		rubber.albedo_color=Color(.06,.05,.09,.24)
		rubber.vertex_color_use_as_albedo=true
		mark.material=rubber
		trail.mesh=mark
		trail.local_coords=false
		trail.gravity=Vector3.ZERO
		trail.emission_shape=CPUParticles3D.EMISSION_SHAPE_POINT
		trail.amount=260
		trail.lifetime=3.
		trail.color_ramp=Gradient.new()
		trail.color_ramp.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0)])
		trail.emitting=false
		add_child(trail)
		trails.append(trail)
func roll(metres):
	for w in wheels: w.rotate_x(-metres/.355)



















