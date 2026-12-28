extends Node3D
# Partition the existing licensed LOD by face centre once, retaining UVs and materials.
static var pieces=[]
var debris=[]
var age=0.
var cloud
var next=0.
var arena
func build():
	var model=preload("res://assets/f16_lod.glb").instantiate()
	add_child(model)
	for m in model.find_children("*","MeshInstance3D"):
		var tr=global_transform.affine_inverse()*m.global_transform
		for surface in m.mesh.get_surface_count():
			var data=MeshDataTool.new()
			if data.create_from_surface(m.mesh,surface)!=OK: continue
			var groups={}
			for face in data.get_face_count():
				var indices=[data.get_face_vertex(face,0),data.get_face_vertex(face,1),data.get_face_vertex(face,2)]
				var mid=Vector3.ZERO
				for i in indices: mid+=tr*data.get_vertex(i)/3.
				var group=signi(int(mid.x)) if absf(mid.x)>1.65 else (2 if mid.z>2. else (3 if mid.z< -2. else 0))
				if not groups.has(group):
					var st=SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					st.set_material(m.mesh.surface_get_material(surface))
					groups[group]=st
				var stream=groups[group]
				for i in indices:
					stream.set_normal((tr.basis*data.get_vertex_normal(i)).normalized())
					stream.set_uv(data.get_vertex_uv(i))
					stream.add_vertex(tr*data.get_vertex(i))
			for stream in groups.values(): pieces.append(stream.commit())
	model.free()
func begin(a,basis_in,v):
	arena=a
	if not pieces: build()
	for mesh in pieces:
		var chunk=MeshInstance3D.new()
		chunk.mesh=mesh
		chunk.basis=basis_in
		add_child(chunk)
		var dir=Vector3(randf_range(-1,1),randf_range(-.25,1),randf_range(-1,1)).normalized()
		debris.append([chunk,v*.52+dir*randf_range(10.,31.),dir])
	cloud=MeshInstance3D.new()
	cloud.mesh=SphereMesh.new()
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://vendor/bubble.gdshader")
	mat.set_shader_parameter("color1",Color("ffb646cc"))
	mat.set_shader_parameter("color2",Color("fc5820"))
	mat.set_shader_parameter("blur_enabled",false)
	mat.set_shader_parameter("noise_detail",2)
	cloud.material_override=mat
	add_child(cloud)
func _process(dt):
	age+=dt
	if age>10.:
		queue_free()
		return
	if age<1.65:
		cloud.scale=Vector3.ONE*lerpf(7.,72.,1.-exp(-age*3.))
		cloud.material_override.set_shader_parameter("intensity",1.-smoothstep(.15,1.64,age))
		cloud.material_override.set_shader_parameter("ripple_time",age)
	else: cloud.hide()
	for d in debris:
		var chunk=d[0]
		d[1]*=exp(-dt*.26)
		d[1].y-=dt*9.81
		chunk.position+=d[1]*dt
		var p=chunk.global_position
		var ground=arena.g.terrain.ground(p.x,p.z)
		if p.y<ground:
			chunk.global_position.y=ground+.5
			d[1]=Vector3.ZERO
		else: chunk.rotate(d[2],dt*2.8)
	if age>next and age<6. and debris:
		next=age+.11
		var p=debris[0][0].global_position
		var puff=arena.sprite(arena,p,13.,Color("927d68"),arena.SMOKE)
		var tween=puff.create_tween().set_parallel()
		tween.tween_property(puff,"scale",Vector3.ONE*3.,2.7)
		tween.tween_property(puff,"modulate:a",0.,2.7)
		tween.chain().tween_callback(puff.queue_free)
