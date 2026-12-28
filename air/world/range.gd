extends Node3D
const N=512
const STEP=62.5
var heights=PackedFloat32Array()
var chunks=[]
var surface=StandardMaterial3D.new()
var sea
var field=Vector2(-1250,1800)
func sample_at(x,z):
	return heights[clampi(z,0,N)*(N+1)+clampi(x,0,N)]
func ground(x,z):
	var a=clampf(x/STEP+256,0,511.999)
	var b=clampf(z/STEP+256,0,511.999)
	var i=floori(a)
	var k=floori(b)
	return maxf(0.,lerpf(lerpf(sample_at(i,k),sample_at(i+1,k),a-i),lerpf(sample_at(i,k+1),sample_at(i+1,k+1),a-i),b-k))
func _ready():
	var noise=FastNoiseLite.new()
	noise.seed=311
	noise.frequency=.00032
	noise.fractal_octaves=5
	noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	for k in N+1:
		for i in N+1:
			var x=(i-256)*STEP
			var z=(k-256)*STEP
			var hill=noise.get_noise_2d(x,z)
			var ridge=pow(1.-absf(hill),3.)
			var coast=smoothstep(-8700.,-3400.,x+sin(z*.0006)*1050.+hill*1350.)
			var mountain=smoothstep(1000.,6500.,absf(x+sin(z*.00052)*2200.)+maxf(0.,-z*.66))
			var h=lerpf(-240.,172.+hill*250.+mountain*(520.+ridge*1700.),coast)
			var airstrip=smoothstep(1.,1.8,((Vector2(x,z)-field)/Vector2(650,1860)).length())
			heights.append(lerpf(149.,h,airstrip))
	var body=StaticBody3D.new()
	var col=CollisionShape3D.new()
	var hm=HeightMapShape3D.new()
	hm.map_width=N+1
	hm.map_depth=N+1
	hm.map_data=heights
	col.shape=hm
	body.scale=Vector3(STEP,1,STEP)
	body.add_child(col)
	add_child(body)
	surface.vertex_color_use_as_albedo=true
	surface.albedo_texture=preload("res://assets/rock.jpg")
	surface.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	surface.cull_mode=BaseMaterial3D.CULL_DISABLED
	surface.roughness=1.
	for z in 8:
		for x in 8: chunk(x*64,z*64)
	sea=MeshInstance3D.new()
	sea.mesh=PlaneMesh.new()
	sea.mesh.size=Vector2(95000,95000)
	var mat=StandardMaterial3D.new()
	mat.albedo_color=Color("245062")
	mat.roughness=.36
	sea.material_override=mat
	add_child(sea)
	block(Vector3(field.x,149,field.y),Vector3(105,1,2770),Color("3e4240"))
	for i in range(-12,13): block(Vector3(field.x,149.03,field.y+i*104.),Vector3(1.2,1,46),Color("dacdaa"),false)
	for i in 3:
		var hangar=preload("res://assets/airport.glb").instantiate()
		hangar.position=Vector3(field.x-217,149.,field.y-570+i*490.)
		add_child(hangar)
		for m in hangar.find_children("*","MeshInstance3D"): m.create_trimesh_collision()
func block(p,d,c,solid=true):
	var m=MeshInstance3D.new()
	m.position=p
	m.mesh=BoxMesh.new()
	m.mesh.size=d
	var mat=StandardMaterial3D.new()
	mat.albedo_color=c
	m.material_override=mat
	add_child(m)
	if solid: m.create_trimesh_collision()
	return m
func indices(step):
	var ids=PackedInt32Array()
	for k in range(0,64,step):
		for i in range(0,64,step):
			var a=k*65+i
			var b=a+step
			var c=a+step*65
			ids.append_array(PackedInt32Array([a,b,c,b,c+step,c]))
	return ids
func chunk(x,z):
	var verts=PackedVector3Array()
	var normals=PackedVector3Array()
	var colors=PackedColorArray()
	var uv=PackedVector2Array()
	for k in range(z,z+65):
		for i in range(x,x+65):
			var h=sample_at(i,k)
			var n=Vector3(sample_at(i-1,k)-sample_at(i+1,k),2*STEP,sample_at(i,k-1)-sample_at(i,k+1)).normalized()
			verts.append(Vector3((i-256)*STEP,h,(k-256)*STEP))
			normals.append(n)
			uv.append(Vector2(i,k)*.21)
			var c=Color("819358").lerp(Color("807864"),smoothstep(.09,.64,1.-n.y))
			c=c.lerp(Color("d1bb88"),1.-smoothstep(0.,60.,h))
			c=c.lerp(Color("e1e0d8"),smoothstep(1550.,2170.,h)*n.y)
			colors.append(c.lightened(.12))
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=verts
	arr[Mesh.ARRAY_NORMAL]=normals
	arr[Mesh.ARRAY_COLOR]=colors
	arr[Mesh.ARRAY_TEX_UV]=uv
	arr[Mesh.ARRAY_INDEX]=indices(1)
	var tile=MeshInstance3D.new()
	tile.mesh=ArrayMesh.new()
	tile.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr,[],{55.:indices(2),135.:indices(4)})
	tile.material_override=surface
	tile.visibility_range_end=19500.
	add_child(tile)
	chunks.append(tile)
func quality(distance,detail):
	for m in chunks: m.visibility_range_end=distance+3100.
	surface.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if detail else BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
func runway_start(): return Vector3(field.x,149.5,field.y+1250.)
func on_runway(p): return absf(p.x-field.x)<75. and absf(p.z-field.y)<1420. and p.y<160.
