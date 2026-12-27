extends Node3D
const Batch=preload("res://batch.gd")
const NAVY=Color("202039")
const AMBER=Color("ffba18")
const PALE=Color("fff6cb")
const BLUE=Color("5daac9")
var road
var hole
var ground=ShaderMaterial.new()
var grid=Image.create(38,37,false,Image.FORMAT_RGBAF)
var buildings
var grid_origin
var tracing=true
var bodies=PackedVector4Array()
var colors=PackedVector4Array()
var directions=PackedVector4Array()
func bind_scene(m):
	m.set_shader_parameter("blocks",buildings)
	m.set_shader_parameter("grid_origin",grid_origin)
	m.set_shader_parameter("night",1. if road.layout in [3,5] else 0.)
	m.set_shader_parameter("tracing",tracing)
func prepare_car(node):
	bind_scene(node.lacquer)
func lighting(sim,garage):
	var count=sim.cars.size() if sim else 1
	for i in count:
		var car=sim.cars[i] if sim else null
		var node=car.node if car else garage
		var t=node.transform
		var d=fposmod(car.d,road.LENGTH) if car else 49.
		var in_tunnel=smoothstep(road.tunnel_start-4.,road.tunnel_start+3.,d)*(1.-smoothstep(road.tunnel_end-3.,road.tunnel_end+4.,d))
		var brake=1. if car and car.braking else 0.
		var glow=pow(maxf(0.,cos(d*TAU/(12. if in_tunnel>.1 else 36.))),4.)
		node.lacquer.set_shader_parameter("brake",brake)
		node.lacquer.set_shader_parameter("covered",in_tunnel)
		node.lacquer.set_shader_parameter("lamp",glow*(.95 if road.layout==3 or in_tunnel>.1 else .45))
		node.lacquer.set_shader_parameter("tracing",tracing)
		var p=t.origin if node.visible else Vector3(0,-500.,0)
		bodies[i]=Vector4(p.x,p.y,p.z,node.length_z)
		directions[i]=Vector4(t.basis.z.x,t.basis.z.y,t.basis.z.z,node.width)
		colors[i]=Vector4(node.coat.r,node.coat.g,node.coat.b,brake)
	ground.set_shader_parameter("tracing",tracing)
	ground.set_shader_parameter("vehicle_count",count)
	ground.set_shader_parameter("car_pos",bodies)
	ground.set_shader_parameter("car_back",directions)
	ground.set_shader_parameter("paint",colors)

var b=Batch.new()
var mat=ShaderMaterial.new()
var rng=RandomNumberGenerator.new()
var sky=ColorRect.new()
var font=SystemFont.new()
func build(course):
	road=course
	grid_origin=Vector2(int(road.center.x)-842,-943.5)
	for data in [bodies,colors,directions]: data.resize(13)
	rng.seed=8207+road.layout
	font.font_names=["Arial"]
	font.font_weight=900
	font.font_italic=true
	mat.shader=preload("res://city.gdshader")
	mat.set_shader_parameter("tunnel",Vector2(road.tunnel_start,road.tunnel_end))
	var bg=CanvasLayer.new()
	bg.layer=-2
	add_child(bg)
	sky.material=ShaderMaterial.new()
	sky.material.shader=preload("res://singularity.gdshader") if road.layout==5 else preload("res://sky.gdshader")
	if road.layout==6: sky.material.shader=preload("res://halcyon.gdshader")
	else: sky.material.set_shader_parameter("layout_id",road.layout)
	bg.add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var env=WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.glow_enabled=true
	env.environment.glow_blend_mode=Environment.GLOW_BLEND_MODE_ADDITIVE
	env.environment.glow_hdr_threshold=.89
	env.environment.glow_intensity=.49
	env.environment.glow_strength=.87
	env.environment.background_mode=Environment.BG_CANVAS
	env.environment.background_canvas_max_layer=-2
	add_child(env)
	pave()
	if road.layout==6:
		var temple=preload("res://sanctuary.gd").new()
		add_child(temple)
		temple.build(road)
	elif road.layout==5: orbital()
	else: skyline()
	buildings=ImageTexture.create_from_image(grid)
	bind_scene(ground)
	mat.set_shader_parameter("night",1. if road.layout==3 else 0.)
	if road.layout in [0,3]: bridge()
	if road.layout==4: grandstands()
	if road.layout<5: furniture()
	flush()
func update(cam):
	var sm=sky.material
	if road.layout==6: sm.set_shader_parameter("eye",cam.position)
	if road.layout==5:
		sm.set_shader_parameter("eye",cam.position)
		hole.update_at(cam.position)
		ground.set_shader_parameter("near_field",hole.proximity)
	sm.set_shader_parameter("forward",-cam.basis.z)
	sm.set_shader_parameter("right",cam.basis.x)
	sm.set_shader_parameter("up",cam.basis.y)
	sm.set_shader_parameter("zoom",tan(deg_to_rad(cam.fov)*.5))
