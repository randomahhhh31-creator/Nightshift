extends Node3D
const CENTER=Vector3(148.,142.,-623.)
var sphere=ShaderMaterial.new()
var disk=ShaderMaterial.new()
var rings=[]
var proximity=0.
func surface(mesh,material):
	var node=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
func _ready():
	position=CENTER
	var core=SphereMesh.new()
	core.radius=100.
	core.height=200.
	core.radial_segments=128
	core.rings=64
	sphere.shader=preload("res://event_horizon.gdshader")
	surface(core,sphere)
	var disc=PlaneMesh.new()
	disc.size=Vector2(960.,960.)
	disk.shader=preload("res://accretion.gdshader")
	disk.render_priority=-5
	var plane=surface(disc,disk)
	plane.rotation=Vector3(.065,0.,-.145)
	var rng=RandomNumberGenerator.new()
	rng.seed=5327
	for k in 3:
		var stream=MultiMeshInstance3D.new()
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		var rock=SphereMesh.new()
		rock.radius=1.
		rock.height=2.
		rock.radial_segments=6
		rock.rings=3
		mm.mesh=rock
		mm.instance_count=220
		for i in mm.instance_count:
			var a=rng.randf()*TAU
			var r=rng.randf_range(175.,255.)+k*63.
			var scale_factor=rng.randf_range(.25,1.9)
			var point=Vector3(r*cos(a),rng.randf_range(-16.,16.),r*sin(a))
			mm.set_instance_transform(i,Transform3D(Basis(Vector3.UP,-a).scaled_local(Vector3(.37,.31,2.6)*scale_factor),point))
			mm.set_instance_color(i,Color("a24135").lerp(Color("fff6bd"),rng.randf()))
		stream.multimesh=mm
		var glow=StandardMaterial3D.new()
		glow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.vertex_color_use_as_albedo=true
		stream.material_override=glow
		stream.rotation=plane.rotation
		add_child(stream)
		rings.append(stream)
func _process(dt):
	for i in rings.size():
		rings[i].rotate_object_local(Vector3.UP,-dt*(.23-.058*i))
func update_at(eye):
	proximity=1.-smoothstep(322.,740.,eye.distance_to(CENTER))
	disk.set_shader_parameter("near_field",proximity)
	sphere.set_shader_parameter("near_field",proximity)
