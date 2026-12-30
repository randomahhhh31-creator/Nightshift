extends MeshInstance3D
# A forked lightning channel from the cloud base to the ground, drawn as crossed ribbons. The shape comes
# from its number alone, so every player sees the same one.
var mesh_now=ImmediateMesh.new()
var paint=StandardMaterial3D.new()
var rng=RandomNumberGenerator.new()
func _init():
	mesh=mesh_now
	paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	paint.cull_mode=BaseMaterial3D.CULL_DISABLED
	paint.vertex_color_use_as_albedo=true
	paint.render_priority=96 # After the cloud pass
	material_override=paint
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible=false
# strikes: [top, foot] pairs.
func strike(number,strikes):
	rng.seed=number*7919+13
	mesh_now.clear_surfaces()
	mesh_now.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in strikes:
		var path=fork(s[0],s[1],22,(s[0]-s[1]).length()*.035)
		draw(path,13.,1.)
		for i in 4:
			var from=path[rng.randi_range(2,15)]
			var to=from+Vector3(rng.randf_range(-550,550),rng.randf_range(-600,-180),rng.randf_range(-550,550))
			draw(fork(from,to,8,70.),5.,.55)
	mesh_now.surface_end()
func fork(from,to,steps,sway):
	var path=[from]
	var drift=Vector3.ZERO
	for i in range(1,steps):
		drift=drift*.65+Vector3(rng.randf_range(-1,1),rng.randf_range(-.3,.3),rng.randf_range(-1,1))*sway
		path.append(from.lerp(to,float(i)/steps)+drift*sin(PI*i/steps))
	path.append(to)
	return path
# A thin white core inside a wider blue glow.
func draw(path,width,strength):
	for layer in [[width*5.,Color(.28,.36,1.,.28*strength)],[width,Color(.93,.95,1.,strength)]]:
		for i in path.size()-1:
			for side in [Vector3.RIGHT,Vector3.BACK]:
				var w=side*layer[0]*.5
				for v in [path[i]-w,path[i]+w,path[i+1]+w,path[i]-w,path[i+1]+w,path[i+1]-w]:
					mesh_now.surface_set_color(layer[1])
					mesh_now.surface_add_vertex(v)