func flush():
	b.build(self,mat)
	b=Batch.new()
func pave():
	var asphalt=Batch.new()
	var previous=road.frame(0.)
	for i in range(1,road.COUNT+1):
		var d=i*road.LENGTH/road.COUNT
		var t=road.frame(d)
		for k in [0,1,2,2,3,0]:
			var side=-8.4 if k in [0,3] else 8.4
			asphalt.st.set_uv2(Vector2(-t.basis.z.x,-t.basis.z.z))
			asphalt.st.set_uv(Vector2(side,d if k>=2 else d-road.LENGTH/road.COUNT))
			asphalt.st.add_vertex((t if k>=2 else previous)*Vector3(side,0.,0.))
		asphalt.tris+=2
		if road.layout>=5:
			previous=t
			continue
		for s in [-1,1]:
			var color=Color("aaa1a5") if i%4<2 else Color("918998")
			var tunnel=d>road.tunnel_start and d<=road.tunnel_end
			var h=7. if tunnel else 1.12
			for pack in [[-2.,.03,NAVY],[.03,.69,color],[.69,.88,AMBER if i%6<3 else NAVY],[.88,h,Color("333152") if tunnel else Color("6c677e")],[h,h+.07,PALE if tunnel else Color("d7ccd2")]]:
				var v=Vector3(s*8.38,pack[0],0)
				var u=Vector3(s*8.38,pack[1],0)
				# Distance and road-relative height for the light strips.
				b.st.set_color(pack[2])
				for k in [0,1,2,2,3,0]:
					var point=v if k<2 else u
					var current=k==1 or k==2
					b.st.set_uv(Vector2(d if current else d-2.,point.y+4.))
					b.st.add_vertex((t if current else previous)*point)
				b.tris+=2
				b.st.set_uv(Vector2.ZERO)
			if tunnel:
				b.q(previous*Vector3(0,7,0),t*Vector3(0,7,0),t*Vector3(s*8.4,7,0),previous*Vector3(s*8.4,7,0),NAVY)
				for y in [2.4,5.7]:
					b.box(t,Vector3(s*8.19,y,.96),Vector3(.18,.11,2.21),BLUE if y>3. else AMBER,false)
			if not tunnel and i%4==0:
				# Reflectors and guardrail supports provide nearby depth cues.
				b.box(t,Vector3(s*8.51,1.42,0),Vector3(.22,.69,.17),NAVY)
				b.box(t,Vector3(s*8.48,1.68,.105),Vector3(.19,.12,.044),PALE,false)
				if i%16==0:
					b.box(t,Vector3(s*8.39,.41,0),Vector3(.13,.34,.87),NAVY,false)
					b.box(t,Vector3(s*8.29,.41,0),Vector3(.06,.14,.68),AMBER,false)
			if i%6==0:
				b.box(t,Vector3(s*8.26,1.1,0),Vector3(.11,.22,.28),Color("ff7d3d"),false)
				if tunnel: b.box(t,Vector3(s*4.,6.86,0),Vector3(6.,.11,.64),PALE,false)
		previous=t
		if i%135==0: flush()
	ground.shader=preload("res://prism.gdshader") if road.layout==5 else preload("res://asphalt.gdshader")
	if road.layout==6: ground.shader=preload("res://causeway.gdshader")
	ground.set_shader_parameter("circuit",road.LENGTH)
	ground.set_shader_parameter("tunnel",Vector2(road.tunnel_start,road.tunnel_end))
	asphalt.build(self,ground)
