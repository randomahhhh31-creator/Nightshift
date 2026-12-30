extends Node3D
# What an aircraft looks like: moving surfaces, gear, exhaust, torn and missing parts, trails.
# Reads the jet and never changes how it flies.
const PIECES=["Body","WingL","WingR","StabL","StabR","Fin","Engine"]
const OWNER={"AilL":1,"AilR":2,"Rudder":5,"RudderR":5,"WingL":1,"WingR":2,"StabL":3,"StabR":4,"Fin":5}
static var metal
static var rubber
static var grain
static var flame
var jet
var arena
var mat=ShaderMaterial.new()
var node={} # name: [near, far]
var legs=[]
var plumes=[]
var outers=[] # The ragged flame around each plume
var glows=[] # Soft light at each nozzle
var lamp # Afterburner light on the airframe
var vapour # Condensation near the speed of sound
var shock # Faint ring of the shock beyond it
var burst=0. # Seconds left of the cone
var was_over=-1 # Above Mach 1 last frame, unknown at first
var pods=[] # For each station: [pylon, weapon, doors]. Any of them may be missing.
var disc # Blurred propeller
var turn=0.
static var dark
static var blur
var shown=0
var model
var far
var wear=PackedFloat32Array([0,0,0,0,0,0,0,0])
static func shared():
	if metal: return
	metal=StandardMaterial3D.new()
	metal.albedo_color=Color("4b4d49")
	metal.roughness=.6
	rubber=StandardMaterial3D.new()
	rubber.albedo_color=Color("161615")
	var noise=FastNoiseLite.new()
	noise.seed=88
	noise.frequency=.03
	noise.fractal_octaves=4
	var picture=noise.get_seamless_image(256,256,false,false,.12)
	picture.generate_mipmaps()
	grain=ImageTexture.create_from_image(picture)
	flame=preload("res://vendor/exhaust.gdshader")
func dress(j):
	shared()
	jet=j
	var frame=j.frame
	mat.shader=preload("res://vendor/aircraft.gdshader")
	mat.set_shader_parameter("grain",grain)
	mat.set_shader_parameter("paint",frame.tint)
	mat.set_shader_parameter("wear",wear)
	mat.set_shader_parameter("textured",false)
	if j.vectored(): mat.set_shader_parameter("hinge",Vector3(absf(frame.nozzles[0].x),frame.nozzles[0].y,frame.vector_hinge))
	model=frame.model.instantiate()
	far=frame.far_model.instantiate()
	add_child(model)
	add_child(far)
	for pair in [[model,0],[far,1]]:
		for m in pair[0].find_children("*","MeshInstance3D"):
			var key=String(m.name)
			if not node.has(key): node[key]=[null,null]
			node[key][pair[1]]=m
			var old=m.mesh.surface_get_material(0)
			if old is BaseMaterial3D and old.albedo_texture:
				mat.set_shader_parameter("albedo_texture",old.albedo_texture)
				mat.set_shader_parameter("textured",true)
			m.material_override=mat
			if pair[1]==0: m.visibility_range_end=520.
			else:
				m.visibility_range_begin=520.
				m.visibility_range_end=16000.
	for at in frame.wheels:
		var leg=Node3D.new()
		leg.position=at+Vector3.UP*1.15
		var strut=MeshInstance3D.new()
		strut.mesh=CylinderMesh.new()
		strut.mesh.top_radius=.09
		strut.mesh.bottom_radius=.07
		strut.mesh.height=1.
		strut.mesh.radial_segments=6
		strut.mesh.rings=1
		strut.position.y=-.45
		strut.material_override=metal
		leg.add_child(strut)
		var wheel=MeshInstance3D.new()
		wheel.mesh=CylinderMesh.new()
		wheel.mesh.top_radius=.33
		wheel.mesh.bottom_radius=.33
		wheel.mesh.height=.24
		wheel.mesh.radial_segments=10
		wheel.mesh.rings=1
		wheel.rotation.z=PI*.5
		wheel.position.y=-.86
		wheel.material_override=rubber
		leg.add_child(wheel)
		for m in [strut,wheel]: m.visibility_range_end=900.
		add_child(leg)
		legs.append(leg)
	hang()
	if frame.propeller: propeller()
	for at in ([] if frame.propeller else frame.nozzles):
		var p=MeshInstance3D.new()
		p.mesh=cone()
		p.position=at
		var fire=ShaderMaterial.new()
		fire.shader=flame
		fire.set_shader_parameter("grain",grain)
		fire.render_priority=95
		p.material_override=fire
		p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		plumes.append(p)
		var o=p.duplicate()
		o.material_override=fire.duplicate()
		o.material_override.set_shader_parameter("core",0.)
		o.material_override.render_priority=94
		add_child(o)
		outers.append(o)
		var spot=quad_of(preload("res://vendor/glow.gdshader"),96)
		spot.position=at
		spot.visibility_range_end=3000.
		glows.append(spot)
	if not plumes.is_empty():
		lamp=OmniLight3D.new()
		lamp.light_color=Color(1.,.55,.25)
		lamp.omni_range=11.
		lamp.position=frame.nozzles[0]*Vector3(0,1,1)+Vector3(0,.4,1.2)
		lamp.visible=false
		add_child(lamp)
	if not frame.propeller:
		vapour=sheath(.34,1.)
		shock=sheath(0.,0.)
