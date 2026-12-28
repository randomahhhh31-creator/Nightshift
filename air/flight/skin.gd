extends Node3D
# What an aircraft looks like: moving surfaces, gear, exhaust, torn and missing parts, trails.
# Reads the jet and never changes how it flies.
const PIECES=["Body","WingL","WingR","StabL","StabR","Fin","Engine"]
const OWNER={"AilL":1,"AilR":2,"Rudder":5,"WingL":1,"WingR":2,"StabL":3,"StabR":4,"Fin":5}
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
	for at in frame.nozzles:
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
	var s=jet.surfaces
	each("AilL",func(m): m.rotation.x=s.z*.38)
	each("AilR",func(m): m.rotation.x=-s.z*.38)
	each("StabL",func(m): m.rotation.x=-s.x*.34+s.z*.1)
	each("StabR",func(m): m.rotation.x=-s.x*.34-s.z*.1)
	each("Rudder",func(m): m.rotation.y=s.y*.3)
	var out=jet.gear_out
	for i in legs.size():
		legs[i].visible=out>.02 and not h.gear_broken()
		legs[i].rotation.x=(1.-out)*(1.5 if i==0 else -1.4)
	var power=clampf(jet.spool,0.,1.6)*float(h.power()>0.)
	var wet=smoothstep(1.,1.35,power)
	mat.set_shader_parameter("heat",clampf(power*.55+wet*.5,0.,1.2))
	for p in plumes:
		var length=lerpf(1.1,1.9,clampf(power,0.,1.))+wet*6.2
		p.visible=power>.12
		p.scale=Vector3(1.+wet*.12,length,1.+wet*.12)
		p.rotation.x=-PI*.5
		p.position.z=jet.frame.nozzles[plumes.find(p)].z+length*.5
		p.material_override.set_shader_parameter("power",clampf(power*.4,0.,.42)+wet*.6)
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