func orbital():
	hole=preload('res://black_hole.gd').new()
	add_child(hole)
	var gold=Color("ecb96f")
	var blue=Color("81faff")
	var dark=Color("281c50")
	for d in range(0,int(road.LENGTH),4):
		var t=road.frame(d)
		var u=road.frame(d+4.)
		for side in [-1,1]:
			for h in [.02,.72]:
				var p=Vector3(side*8.35,h,0)
				b.beam(t*p,u*p,.102 if h>0. else .27,blue if h>0. else gold)
			if d%12==0: b.box(t,Vector3(side*8.33,.22,0),Vector3(.23,1.19,.31),gold)
			if d%48==0:
				b.beam(t*Vector3(8.5*side,-2.,0),t*Vector3(10.*side,2.9,0),.35,dark)
				b.beam(t*Vector3(9.5*side,1.3,0),t*Vector3(10.*side,2.9,0),.19,blue)
			if d%432==0:
				for k in range(8):
					var a=PI*k/8.
					var c=PI*(k+1)/8.
					for r in [12.,12.65]:
						b.beam(t*Vector3(cos(a)*r,sin(a)*r,side*.6),t*Vector3(cos(c)*r,sin(c)*r,side*.6),.18,gold if r>12. else blue)
		if d%360==0: flush()
	for i in 270:
		var p=Vector3(rng.randf_range(-960.,1250.),rng.randf_range(-340.,-47.),rng.randf_range(-1350.,710.))
		var size=rng.randf_range(1.,13.)
		var offset=Vector3.UP*size*rng.randf_range(1.4,3.)
		for j in 5:
			var a=p+Vector3(cos(j*TAU/5.),0,sin(j*TAU/5.))*size
			var c=p+Vector3(cos((j+1)*TAU/5.),0,sin((j+1)*TAU/5.))*size
			b.tri(a,c,p+offset,Color("36225e").lerp(Color("527fbb"),rng.randf()))
			b.tri(c,a,p-offset,dark)
	flush()
func skyline():
	var t=Transform3D.IDENTITY
	b.box(t,Vector3(road.center.x,-18,-100),Vector3(2600,2,2600),Color("44395d"),false)
	for i in 400:
		var x=rng.randf_range(-430.,1030.)
		var z=rng.randf_range(-1000.,650.)
		b.box(t,Vector3(x,-16.91,z),Vector3(rng.randf_range(3.,47.),.07,.45),Color("a55769"),false)
	for x in range(int(road.center.x)-820,int(road.center.x)+820,44):
		for z in range(-922,664,43):
			if rng.randf()<.44: continue
			var p=Vector3(x+rng.randf_range(-7.,7.),0,z+rng.randf_range(-7.,7.))
			if road.layout==4 and p.x>-45 and p.x<226 and absf(p.z)<378: continue
			var gap=10000.
			for j in range(0,road.COUNT,6):
				gap=minf(gap,Vector2(road.line[j].x,road.line[j].z).distance_squared_to(Vector2(p.x,p.z)))
			if gap<1370. or (p.z< -35. and p.z> -500. and absf(p.x)<166.): continue
			if road.layout==2 or (road.layout==1 and gap<12000.):
				var rock=Color("9b5034") if road.layout==2 else Color("284e50")
				var height=rng.randf_range(35.,145.)
				if gap<4900.: height*=.46
				grid.set_pixel(int((x-grid_origin.x)/44.),int((z-grid_origin.y)/43.),Color(p.x,p.z,height-18.,13.))
				var base=p-Vector3.UP*18.
				for tier in 3:
					var span=39.-tier*9.
					b.box(t,base+Vector3.UP*height*(.17+.32*tier),Vector3(span,height*.36,span),rock.lerp(Color("e29b62") if road.layout==2 else Color("60a982"),tier*.22))
				continue
			var h=rng.randf_range(22.,122.)*(.61 if gap<4000 else 1.)
			var w=rng.randf_range(15.,32.)
			grid.set_pixel(int((x-grid_origin.x)/44.),int((z-grid_origin.y)/43.),Color(p.x,p.z,h-18.,w*.5))
			var shade=NAVY.lerp(Color("58566f"),rng.randf())
			shade.a=.45
			b.box(t,p+Vector3.UP*(h*.5-18.),Vector3(w,h,w*.9),shade)
			b.box(t,p+Vector3.UP*(h-18.),Vector3(w+.24,.52,w*.9+.21),[BLUE,AMBER,Color("ff5256"),NAVY].pick_random(),false)
			if h>80:
				b.box(t,p+Vector3.UP*(h-14.),Vector3(1.,10.,1.),NAVY)
				b.box(t,p+Vector3.UP*(h-8.),Vector3(1.,1.,1.),Color("ff3248"),false)
	flush()
func grandstands():
	var t=Transform3D.IDENTITY
	b.box(t,Vector3(90,-2,0),Vector3(145,2,446),Color("38675b"))
	for d in range(-210,220,15):
		for x in [-12.,192.]:
			var side=signf(x-90.)
			for j in 8:
				var col=Color("283552") if j%4<2 else Color("f39450")
				b.box(t,Vector3(x+side*j*2.,1.+1.26*j,d),Vector3(2.1,1.7,14.9),col)
			b.box(t,Vector3(x+side*15.,6.,d),Vector3(.44,17.,.44),NAVY)
			b.box(t,Vector3(x+side*8.,14.5,d),Vector3(17.,.5,15.),PALE)
	flush()