func quad_of(code,priority):
	var m=MeshInstance3D.new()
	m.mesh=QuadMesh.new()
	m.mesh.size=Vector2.ONE
	var paint=ShaderMaterial.new()
	paint.shader=code
	paint.render_priority=priority # After the cloud pass, which draws at 90
	m.material_override=paint
	m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible=false
	add_child(m)
	return m
# An open cone around the aircraft, narrow end toward the nose.
func sheath(front,ragged):
	var m=quad_of(preload("res://vendor/vapour.gdshader"),93)
	m.mesh=CylinderMesh.new()
	m.mesh.top_radius=front
	m.mesh.bottom_radius=1.
	m.mesh.height=1.
	m.mesh.radial_segments=24
	m.mesh.rings=3
	m.mesh.cap_top=false
	m.mesh.cap_bottom=false
	m.material_override.set_shader_parameter("grain",grain)
	m.material_override.set_shader_parameter("ragged",ragged)
	m.visibility_range_end=5000.
	return m
# Going through the sound barrier, either way, throws a condensation cone that is gone in a couple of
# seconds, more of it in low damp air. A faint shock ring runs out behind it.
const BURST=2.4
func sound_barrier(dt):
	var h=jet.position.y
	var m=jet.linear_velocity.length()/sqrt(401.87*(288.15-clampf(h,0.,11000.)*.0065))
	var over=m>(.99 if was_over==1 else 1.01)
	if was_over>=0 and int(over)!=was_over and m>.9 and m<1.15: burst=BURST
	was_over=int(over)
	burst=maxf(0.,burst-dt)
	var age=1.-burst/BURST # 0 just crossed, 1 gone
	var damp=lerpf(1.,.45,clampf(h/9000.,0.,1.))+.5*float(jet.get_meta("damp",0.))
	var fade=smoothstep(0.,.08,age)*(1.-smoothstep(.45,1.,age))*damp if burst>0. else 0.
	var frame=jet.frame
	vapour.visible=fade>.02
	if vapour.visible:
		var wide=frame.span*lerpf(.5,.8,age)
		var deep=frame.span*lerpf(.45,.9,age)
		vapour.basis=Basis(Vector3.RIGHT,-PI*.5).scaled_local(Vector3(wide,deep,wide))
		vapour.position=Vector3(0,0,.6+deep*.4+age*3.)
		vapour.material_override.set_shader_parameter("strength",fade*.8)
	shock.visible=fade>.02 and over
	if shock.visible:
		var long=frame.length()*lerpf(.7,1.8,age)
		var slope=tan(asin(minf(.995,1./maxf(m,1.01))))
		var across=minf(long*slope,frame.span*1.6)
		shock.basis=Basis(Vector3.RIGHT,-PI*.5).scaled_local(Vector3(across,long,across))
		shock.position=Vector3(0,0,-frame.length()*.5+long*.5)
		shock.material_override.set_shader_parameter("strength",fade*.18)