func bridge():
	var red=Color("df4735") if road.layout==0 else BLUE
	for d in [94.,273.]:
		var t=road.frame(d)
		for s in [-1,1]:
			b.box(t,Vector3(11*s,20,0),Vector3(2.8,71,4.),red)
			b.box(t,Vector3(11*s,56,0),Vector3(2.9,.65,4.1),PALE,false)
			b.box(t,Vector3(11*s,27,2.05),Vector3(.39,56,.1),AMBER,false)
		for h in [15,34,52]:
			b.box(t,Vector3(0,h,0),Vector3(22.,2.,3.),red)
			b.box(t,Vector3(0,h-.85,1.53),Vector3(21.,.14,.13),PALE,false)
	for side in [-1,1]:
		var prev=Vector3.ZERO
		for d in range(4,363,5):
			var t=road.frame(d)
			var h=5.+50.*pow(cos((d-94)*PI/179.),2.)
			var p=t*Vector3(9.65*side,h,0)
			if prev!=Vector3.ZERO: b.beam(prev,p,.43,red)
			b.beam(p,t*Vector3(9.55*side,-.8,0),.115,Color("e79679"))
			prev=p
	flush()
func legend(t,p,caption,size,color):
	var sign_text=Label3D.new()
	sign_text.font=font
	sign_text.font_size=90
	sign_text.text=caption
	sign_text.pixel_size=size/90.
	sign_text.outline_size=0
	sign_text.modulate=color
	sign_text.visibility_range_end=240.
	sign_text.transform=Transform3D(t.basis,t*p)
	add_child(sign_text)
func gate(d,caption,col):
	var t=road.frame(d)
	for s in [-1,1]: b.box(t,Vector3(s*9.,4.,0),Vector3(.55,9.,.65),NAVY)
	b.box(t,Vector3(0,7.5,0),Vector3(19.,2.6,.61),col,false)
	b.box(t,Vector3(0,6.21,.12),Vector3(19.,.16,.72),PALE,false)
	legend(t,Vector3(0,7.55,.33),caption,1.5,NAVY if col==AMBER else PALE)
func furniture():
	gate(0.,"N I G H T S H I F T",AMBER)
	var sectors=road.SECTORS[road.layout]
	gate(222. if road.layout==4 else 377.,"01   /   "+sectors[0].to_upper(),NAVY)
	gate(road.LENGTH*.44,"02   /   "+sectors[1].to_upper(),AMBER)
	gate(road.LENGTH*.73,"03   /   "+sectors[2].to_upper(),NAVY)
	gate(road.LENGTH-164.,"FINAL SECTOR",AMBER)
	for d in range(0,int(road.LENGTH),12):
		if d>road.tunnel_start-10 and d<road.tunnel_end+4: continue
		var t=road.frame(d)
		var curve=road.bend(d)
		# One braking board on the approach, on the outside of the turn.
		var ahead=road.bend(d+84.)
		if absf(ahead)>.009 and absf(road.bend(d+72.))<=.009 and absf(curve)<.0045:
			var m=road.frame(d,-signf(ahead)*8.86)
			b.box(m,Vector3(0,2.18,0),Vector3(2.8,1.34,.15),NAVY,false)
			legend(m,Vector3(0,2.18,.12),"BRAKE",.63,AMBER)
		if absf(curve)>.005:
			var outside=-signf(curve)
			var u=road.frame(d,8.89*outside)
			u.basis=u.basis.rotated(u.basis.y,-outside*.51)
			b.box(u,Vector3(0,2.04,0),Vector3(4.,1.9,.15),NAVY,false)
			for x in [-1.,.44]:
				var pt=Vector3(x*outside,2.,.12)
				for h in [-.65,.65]:
					b.beam(u*(pt+Vector3(.65*outside,h,0)),u*pt,.33,AMBER)
		if d%36==0:
			for s in [-1,1]:
				b.box(t,Vector3(9.45*s,4.1,0),Vector3(.16,8.6,.16),NAVY)
				b.beam(t*Vector3(9.45*s,8.3,0),t*Vector3(6.8*s,9.1,0),.17,NAVY)
				b.box(t,Vector3(6.56*s,9.,0),Vector3(1.5,.2,.56),PALE,false)
		if d%48==0 and absf(curve)<.007 and d>385:
			var dir=1. if d%96==0 else -1.
			var u=road.frame(d,dir*14.)
			u.basis=u.basis.rotated(u.basis.y,-dir*.97)
			b.box(u,Vector3(0,3.3,0),Vector3(12.,3.5,.4),NAVY,false)
			legend(u,Vector3(0,3.35,.21),["FORMA","HYPER  98","VEKTOR","SPLIT / S"][int(d/48)%4],1.58,AMBER if dir>0 else BLUE)
		if d%360==0: flush()

