# Draws what the stores say: a pylon, the weapon on it, and doors where it sits inside.
# Called again whenever the kit changes. Nothing here is sent over the network.
func hang():
	for set in pods:
		for n in set:
			if n: n.free()
	pods.clear()
	var frame=jet.frame
	for i in frame.stations.size():
		var s=frame.stations[i]
		var id=jet.stores.rack[i]
		var arm=null
		var flaps=null
		if s.mount!=3 and s.drop>.06 and (id or frame.radar_sign>=.5):
			arm=slab(Vector3(.1,s.drop+.08,1.5),mat_paint())
			arm.position=s.at+Vector3(0,s.drop*.5+.14,.15)
			arm.visibility_range_end=420.
			add_child(arm)
		if s.mount==3: flaps=doors(s)
		var w=null
		if id:
			w=MeshInstance3D.new()
			w.mesh=load("res://combat/arena.gd").store_mesh(id)
			w.position=s.at
			w.visibility_range_end=420.
			add_child(w)
		pods.append([arm,w,flaps])
func mat_paint():
	var m=StandardMaterial3D.new()
	m.albedo_color=Color("5a5e5b")
	m.roughness=.7
	return m
func slab(size,material):
	var m=MeshInstance3D.new()
	m.mesh=BoxMesh.new()
	m.mesh.size=size
	m.material_override=material
	return m
# A dark opening with two flaps that swing down.
func doors(s):
	if not dark:
		dark=StandardMaterial3D.new()
		dark.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		dark.albedo_color=Color("0b0d0c")
	var root=Node3D.new()
	root.position=s.at+Vector3.DOWN*.19
	root.add_child(slab(Vector3(.5,.02,4.1),dark))
	for side in [-1.,1.]:
		var hinge=Node3D.new()
		hinge.position.x=side*.25
		var flap=slab(Vector3(.24,.03,4.1),mat_paint())
		flap.position=Vector3(-side*.12,-.02,0)
		hinge.add_child(flap)
		root.add_child(hinge)
	root.hide()
	add_child(root)
	return root
func propeller():
	if not node.has("Prop"): return
	var hub=node.Prop[0] if node.Prop[0] else node.Prop[1]
	if not blur:
		blur=ShaderMaterial.new()
		blur.shader=preload("res://vendor/propeller.gdshader")
	disc=MeshInstance3D.new()
	disc.mesh=QuadMesh.new()
	disc.mesh.size=Vector2.ONE*maxf(hub.get_aabb().size.x,hub.get_aabb().size.y)
	disc.material_override=blur.duplicate()
	disc.material_override.render_priority=96 # After the cloud pass, which draws at 90
	disc.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.position=hub.position+hub.get_aabb().get_center()*Vector3(0,0,1)
	disc.visibility_range_end=2600.
	add_child(disc)
func spin(dt):
	var rate=clampf(jet.spool,0.,1.1) if jet.hull.power()>0. else 0.
	turn=fmod(turn+dt*(3.+rate*46.)*float(rate>.01),TAU)
	each("Prop",func(m): m.rotation.z=turn)
	if disc:
		disc.visible=rate>.18
		disc.material_override.set_shader_parameter("rate",smoothstep(.18,.7,rate))
func carry():
	var kit=jet.stores
	for i in pods.size():
		var set=pods[i]
		var s=jet.frame.stations[i]
		if set[0]: set[0].visible=kit.usable(i)
		if set[2]:
			set[2].visible=kit.bay>.01
			set[2].get_child(1).rotation.z=-kit.bay*1.4
			set[2].get_child(2).rotation.z=kit.bay*1.4
		if set[1]:
			set[1].visible=kit.has(i) and (not set[2] or kit.bay>.05)
			if set[2]: set[1].position.y=s.at.y-kit.bay*.28
static var cone_mesh
static func cone():
	if cone_mesh: return cone_mesh
	cone_mesh=CylinderMesh.new()
	cone_mesh.top_radius=.46
	cone_mesh.bottom_radius=.16
	cone_mesh.height=1.
	cone_mesh.radial_segments=10
	cone_mesh.rings=5
	cone_mesh.cap_top=false
	cone_mesh.cap_bottom=false
	return cone_mesh
func each(key,job):
	if node.has(key):
		for m in node[key]:
			if m: job.call(m)
func _process(dt):
	if not jet or not jet.visible: return
	var h=jet.hull
	var changed=false
	for i in 7:
		var want=1.-(clampf(.45+jet.hp*.0055,0.,1.) if i==0 else h.part[i])
		if absf(want-wear[i])>.004:
			wear[i]=want
			changed=true
	if changed: mat.set_shader_parameter("wear",wear)
	var gone=h.flags&62
	if gone!=shown: strip(gone)
	carry()
	if jet.frame.propeller: spin(dt)
	if vapour: sound_barrier(dt)
	var s=jet.surfaces
	var nose=-1. if jet.frame.canard else 1.
	each("AilL",func(m): m.rotation.x=s.z*.38)
	each("AilR",func(m): m.rotation.x=-s.z*.38)
	each("StabL",func(m): m.rotation.x=-s.x*.34*nose+s.z*.1)
	each("StabR",func(m): m.rotation.x=-s.x*.34*nose-s.z*.1)
	each("Rudder",func(m): m.rotation.y=s.y*.3)
	each("RudderR",func(m): m.rotation.y=s.y*.3)
	var out=jet.gear_out
	for i in legs.size():
		legs[i].visible=out>.02 and not h.gear_broken()
		legs[i].rotation.x=(1.-out)*(1.5 if i==0 else -1.4)
	var power=clampf(jet.spool,0.,1.6)*float(h.power()>0.)
	var wet=smoothstep(1.,1.35,power)
	mat.set_shader_parameter("heat",clampf(power*.55+wet*.5,0.,1.2))
	var tilt=jet.nozzle*Vector3(deg_to_rad(jet.frame.vector_pitch),deg_to_rad(jet.frame.vector_yaw),deg_to_rad(jet.frame.vector_pitch))
	if jet.vectored(): mat.set_shader_parameter("nozzle",tilt)
	for p in plumes:
		var at=jet.frame.nozzles[plumes.find(p)]
		var length=lerpf(1.1,1.9,clampf(power,0.,1.))+wet*(6.4+.35*sin(Time.get_ticks_msec()*.047+at.x))
		p.visible=power>.12
		p.scale=Vector3(1.+wet*.12,length,1.+wet*.12)
		if jet.vectored():
			var way=Basis.from_euler(Vector3(-tilt.x+tilt.z*signf(at.x),-tilt.y,0.))
			p.basis=(way*Basis(Vector3.RIGHT,-PI*.5)).scaled_local(Vector3(1.+wet*.12,length,1.+wet*.12))
			var root=Vector3(at.x,at.y,jet.frame.vector_hinge)
			p.position=root+way*Vector3(0,0,at.z-root.z+length*.5)
		else:
			p.rotation.x=-PI*.5
			p.position.z=at.z+length*.5
		p.material_override.set_shader_parameter("power",clampf(power*.4,0.,.42)+wet*.6)
		var i=plumes.find(p)
		outers[i].visible=wet>.02
		outers[i].transform=p.transform.scaled_local(Vector3(1.55,1.12,1.55))
		outers[i].position+=p.basis.y.normalized()*-length*.06
		outers[i].material_override.set_shader_parameter("power",clampf(power*.4,0.,.42)+wet*.6)
		glows[i].visible=wet>.02
		glows[i].position=p.position+p.basis.y.normalized()*(length*.5-.15)
		glows[i].scale=Vector3.ONE*(1.+wet*1.5)
		glows[i].material_override.set_shader_parameter("power",wet*.45)
	if lamp:
		lamp.visible=wet>.05 and jet.position.distance_squared_to(get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() else jet.position)<90000.
		lamp.light_energy=wet*2.6
# Hide what is missing. The arena draws the piece that flew off.
func strip(gone):
	for key in OWNER:
		var bit=1<<OWNER[key]
		if gone&bit!=shown&bit: each(key,func(m): m.visible=not bool(gone&bit))
	if jet.get_parent() and jet.get_parent().get("arena"):
		arena=jet.get_parent().arena
		for i in range(1,6):
			if gone&(1<<i) and not shown&(1<<i): arena.shed(jet,i)
	shown=gone
